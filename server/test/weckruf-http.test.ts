// D7 (#287, AC-1, AC-2, AC-7, AC-8) über HTTP: POST /app/device gegen den laufenden Dienst mit echtem Postgres, ohne APNs-Konfiguration;
// dazu der Prozessstart mit halber Konfiguration (Exit 1).
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import pg from "pg";
import { createSession, findOrCreate } from "../src/accounts.ts";
import { databaseUrl, service, type T } from "./service.ts";

const hex = () => randomBytes(32).toString("hex");
const valid = () => ({ token: hex(), environment: "sandbox" });

async function dienst(t: T) {
  const running = await service(t);
  await running.ready;
  const pool = new pg.Pool({ connectionString: databaseUrl, options: `-c search_path=${running.schema}` });
  t.after(() => pool.end());
  const account = await findOrCreate(pool, "sub.henning");
  const session = await createSession(pool, account);
  const rows = async (id = account) => (await pool.query("SELECT device, token, environment FROM device_tokens WHERE account_id = $1", [id])).rows;
  return { ...running, pool, account, session, rows };
}
type Over = { auth?: string | null; device?: string | null; type?: string | null; body?: string; method?: string };
function call(url: string, session: string, over: Over = {}) {
  const headers: Record<string, string> = {};
  if (over.auth !== null) headers.authorization = over.auth ?? `Bearer ${session}`;
  if (over.device !== null) headers["x-device"] = over.device ?? randomUUID();
  if (over.type !== null) headers["content-type"] = over.type ?? "application/json";
  const method = over.method ?? "POST";
  return fetch(`${url}/app/device`, { method, headers, body: method === "GET" ? undefined : over.body ?? JSON.stringify(valid()) });
}

test("AC-1: 204, genau eine Zeile; dasselbe Gerät ersetzt sie; ein Token zieht zu anderem Gerät um", async (t) => {
  const d = await dienst(t);
  const device = randomUUID();
  const first = await call(d.url, d.session, { device });
  assert.equal(first.status, 204);
  assert.equal(first.headers.get("cache-control"), "no-store");
  assert.equal((await d.rows()).length, 1);
  const body = valid();
  assert.equal((await call(d.url, d.session, { device, body: JSON.stringify(body) })).status, 204);
  assert.deepEqual((await d.rows()).map((row) => row.token), [body.token]);
  const other = randomUUID();
  assert.equal((await call(d.url, d.session, { device: other, body: JSON.stringify(body) })).status, 204);
  assert.deepEqual((await d.rows()).map((row) => row.device), [other], "nie zwei Zeilen mit demselben Token");
});

test("AC-1: über zehn Geräte weichen die ältesten", async (t) => {
  const d = await dienst(t);
  for (let i = 0; i < 12; i++) assert.equal((await call(d.url, d.session)).status, 204);
  assert.equal((await d.rows()).length, 10);
});

test("AC-2: ungültige Anfragen werden ohne Körper abgelehnt, nichts wird gespeichert", async (t) => {
  const d = await dienst(t);
  const big = JSON.stringify({ ...valid(), pad: "x".repeat(17 * 1024) });
  const cases: [string, Over, number][] = [
    ["ohne Bearer", { auth: null }, 401],
    ["unbekannte Sitzung", { auth: "Bearer gibt-es-nicht" }, 401],
    ["ohne X-Device", { device: null }, 400],
    ["ungültiges X-Device", { device: "kein-uuid" }, 400],
    ["falscher Content-Type", { type: "text/plain" }, 415],
    ["ohne Content-Type", { type: null }, 415],
    ["zu großer Body", { body: big }, 413],
    ["kaputtes JSON", { body: "{kein json" }, 400],
    ["Token kein Hex", { body: JSON.stringify({ token: "zz".repeat(32), environment: "sandbox" }) }, 400],
    ["Token ungerade", { body: JSON.stringify({ token: `${hex()}a`, environment: "sandbox" }) }, 400],
    ["Token zu kurz", { body: JSON.stringify({ token: "ab".repeat(31), environment: "sandbox" }) }, 400],
    ["Token zu lang", { body: JSON.stringify({ token: "ab".repeat(101), environment: "sandbox" }) }, 400],
    ["unbekannte Umgebung", { body: JSON.stringify({ token: hex(), environment: "dev" }) }, 400],
    ["kein Objekt", { body: "[]" }, 400],
  ];
  for (const [name, over, status] of cases) {
    const answer = await call(d.url, d.session, over);
    assert.equal(answer.status, status, name);
    assert.equal(await answer.text(), "", `${name}: ohne Körper`);
    if (status !== 413) assert.equal(answer.headers.get("cache-control"), "no-store", name);
  }
  assert.equal((await d.rows()).length, 0, "nichts gespeichert");
  const get = await call(d.url, d.session, { method: "GET" });
  assert.equal(get.status, 405);
  assert.equal(get.headers.get("allow"), "POST");
});

test("AC-7: ohne APNs-Konfiguration speichert /app/device trotzdem und der Dienst läuft", async (t) => {
  const d = await dienst(t);
  assert.equal((await call(d.url, d.session)).status, 204);
  assert.equal((await d.rows()).length, 1);
  assert.equal((await fetch(`${d.url}/health`)).status, 200);
});

test("AC-8: POST /auth/delete räumt die Geräte des Kontos, das zweite Konto bleibt", async (t) => {
  const d = await dienst(t);
  const second = await findOrCreate(d.pool, "sub.zweit");
  const secondSession = await createSession(d.pool, second);
  assert.equal((await call(d.url, d.session)).status, 204);
  assert.equal((await call(d.url, secondSession)).status, 204);
  const gone = await fetch(`${d.url}/auth/delete`, { method: "POST", headers: { authorization: `Bearer ${d.session}` } });
  assert.equal(gone.status, 204);
  assert.equal((await d.rows()).length, 0);
  assert.equal((await d.rows(second)).length, 1);
});

test("AC-7: als Prozess mit halber APNS_*-Konfiguration endet der Dienst mit Exit 1 und nennt nur den Namen", () => {
  const child = spawnSync(process.execPath, [join(import.meta.dirname, "../src/main.ts")], {
    env: {
      PATH: process.env.PATH ?? "", DATABASE_URL: "postgres://geheim-nutzer:geheim-passwort@127.0.0.1:1/postgres",
      PUBLIC_URL: "https://claude.example.test", ALLOWED_APPLE_SUBS: "sub.a", APNS_TEAM_ID: "TEAM123456", APNS_KEY_ID: "GEHEIM-KEYID",
    },
    encoding: "utf8", timeout: 20_000,
  });
  assert.equal(child.status, 1);
  const output = child.stdout + child.stderr;
  assert.match(output, /APNS_/);
  for (const secret of ["TEAM123456", "GEHEIM-KEYID", "geheim-passwort"]) assert.ok(!output.includes(secret), `Ausgabe nennt ${secret}`);
});
