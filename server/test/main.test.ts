// Aus dem Healthy-Habits-Dienst (server/test/main.test.ts @ d3888a1) gekürzt: nur Gerüstfälle (health, 503, 404, Erholung, Stopp)
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import http from "node:http";
import { createServer } from "node:net";
import pg from "pg";
import { findOrCreate } from "../src/accounts.ts";
import { listDevices, putDevice } from "../src/devices.ts";
import { start } from "../src/main.ts";
import { ErrorWindow } from "../src/health.ts";
import { health, migrations, service, type T } from "./service.ts";

function capturedLines(t: T): string[] {
  const lines: string[] = [];
  for (const name of ["log", "error"]) t.mock.method(console, name, (...args: unknown[]) => { lines.push(args.map(String).join(" ")); });
  return lines;
}

async function freePort(): Promise<number> {
  const probe = createServer();
  await new Promise<void>((done) => probe.listen(0, "127.0.0.1", done));
  const port = (probe.address() as { port: number }).port;
  await new Promise((done) => probe.close(done));
  return port;
}

const connections = async (admin: pg.Pool, name: string) =>
  Number((await admin.query("SELECT count(*) AS n FROM pg_stat_activity WHERE application_name = $1", [name])).rows[0].n);

test("T1/AC-1: nach ready antwortet /health mit 200 und genau fünf Schlüsseln", async (t) => {
  const { url, ready } = await service(t);
  await ready;
  const { status, body } = await health(url);
  assert.equal(status, 200);
  assert.deepEqual(Object.keys(body).sort(), ["db", "errorRate", "migrated", "requests", "status"]);
  assert.equal(body.status, "ok");
  assert.equal(body.db, "up");
  assert.equal(body.migrated, true);
  assert.equal(body.errorRate, 0);
});

test("T1/AC-1: ohne Datenbank antwortet /health 503 ohne Verbindungsdaten, ready scheitert, close wirft nicht", async () => {
  const port = await freePort();
  const running = await start({
    databaseUrl: `postgres://geheim-nutzer:geheim-passwort@127.0.0.1:${port}/postgres`, port: 0, migrationsDir: migrations, auth: { allowedSubs: new Set(["sub.henning"]) },
    retryMs: 50, maxAttempts: 20,
  });
  const refused = assert.rejects(running.ready);
  const answer = await fetch(`${running.url}/health`);
  const text = await answer.text();
  assert.equal(answer.status, 503);
  assert.equal(JSON.parse(text).migrated, false);
  assert.equal(JSON.parse(text).status, "unavailable");
  for (const secret of ["geheim-nutzer", "geheim-passwort", "127.0.0.1", String(port), "postgres://"]) {
    assert.ok(!text.includes(secret), `Body nennt ${secret}`);
  }
  await refused;
  await assert.doesNotReject(running.close());
});

test("AC-1: ein unbekannter Pfad antwortet 404 ohne Text und zählt im nächsten /health", async (t) => {
  const { url, ready } = await service(t);
  await ready;
  const before = (await health(url)).body.requests;
  const missing = await fetch(`${url}/gibt-es-nicht`);
  assert.equal(missing.status, 404);
  assert.equal(await missing.text(), "");
  assert.equal((await health(url)).body.requests, before + 1);
});

test("AC-1: beendete Pool-Verbindungen lassen den Prozess leben, /health erholt sich binnen 5 s ohne Fehlertext im Log", async (t) => {
  const { url, ready, admin, applicationName } = await service(t);
  await ready;
  assert.equal((await health(url)).status, 200);
  const lines = capturedLines(t);
  await admin.query("SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name = $1", [applicationName]);
  const deadline = Date.now() + 5000;
  let last = await health(url);
  while (last.status !== 200 && Date.now() < deadline) {
    await new Promise((done) => setTimeout(done, 100));
    last = await health(url);
  }
  assert.equal(last.status, 200);
  for (const line of lines) assert.ok(!/terminat|administrator/i.test(line), line);
});

test("AC-1: close beendet Server und Pool, ein zweites close wirft nicht, Keep-Alive hält es nicht auf", async (t) => {
  const { url, ready, close, admin, applicationName } = await service(t);
  await ready;
  const agent = new http.Agent({ keepAlive: true });
  await new Promise<void>((done, fail) => {
    http.get(`${url}/health`, { agent }, (answer) => { answer.resume(); answer.on("end", done); }).on("error", fail);
  });
  const began = Date.now();
  await close();
  assert.ok(Date.now() - began < 2000, `close dauerte ${Date.now() - began} ms`);
  await assert.rejects(fetch(`${url}/health`));
  let open = await connections(admin, applicationName);
  for (let i = 0; open > 0 && i < 20; i++) {
    await new Promise((done) => setTimeout(done, 50));
    open = await connections(admin, applicationName);
  }
  assert.equal(open, 0, "der Pool hält noch Verbindungen");
  await assert.doesNotReject(close());
  agent.destroy();
});

