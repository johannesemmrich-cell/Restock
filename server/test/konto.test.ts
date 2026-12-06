// AC-5, AC-6, AC-7 (Issue #282): Tür, Abmelden, Löschen gegen echtes Postgres; die Vorlage steht in server/test/accounts.test.ts @ d3888a1 (Healthy Habits)
import { test } from "node:test";
import assert from "node:assert/strict";
import { join } from "node:path";
import type pg from "pg";
import { admit, allowedSubsFromEnv, createSession, deleteAccount, endSession, findOrCreate, resolveSession } from "../src/accounts.ts";
import { encryptToken, storeRefreshToken } from "../src/apple-vault.ts";
import { migrate } from "../src/migrate.ts";
import { start } from "../src/main.ts";
import { freshPool } from "./db.ts";
import { fillAccount, fillGrantId, noRows, OWN_TABLES, ownRows } from "./fixtures.ts";

const migrations = join(import.meta.dirname, "../migrations");
async function migrated(t: Parameters<typeof freshPool>[0]): Promise<pg.Pool> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return pool;
}
const count = async (pool: pg.Pool, table: string) => Number((await pool.query(`SELECT count(*) FROM ${table}`)).rows[0].count);

test("AC-7: die Migration 002 legt apple_tokens an, Schlüssel (Konto, Client), Fremdschlüssel auf accounts", async (t) => {
  const pool = await migrated(t);
  assert.notEqual((await pool.query("SELECT to_regclass('apple_tokens') AS oid")).rows[0].oid, null);
  const id = await findOrCreate(pool, "sub.a");
  const blob = encryptToken(Buffer.alloc(32, 1), id, "T");
  assert.equal(await storeRefreshToken(pool, id, blob, "client.a"), true);
  assert.equal(await storeRefreshToken(pool, id, blob, "client.b"), true);
  assert.equal(await storeRefreshToken(pool, id, blob, "client.a"), true, "dasselbe Paar ersetzt");
  assert.equal(await count(pool, "apple_tokens"), 2);
  assert.equal(await storeRefreshToken(pool, "kein-konto", blob, "client.a"), false);
});

test("AC-5: die Tür lässt nur Kennungen von der Liste ein, auch bei bestehendem Konto, und schreibt sonst nichts", async (t) => {
  const pool = await migrated(t);
  const list = new Set(["sub-a", "sub-b"]);
  assert.equal(await admit(pool, "sub-x", list), null);
  assert.equal(await count(pool, "accounts"), 0, "nichts geschrieben");
  const a = await admit(pool, "sub-a", list);
  assert.ok(typeof a === "string" && a !== "");
  assert.equal(await admit(pool, "sub-a", list), a, "dasselbe Konto");
  const same = await Promise.all(Array.from({ length: 8 }, () => admit(pool, "sub-b", list)));
  assert.equal(new Set(same).size, 1, "gleichzeitig: ein Konto");
  assert.equal(await count(pool, "accounts"), 2);
  assert.equal(await admit(pool, "sub-a", new Set(["sub-b"])), null, "bestehendes Konto, Kennung nicht mehr auf der Liste");
});

test("AC-5: allowedSubsFromEnv verlangt eine Liste und nennt nie einen Wert", () => {
  for (const env of [{}, { ALLOWED_APPLE_SUBS: "" }, { ALLOWED_APPLE_SUBS: "   " }]) {
    assert.throws(() => allowedSubsFromEnv(env), (error: Error) => error.message === "ALLOWED_APPLE_SUBS" && !String(error.stack).includes("   "), JSON.stringify(env));
  }
  for (const value of ["a,,b", "a,", ",a", "*", "a,*", " , "]) {
    assert.throws(() => allowedSubsFromEnv({ ALLOWED_APPLE_SUBS: value }), (error: Error) => {
      assert.equal(error.message, "ALLOWED_APPLE_SUBS");
      assert.ok(!String(error.stack).includes("a,"), "Wert im Stack");
      return true;
    }, value);
  }
  assert.deepEqual(allowedSubsFromEnv({ ALLOWED_APPLE_SUBS: "a, b ,c" }), new Set(["a", "b", "c"]));
  assert.deepEqual(allowedSubsFromEnv({ ALLOWED_APPLE_SUBS: "nur-eine" }), new Set(["nur-eine"]));
});

test("AC-5: start() ohne Tür wirft, bevor ein Port geöffnet wird", async () => {
  await assert.rejects(
    start({ databaseUrl: "postgres://x@127.0.0.1:1/x", port: 0, migrationsDir: migrations } as Parameters<typeof start>[0]),
    (error: Error) => /allowedSubs/.test(error.message) && !error.message.includes("postgres://"),
  );
});

test("AC-6: endSession beendet genau eine Sitzung, eine unbekannte ist false", async (t) => {
  const pool = await migrated(t);
  const id = await findOrCreate(pool, "sub.a");
  const first = await createSession(pool, id);
  const second = await createSession(pool, id);
  assert.equal(await endSession(pool, first), true);
  assert.equal(await resolveSession(pool, first), null);
  assert.equal(await resolveSession(pool, second), id);
  assert.equal(await endSession(pool, first), false);
  assert.equal(await endSession(pool, ""), false);
});

// Alle Tabellen mit einer Spalte account_id (oder accounts selbst): so fällt eine später ergänzte Tabelle sofort auf.
async function accountTables(pool: pg.Pool): Promise<string[]> {
  const rows = await pool.query(
    "SELECT table_name FROM information_schema.columns WHERE table_schema = current_schema() AND column_name = 'account_id' ORDER BY table_name",
  );
  return rows.rows.map((row: { table_name: string }) => row.table_name);
}

