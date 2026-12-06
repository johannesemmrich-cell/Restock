// Aus dem Healthy-Habits-Dienst (server/test/main.test.ts @ d3888a1) gekürzt: nur Gerüstfälle (health, 503, 404, Erholung, Stopp)
import { test } from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import { createServer } from "node:net";
import pg from "pg";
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