test("AC-1: ErrorWindow schlägt nur über der Hälfte von mindestens 20 Antworten an und vergisst nach fünf Minuten", () => {
  let clock = 1_000_000;
  const fill = (fives: number, total: number) => {
    const window = new ErrorWindow(() => clock);
    for (let i = 0; i < total; i++) window.record(i < fives ? 500 : 200);
    return window;
  };
  assert.equal(fill(19, 19).tripped(), false);
  const eleven = fill(11, 20);
  assert.equal(eleven.tripped(), true);
  assert.equal(eleven.stats().errorRate, 0.55);
  assert.equal(fill(10, 20).tripped(), false);
  clock += 300_001;
  assert.deepEqual(eleven.stats(), { requests: 0, errors: 0, errorRate: 0 });
});

// D4 (#284), Gegenprüfung Runde 1: start() ohne oauth.publicUrl (nur in Tests möglich, der Prozess reicht PUBLIC_URL immer durch).
// Ohne öffentliche Adresse gibt es keine Ressource und keinen Aussteller: /mcp bleibt zu, nichts wird aus dem Host geraten.
test("D4: ohne oauth.publicUrl ist /mcp 401, der Metadatenpfad 404, der Aussteller 503 und /health 200", async (t) => {
  const running = await service(t);
  await running.ready;
  const init = JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize",
    params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "probe", version: "1" } } });
  for (const authorization of [undefined, "Bearer irgendwas"]) {
    const mcp = await fetch(`${running.url}/mcp`, { method: "POST", body: init,
      headers: { "content-type": "application/json", accept: "application/json, text/event-stream", ...(authorization ? { authorization } : {}) } });
    assert.equal(mcp.status, 401, `POST /mcp mit ${authorization}`);
    assert.equal(mcp.headers.get("www-authenticate"), "Bearer", "kein resource_metadata ohne öffentliche Adresse");
    assert.equal(await mcp.text(), "");
  }
  assert.equal((await fetch(`${running.url}/mcp`)).status, 401, "GET /mcp");
  const meta = await fetch(`${running.url}/.well-known/oauth-protected-resource/mcp`);
  assert.equal(meta.status, 404);
  assert.equal(await meta.text(), "");
  for (const path of ["/.well-known/oauth-authorization-server", "/.well-known/openid-configuration", "/oauth/jwks", "/oauth/auth", "/oauth/token"]) {
    const answer = await fetch(`${running.url}${path}`);
    assert.equal(answer.status, 503, path);
    assert.equal(await answer.text(), "", path);
  }
  assert.equal((await health(running.url)).status, 200);
});

// #389: der Aufräumlauf im Dienst. Ein erster Dienst legt das Schema an und endet; der geprüfte startet danach auf demselben Schema.
const pause = (ms: number) => new Promise((done) => setTimeout(done, ms));
async function until(what: string, check: () => Promise<boolean> | boolean): Promise<void> {
  const deadline = Date.now() + 10_000;
  while (!(await check())) {
    assert.ok(Date.now() < deadline, `nicht eingetreten: ${what}`);
    await pause(20);
  }
}
async function prepared(t: T) {
  const first = await service(t);
  await first.ready;
  await first.close();
  const pool = new pg.Pool({ connectionString: first.databaseUrl });
  t.after(() => pool.end());
  const account = await findOrCreate(pool, "sub.henning");
  const secrets = [account];
  // Eine Gerätezeile von vor zwei Stunden, das Konto hat keine Sitzung.
  const stale = async () => {
    const [device, token] = [randomUUID(), randomBytes(32).toString("hex")];
    secrets.push(device, token);
    await putDevice(pool, account, device, { token, environment: "production" });
    await pool.query("UPDATE device_tokens SET updated_at = now() - interval '2 hours' WHERE device = $1", [device]);
  };
  const again = async (options: Record<string, unknown> = {}) => {
    const running = await start({ databaseUrl: first.databaseUrl, port: 0, migrationsDir: migrations, auth: { allowedSubs: new Set(["sub.henning"]) }, ...options });
    t.after(() => running.close());
    return running;
  };
  return { pool, account, secrets, stale, again, gone: async () => (await listDevices(pool, account)).length === 0 };
}
const sweeps = (lines: string[]) => lines.filter((line) => line.includes("device sweep"));

test("#389-T7: der Dienst räumt nach dem Start und danach im Takt, das Log nennt nur die Anzahl", async (t) => {
  const d = await prepared(t);
  await d.stale();
  const lines = capturedLines(t);
  const running = await d.again({ sweepMs: 100 });
  await running.ready;
  await until("der erste Lauf räumt", d.gone);
  await d.stale();
  await until("ein späterer Lauf räumt", d.gone);
  await until("ein Lauf ohne Fund steht im Log", () => sweeps(lines).some((line) => line.endsWith(" device sweep removed=0")));
  assert.equal(sweeps(lines).filter((line) => line.endsWith(" device sweep removed=1")).length, 2);
  for (const line of sweeps(lines)) assert.match(line, /^\S+ device sweep removed=\d+$/);
  for (const secret of d.secrets) assert.ok(!lines.some((line) => line.includes(secret)), "keine Kennung, kein Token im Log");
});

