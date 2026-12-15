// Issue #310: ein einzelnes Konto sperren und wieder freigeben. Spec: docs/specs/services/claude-dienst-kontosperre.md, T1, T2, T4 bis T8
// (T3 steht in oauth-provider.test.ts). Der Dienst läuft im Prozess über HTTP gegen echtes Postgres; gesperrt wird wie im Betrieb, per Datenbank.
import { test } from "node:test";
import assert from "node:assert/strict";
import { cpSync, mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import pg from "pg";
import { admit, createSession, type Door, findOrCreate } from "../src/accounts.ts";
import { ROUTES } from "../src/main.ts";
import { migrate } from "../src/migrate.ts";
import { putOrder } from "../src/orders.ts";
import { putTranscript } from "../src/transcripts.ts";
import { empty, full, NOW } from "./abschrift.ts";
import { DEVICE, done, order } from "./auftrag.ts";
import { freshPool } from "./db.ts";
import { ownRows } from "./fixtures.ts";
import { databaseUrl, migrations, service, type Doc, type Options, type T } from "./service.ts";

const OPEN: Door = { open: true, perDay: 5 };
const APP_PATHS = Object.keys(ROUTES).filter((path) => path.startsWith("/app/"));

// Die Befehle des Runbooks (henemm-infra docs/restock-runbook.md), wortgleich bis auf die Werte.
const block = (pool: pg.Pool, id: string) => pool.query("UPDATE accounts SET blocked_at = now() WHERE id = $1", [id]);
const unblock = (pool: pg.Pool, id: string) => pool.query("UPDATE accounts SET blocked_at = NULL WHERE id = $1", [id]);
const blockAllBut = (pool: pg.Pool, subs: string[]) =>
  pool.query("UPDATE accounts SET blocked_at = now() WHERE blocked_at IS NULL AND apple_sub <> ALL($1)", [subs]);

async function dienst(t: T, options: Options = {}) {
  const running = await service(t, { now: () => NOW, auth: { allowedSubs: OPEN }, ...options });
  await running.ready;
  const pool = new pg.Pool({ connectionString: databaseUrl, options: `-c search_path=${running.schema}` });
  t.after(() => pool.end());
  const account = async (sub: string) => {
    const id = await findOrCreate(pool, sub);
    return { id, token: await createSession(pool, id) };
  };
  return { ...running, pool, account };
}

// Je Weg eine Anfrage, die ein freies Konto erfüllt bekommt; ein neuer Weg unter /app/ braucht hier einen Eintrag.
const CALLS: Record<string, { method: string; body?: Doc; status: number }> = {
  "/app/ping": { method: "GET", status: 204 },
  "/app/transcript": { method: "POST", body: full(), status: 204 },
  "/app/device": { method: "POST", body: { environment: "sandbox", token: "ab".repeat(32) }, status: 204 },
  "/app/orders/claim": { method: "POST", status: 200 },
  "/app/orders/result": { method: "POST", body: done(1), status: 204 },
};
const call = (url: string, path: string, token: string) => {
  const { method, body } = CALLS[path];
  return fetch(`${url}${path}`, {
    method, body: body === undefined ? undefined : JSON.stringify(body),
    headers: { authorization: `Bearer ${token}`, "x-device": DEVICE, ...(body === undefined ? {} : { "content-type": "application/json" }) },
  });
};
const post = (url: string, path: string, token: string) =>
  fetch(`${url}${path}`, { method: "POST", headers: { authorization: `Bearer ${token}`, "x-device": DEVICE } });
async function bare(answer: Response, status: number, note: string): Promise<void> {
  assert.equal(answer.status, status, note);
  assert.equal(await answer.text(), "", `${note}: Körper`);
  assert.equal(answer.headers.get("cache-control"), "no-store", `${note}: cache-control`);
}

test("#310-T1: ein gesperrtes Konto bekommt auf jedem Weg unter /app/ 403 ohne Körper", async (t) => {
  const { url, pool, account } = await dienst(t);
  const { id, token } = await account("sub.gesperrt");
  await block(pool, id);
  assert.ok(APP_PATHS.length >= 5, "zu wenige App-Wege in ROUTES");
  assert.deepEqual(Object.keys(CALLS).sort(), [...APP_PATHS].sort(), "ein neuer Weg unter /app/ braucht eine Anfrage in CALLS");
  for (const path of APP_PATHS) await bare(await call(url, path, token), 403, path);
});

test("#310-T2: die Sperre schreibt und liefert nichts; ein freies Konto merkt nichts, eine unbekannte Sitzung bleibt 401", async (t) => {
  const { url, pool, account } = await dienst(t);
  const closed = await account("sub.gesperrt");
  const free = await account("sub.frei");
  const old = empty({ generatedAt: "2026-12-06T08:00:00Z" });
  for (const [n, who] of [[2, closed], [1, free]] as const) {
    assert.equal(await putTranscript(pool, who.id, old, NOW), "stored");
    assert.equal(await putOrder(pool, who.id, order(n), NOW), "stored");
  }
  await block(pool, closed.id);
  const state = async () => ({
    transcripts: (await pool.query("SELECT doc, generated_at FROM transcripts WHERE account_id = $1", [closed.id])).rows,
    orders: (await pool.query("SELECT * FROM orders WHERE account_id = $1", [closed.id])).rows,
    devices: (await pool.query("SELECT * FROM device_tokens WHERE account_id = $1", [closed.id])).rows,
  });
  const before = await state();
  for (const path of APP_PATHS) {
    await bare(await call(url, path, closed.token), 403, `gesperrt ${path}`);
    const answer = await call(url, path, free.token);
    assert.equal(answer.status, CALLS[path].status, `frei ${path}`);
    await answer.text();
    await bare(await call(url, path, "unbekannt"), 401, `unbekannt ${path}`);
  }
  assert.deepEqual(await state(), before);
  assert.deepEqual([before.transcripts.length, before.orders.length, before.devices.length], [1, 1, 0]);
});

test("#310-T4: admit weist ein gesperrtes Konto ab, bei offener Tür und bei einer Liste", async (t) => {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  const closed = await findOrCreate(pool, "sub.gesperrt");
  const free = await findOrCreate(pool, "sub.frei");
  await block(pool, closed);
  for (const door of [OPEN, { open: true, perDay: 1 } as Door, new Set(["sub.gesperrt", "sub.frei"])]) {
    assert.equal(await admit(pool, "sub.gesperrt", door), null);
    assert.equal(await admit(pool, "sub.frei", door), free);
  }
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM accounts")).rows[0].n, 2);
  const row = (await pool.query("SELECT blocked_at FROM accounts WHERE id = $1", [closed])).rows[0];
  assert.notEqual(row.blocked_at, null, "Anmelden hebt die Sperre nicht auf");
  await unblock(pool, closed);
  assert.equal(await admit(pool, "sub.gesperrt", OPEN), closed);
});

test("#310-T5: Abmelden und Konto löschen gelingen trotz Sperre", async (t) => {
  const { url, pool, account } = await dienst(t);
  const { id, token } = await account("sub.gesperrt");
  const second = await createSession(pool, id);
  assert.equal((await call(url, "/app/device", token)).status, 204);
  assert.equal(await putTranscript(pool, id, full(), NOW), "stored");
  await block(pool, id);
  assert.equal((await post(url, "/auth/logout", token)).status, 204);
  const left = await ownRows(pool, id);
  assert.deepEqual([left.sessions, left.device_tokens], [1, 0]);
  await bare(await call(url, "/app/ping", token), 401, "nach dem Abmelden");
  assert.equal((await post(url, "/auth/delete", second)).status, 204);
  assert.ok(Object.values(await ownRows(pool, id)).every((n) => n === 0), "Reste des Kontos");
});

test("#310-T6: nach der Freigabe gilt dieselbe Sitzung sofort wieder", async (t) => {
  const { url, pool, account } = await dienst(t);
  const { id, token } = await account("sub.gesperrt");
  await block(pool, id);
  await bare(await call(url, "/app/ping", token), 403, "gesperrt");
  await unblock(pool, id);
  await bare(await call(url, "/app/ping", token), 204, "freigegeben");
});

test("#310-T7: Tür wieder als Liste: Sitzungen bleiben, erst der Befehl des Runbooks sperrt alle anderen", async (t) => {
  const first = await dienst(t);
  const listed = await first.account("sub.liste");
  const other = await first.account("sub.andere");
  await bare(await call(first.url, "/app/ping", other.token), 204, "offene Tür");
  // Neustart auf derselben Datenbank, jetzt mit Liste.
  await first.close();
  const { url } = await dienst(t, { databaseUrl: first.databaseUrl, auth: { allowedSubs: new Set(["sub.liste"]) } });
  await bare(await call(url, "/app/ping", other.token), 204, "nicht auf der Liste");
  assert.equal(await admit(first.pool, "sub.andere", new Set(["sub.liste"])), null, "Anmelden nur mit Liste");
  await blockAllBut(first.pool, ["sub.liste"]);
  await bare(await call(url, "/app/ping", other.token), 403, "nach dem Befehl");
  await bare(await call(url, "/app/ping", listed.token), 204, "auf der Liste");
});

test("#310-T8: nach Migration 007 sind bestehende Konten frei", async (t) => {
  const pool = await freshPool(t);
  const dir = mkdtempSync(join(tmpdir(), "restock-migrations-"));
  t.after(async () => rmSync(dir, { recursive: true, force: true }));
  for (const name of readdirSync(migrations)) if (name < "007") cpSync(join(migrations, name), join(dir, name));
  assert.equal((await migrate(pool, dir)).length, 6);
  const id = await findOrCreate(pool, "sub.alt");
  cpSync(join(migrations, "007_account_block.sql"), join(dir, "007_account_block.sql"));
  assert.deepEqual(await migrate(pool, dir), ["007_account_block.sql"]);
  assert.deepEqual((await pool.query("SELECT id, blocked_at FROM accounts")).rows, [{ id, blocked_at: null }]);
});