test("AC-7: deleteAccount lässt in keiner Tabelle mit account_id eine Zeile zurück und rührt das andere Konto nicht an", async (t) => {
  const pool = await migrated(t);
  const doomed = await findOrCreate(pool, "sub.weg");
  const other = await findOrCreate(pool, "sub.bleibt");
  await fillAccount(pool, doomed);
  await storeRefreshToken(pool, doomed, encryptToken(Buffer.alloc(32, 2), doomed, "T"), "fuell.client");
  await fillAccount(pool, other);
  await storeRefreshToken(pool, other, encryptToken(Buffer.alloc(32, 3), other, "T"), "fuell.client");
  const before = await ownRows(pool, other);
  assert.ok(Object.values(await ownRows(pool, doomed)).every((n) => n >= 1), "Füllung deckt jede Tabelle ab");

  const deletion = await deleteAccount(pool, doomed);
  assert.equal(deletion.deleted, true);
  assert.deepEqual(deletion.tokens.map((token: { clientId: string }) => token.clientId), ["fuell.client"]);
  assert.deepEqual(await ownRows(pool, doomed), noRows);
  for (const table of await accountTables(pool)) {
    assert.equal(Number((await pool.query(`SELECT count(*) FROM ${table} WHERE account_id = $1`, [doomed])).rows[0].count), 0, table);
  }
  assert.deepEqual(await ownRows(pool, other), before, "das andere Konto bleibt unberührt");
  // D4 (#284, AC-16): die Interaktion der Füllung hängt nur über grant_id am Konto (account_id NULL) und muss trotzdem weg sein;
  // die vier OAuth-Zeilen des anderen Kontos (Grant, Access-, Refresh-Token, Interaktion) bleiben.
  const byGrant = async (grant: string) => Number((await pool.query("SELECT count(*) FROM oauth_records WHERE grant_id = $1", [grant])).rows[0].count);
  assert.equal(await byGrant(fillGrantId(doomed)), 0, "OAuth-Zeile des gelöschten Kontos übrig (nur über grant_id)");
  assert.equal(await byGrant(fillGrantId(other)), 4, "OAuth-Zeilen des anderen Kontos");
  assert.deepEqual((await accountTables(pool)).filter((name) => !(OWN_TABLES as readonly string[]).includes(name)), [],
    "eine neue Tabelle mit account_id gehört in OWN_TABLES und in deleteAccount");
});

test("AC-7: deleteAccount eines unbekannten oder schon gelöschten Kontos ändert nichts", async (t) => {
  const pool = await migrated(t);
  const id = await findOrCreate(pool, "sub.a");
  assert.deepEqual(await deleteAccount(pool, "kein-konto"), { deleted: false, tokens: [] });
  assert.equal((await deleteAccount(pool, id)).deleted, true);
  assert.deepEqual(await deleteAccount(pool, id), { deleted: false, tokens: [] });
});

// D4 (#284), Gegenprüfung Runde 2 (F009): jede der drei Stellen, an denen die Bibliothek das Konto im Payload einer Interaktion führt,
// einzeln. Die Zeilen tragen weder account_id noch grant_id; nur der eine JSON-Pfad nennt das Konto.
test("AC-16: deleteAccount räumt eine Interaktion über jeden der drei Payload-Pfade einzeln und lässt die des anderen Kontos stehen", async (t) => {
  const pool = await migrated(t);
  const [mine, other] = [await findOrCreate(pool, "sub.a"), await findOrCreate(pool, "sub.b")];
  const interaction = async (name: string, payload: object) => {
    await pool.query(
      "INSERT INTO oauth_records (model, id_hash, payload, uid, expires_at) VALUES ('Interaction', sha256(convert_to($1::text, 'UTF8')), $2, $1::text, now() + interval '10 minutes')",
      [name, JSON.stringify(payload)],
    );
  };
  const paths: Record<string, (account: string) => object> = {
    session: (account) => ({ kind: "Interaction", session: { accountId: account, uid: "s", cookie: "c" } }),
    result: (account) => ({ kind: "Interaction", result: { login: { accountId: account } } }),
    lastSubmission: (account) => ({ kind: "Interaction", lastSubmission: { login: { accountId: account } } }),
  };
  for (const [name, make] of Object.entries(paths)) {
    await interaction(`mine-${name}`, make(mine));
    await interaction(`other-${name}`, make(other));
  }
  // Gegenproben, die bleiben müssen: das Konto an einer anderen Stelle des Payloads und in einem anderen Modell.
  await interaction("elsewhere", { kind: "Interaction", params: { login_hint: mine } });
  await pool.query(
    "INSERT INTO oauth_records (model, id_hash, payload, uid) VALUES ('AppleLogin', sha256('x'::bytea), $1, 'x')",
    [JSON.stringify({ session: { accountId: mine } })],
  );
  const uids = async () => (await pool.query("SELECT uid FROM oauth_records ORDER BY uid")).rows.map((row) => row.uid);
  assert.equal((await uids()).length, 8);

  assert.equal((await deleteAccount(pool, mine)).deleted, true);
  assert.deepEqual(await uids(), ["elsewhere", "other-lastSubmission", "other-result", "other-session", "x"]);
  assert.equal((await deleteAccount(pool, other)).deleted, true);
  assert.deepEqual(await uids(), ["elsewhere", "x"], "jeder Pfad räumt auch das zweite Konto, nichts sonst");
});
