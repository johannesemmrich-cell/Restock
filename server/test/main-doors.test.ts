// Übernommen aus dem Healthy-Habits-Dienst (server/test/main-doors.test.ts @ d3888a1); angepasst (#284, D4, AC-22): Türen sind /mcp (POST, GET) und GET /app/ping; der Prozess bekommt PUBLIC_URL und die Pflicht-Tür ALLOWED_APPLE_SUBS, Apple- und OAuth-Variablen der Shell werden entfernt.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { createServer } from "node:net";
import { spawn } from "node:child_process";
import { join } from "node:path";
import pg from "pg";

const databaseUrl = process.env.DATABASE_URL;
if (!databaseUrl) throw new Error("DATABASE_URL fehlt: die Tests laufen nur gegen echtes Postgres");
const MAIN = join(import.meta.dirname, "../src/main.ts");
const META = "/.well-known/oauth-protected-resource/mcp";

async function freePort(): Promise<number> {
  const probe = createServer();
  await new Promise<void>((done) => probe.listen(0, "127.0.0.1", done));
  const port = (probe.address() as { port: number }).port;
  await new Promise((done) => probe.close(done));
  return port;
}

// #299 (T9, AC-5): mit der offenen Tür „*“ startet der Prozess genauso, und ohne Anmeldung bleibt jede Tür zu.
test("Türen im Betrieb: Prozess nach Migration -> /mcp (POST, GET) und /app/ping ohne Anmeldung 401", (t) => doors(t, "sub.henning"));
test("#299 T9/AC-5: mit der offenen Tür läuft der Prozess an der Türprüfung vorbei, jeder Weg bleibt ohne Anmeldung 401", (t) => doors(t, "*"));

async function doors(t: { after: (fn: () => unknown) => void }, allowed: string): Promise<void> {
  const schema = `t_${randomUUID().replaceAll("-", "")}`;
  const admin = new pg.Pool({ connectionString: databaseUrl });
  await admin.query(`CREATE SCHEMA ${schema}`);
  t.after(async () => { await admin.query(`DROP SCHEMA ${schema} CASCADE`); await admin.end(); });
  const url = new URL(databaseUrl!);
  url.searchParams.set("options", `-c search_path=${schema}`);
  const port = await freePort();
  const root = `http://127.0.0.1:${port}`;
  // Ohne den Kontext des Testläufers und ohne Apple-, OAuth- oder APNs-Variablen dieser Shell; PUBLIC_URL und die Tür sind in Restock Pflicht.
  const inherited = Object.entries(process.env).filter(([k]) => k !== "NODE_TEST_CONTEXT" && !k.startsWith("APPLE_") && !k.startsWith("OAUTH_") && !k.startsWith("APNS_") && k !== "NEW_ACCOUNTS_PER_DAY");
  const settings = { ...Object.fromEntries(inherited), HOST: "127.0.0.1", DATABASE_URL: url.toString(), PORT: String(port), PUBLIC_URL: root, ALLOWED_APPLE_SUBS: allowed };
  const proc = spawn(process.execPath, [MAIN], { env: settings, stdio: ["ignore", "pipe", "pipe"] });
  let output = "";
  proc.stdout.on("data", (c) => { output += c; });
  proc.stderr.on("data", (c) => { output += c; });
  t.after(() => { proc.kill("SIGKILL"); });
  let up = false;
  const deadline = Date.now() + 15000;
  while (Date.now() < deadline && !up) {
    up = (await fetch(`${root}/health`).catch(() => undefined))?.status === 200;
    if (!up) await new Promise((done) => setTimeout(done, 100));
  }
  assert.ok(up, output);

  const mcpPost = await fetch(`${root}/mcp`, { method: "POST", headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize",
      params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "probe", version: "1" } } }) });
  assert.equal(mcpPost.status, 401, "POST /mcp");
  // Prüfliste Nr. 1: der Verbinden-Knopf erscheint nur bei 401 mit WWW-Authenticate samt resource_metadata.
  const challenge = String(mcpPost.headers.get("www-authenticate"));
  assert.ok(challenge.includes(`resource_metadata="${root}${META}"`), challenge);
  assert.equal((await fetch(`${root}/mcp`, { headers: { Accept: "text/event-stream" } })).status, 401, "GET /mcp");
  assert.equal((await fetch(`${root}/app/ping`)).status, 401, "GET /app/ping");
  assert.equal((await fetch(`${root}${META}`)).status, 200, "Metadaten der Ressource");
}

// #314-T11/AC-11 (Nachtrag #284): genau eine OAUTH_*-Variable beendet den Prozess vor Pool und Port mit Exit 1; die Meldung
// nennt nur den Namen der fehlenden Variable, nie einen Wert.
for (const [present, missing] of [["OAUTH_COOKIE_KEYS", "OAUTH_SIGNING_JWK"], ["OAUTH_SIGNING_JWK", "OAUTH_COOKIE_KEYS"]]) {
  test(`#314-T11/AC-11: nur ${present} gesetzt -> Exit 1 und „oauth config invalid: ${missing}“ ohne Wert`, async () => {
    const secret = `geheimer-wert-${randomUUID()}`;
    const inherited = Object.entries(process.env).filter(([k]) => k !== "NODE_TEST_CONTEXT" && !k.startsWith("APPLE_") && !k.startsWith("OAUTH_") && !k.startsWith("APNS_"));
    const port = await freePort();
    const settings = {
      ...Object.fromEntries(inherited), HOST: "127.0.0.1", DATABASE_URL: databaseUrl!, PORT: String(port),
      PUBLIC_URL: `http://127.0.0.1:${port}`, ALLOWED_APPLE_SUBS: "sub.henning", [present]: secret,
    };
    const proc = spawn(process.execPath, [MAIN], { env: settings, stdio: ["ignore", "pipe", "pipe"] });
    let output = "";
    proc.stdout.on("data", (c) => { output += c; });
    proc.stderr.on("data", (c) => { output += c; });
    const code = await new Promise<number | null>((done) => {
      const timer = setTimeout(() => { proc.kill("SIGKILL"); done(null); }, 15000);
      proc.once("exit", (exit) => { clearTimeout(timer); done(exit); });
    });
    assert.equal(code, 1, output);
    assert.ok(output.includes(`oauth config invalid: ${missing}`), output);
    assert.ok(!output.includes(secret), "die Meldung nennt einen Wert");
    // Der Port wurde nie belegt.
    assert.equal(await fetch(`http://127.0.0.1:${port}/health`).catch(() => undefined), undefined);
  });
}