test("#389-T7: ohne eigenen Takt läuft nach dem Start genau ein Lauf", async (t) => {
  const d = await prepared(t);
  await d.stale();
  const lines = capturedLines(t);
  const running = await d.again();
  await running.ready;
  await until("der erste Lauf räumt", d.gone);
  await pause(500);
  assert.equal(sweeps(lines).length, 1);
});

test("#389-T7: ein wartender erster Lauf verzögert ready nicht", async (t) => {
  const d = await prepared(t);
  await d.stale();
  const lines = capturedLines(t);
  const holder = await d.pool.connect();
  try {
    await holder.query("BEGIN");
    await holder.query("SELECT 1 FROM device_tokens FOR UPDATE");
    const running = await d.again({ sweepMs: 100 });
    await running.ready;
    assert.equal((await health(running.url)).status, 200);
    await pause(300);
    assert.equal(sweeps(lines).length, 0, "der Lauf wartet noch");
  } finally {
    await holder.query("ROLLBACK");
    holder.release();
  }
  await until("danach räumt er", d.gone);
});

test("#389-T8: ein gescheiterter Lauf beendet weder Dienst noch Takt, nach close läuft keiner mehr", async (t) => {
  const d = await prepared(t);
  await d.stale();
  await d.pool.query("ALTER TABLE device_tokens RENAME TO device_tokens_weg");
  const lines = capturedLines(t);
  const running = await d.again({ sweepMs: 100 });
  await running.ready;
  const failed = () => sweeps(lines).filter((line) => line.endsWith(" device sweep failed"));
  await until("zwei Läufe scheitern", () => failed().length >= 2);
  assert.equal((await health(running.url)).status, 200);
  for (const line of sweeps(lines)) assert.match(line, /^\S+ device sweep failed$/, "fester Text, kein Fehlertext der Datenbank");
  await d.pool.query("ALTER TABLE device_tokens_weg RENAME TO device_tokens");
  await until("der nächste Lauf räumt", d.gone);
  await running.close();
  const [all, errors] = [sweeps(lines).length, failed().length];
  await d.stale();
  await pause(500);
  assert.equal(sweeps(lines).length, all, "nach close kein Lauf mehr");
  assert.equal(failed().length, errors, "nach close keine Fehlerzeile");
  assert.equal(await d.gone(), false);
});

// Ein Lauf wartet auf eine gesperrte Zeile, dann kommt close(); liefert das Log in dem Augenblick, in dem close() fertig ist.
async function closeDuringSweep(t: T, finish: (holder: pg.PoolClient, name: string) => Promise<unknown>) {
  const d = await prepared(t);
  await d.stale();
  const [lines, name] = [capturedLines(t), `sweep-${randomUUID()}`];
  const holder = await d.pool.connect();
  try {
    await holder.query("BEGIN");
    await holder.query("SELECT 1 FROM device_tokens FOR UPDATE");
    const running = await d.again({ sweepMs: 100, applicationName: name });
    await running.ready;
    await until("der Lauf wartet auf die Sperre", async () =>
      (await d.pool.query("SELECT 1 FROM pg_stat_activity WHERE application_name = $1 AND wait_event_type = 'Lock'", [name])).rowCount === 1);
    let atClose: string[] | undefined;
    const closing = running.close().then(() => { atClose = [...lines]; });
    await pause(200);
    assert.equal(atClose, undefined, "close wartet auf den Lauf");
    await finish(holder, name);
    await closing;
    await pause(300);
    return { d, lines, atClose: atClose ?? [] };
  } finally {
    await holder.query("ROLLBACK");
    holder.release();
  }
}

test("#389-T8: close wartet auf einen laufenden Lauf, er endet regulär", async (t) => {
  const { d, lines, atClose } = await closeDuringSweep(t, (holder) => holder.query("ROLLBACK"));
  assert.ok(await d.gone());
  assert.match(sweeps(atClose).join(), /^\S+ device sweep removed=1$/, "der Lauf ist fertig, bevor close fertig ist");
  assert.deepEqual(lines, atClose, "nach close keine Zeile mehr");
});

test("#389-T8: bricht die Verbindung des Laufs während close ab, entsteht keine Fehlerzeile", async (t) => {
  const { lines } = await closeDuringSweep(t, (holder, name) =>
    holder.query("SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE application_name = $1 AND wait_event_type = 'Lock'", [name]));
  assert.ok(!lines.some((line) => /failed|error/.test(line)), "keine Fehlerzeile");
});
