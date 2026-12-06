// AC-1 bis AC-7 über HTTP (Issue #282): Der Dienst läuft im Prozess gegen echtes Postgres, Apple ist ein Schein-Aussteller
// (eigenes RSA-Paar, Schein-fetch für Schlüssel, Token-Endpunkt und Widerruf). Muster der Hilfen: server/test/auth.test.ts.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash, generateKeyPairSync, randomBytes, sign } from "node:crypto";
import pg from "pg";
import { loadAppleConfig } from "../src/apple.ts";
import { databaseUrl, service, type T } from "./service.ts";

const NOW = 1_800_000_000_000;
const SEC = NOW / 1000;
const CLIENT = "com.johannesemmrich.Restock";
const SUB = "001234.abcdef0123456789.0042";
const RAW = "nonce-roh-0815";
const REFRESH = "GEHEIM-REFRESH";
const rsa = generateKeyPairSync("rsa", { modulusLength: 2048 });
const ec = generateKeyPairSync("ec", { namedCurve: "P-256" });
const JWK = { ...rsa.publicKey.export({ format: "jwk" }), kid: "K1", alg: "RS256", use: "sig" };
const config = loadAppleConfig({
  APPLE_TEAM_ID: "TEAM123456", APPLE_KEY_ID: "KEY1234567", APPLE_CLIENT_IDS: CLIENT,
  APPLE_PRIVATE_KEY: (ec.privateKey.export({ type: "pkcs8", format: "pem" }) as string).replace(/\n/g, "\\n"),
  APPLE_TOKEN_KEY: randomBytes(32).toString("base64"),
});

const seg = (x: unknown) => Buffer.from(JSON.stringify(x)).toString("base64url");
function jwt(over: Record<string, unknown> = {}, header: Record<string, unknown> = { alg: "RS256", kid: "K1" }): string {
  const nonce = createHash("sha256").update(RAW).digest("hex");
  const data = `${seg(header)}.${seg({ iss: "https://appleid.apple.com", aud: CLIENT, sub: SUB, iat: SEC, exp: SEC + 600, nonce, ...over })}`;
  return `${data}.${sign("sha256", Buffer.from(data), rsa.privateKey).toString("base64url")}`;
}

type Apple = { fetch: typeof fetch; calls: { url: string; form: URLSearchParams }[]; token: () => Response; keysUp: boolean };
function fakeApple(): Apple {
  const apple: Apple = {
    calls: [], keysUp: true,
    token: () => new Response(JSON.stringify({ refresh_token: REFRESH, id_token: jwt() }), { status: 200 }),
    fetch: (async (url: string, init?: RequestInit) => {
      const form = new URLSearchParams(String(init?.body ?? ""));
      apple.calls.push({ url: String(url), form });
      if (String(url).endsWith("/auth/keys")) return apple.keysUp ? new Response(JSON.stringify({ keys: [JWK] }), { status: 200 }) : new Response(null, { status: 500 });
      if (String(url).endsWith("/auth/token")) return apple.token();
      return new Response(null, { status: 200 });
    }) as unknown as typeof fetch,
  };
  return apple;
}

async function dienst(t: T, apple = fakeApple(), allowed = [SUB]) {
  const running = await service(t, { now: () => NOW, auth: { config, fetch: apple.fetch, allowedSubs: new Set(allowed) } });
  await running.ready;
  const pool = new pg.Pool({ connectionString: databaseUrl, options: `-c search_path=${running.schema}` });
  t.after(() => pool.end());
  return { ...running, apple, pool };
}
const post = (url: string, path: string, body?: unknown, headers: Record<string, string> = {}) =>
  fetch(`${url}${path}`, { method: "POST", headers: { "content-type": "application/json", ...headers }, body: body === undefined ? undefined : JSON.stringify(body) });
const login = (url: string, over: Record<string, unknown> = {}) => post(url, "/auth/apple", { identityToken: jwt(), nonce: RAW, code: "CODE", ...over });
const bearer = (token: string) => ({ authorization: `Bearer ${token}` });
const ping = (url: string, token: string) => fetch(`${url}/app/ping`, { headers: bearer(token) });
const rowsFor = async (pool: pg.Pool, id: string) => {
  const tables = (await pool.query("SELECT table_name FROM information_schema.columns WHERE table_schema = current_schema() AND column_name = 'account_id'")).rows;
  let total = (await pool.query("SELECT count(*)::int AS n FROM accounts WHERE id = $1", [id])).rows[0].n;
  for (const { table_name } of tables) total += (await pool.query(`SELECT count(*)::int AS n FROM ${table_name} WHERE account_id = $1`, [id])).rows[0].n;
  return total;
};

test("AC-1: anmelden, Sitzung öffnet /app/ping, ein Konto je Kennung auch bei gleichzeitiger Anmeldung", async (t) => {
  const { url, pool } = await dienst(t);
  const answers = await Promise.all([login(url), login(url), login(url)]);
  for (const answer of answers) assert.equal(answer.status, 200);
  assert.equal(answers[0].headers.get("cache-control"), "no-store");
  const { sessionToken } = (await answers[0].json()) as { sessionToken: string };
  assert.equal((await ping(url, sessionToken)).status, 204);
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM accounts")).rows[0].n, 1);
  const stored = await pool.query("SELECT client_id, refresh_token_enc FROM apple_tokens");
  assert.equal(stored.rows.length, 1);
  assert.equal(stored.rows[0].client_id, CLIENT);
  assert.ok(!Buffer.from(stored.rows[0].refresh_token_enc).includes(Buffer.from(REFRESH)), "Refresh-Token nicht im Klartext");
});

test("AC-2: ein ungültiges Identitätstoken gibt 401 (Schlüsselliste weg: 503), nie Körper, Sitzung oder Konto", async (t) => {
  const { url, pool, apple } = await dienst(t);
  const bad: Record<string, string> = {
    aussteller: jwt({ iss: "https://evil.example" }), empfaenger: jwt({ aud: "com.andere.App" }), nonce: jwt({ nonce: "00" }),
    abgelaufen: jwt({ exp: SEC - 3600 }), zukunft: jwt({ iat: SEC + 3600 }), algorithmus: jwt({}, { alg: "none", kid: "K1" }),
    kennung: jwt({}, { alg: "RS256", kid: "K9" }), kaputt: "kein.jwt",
  };
  for (const [name, identityToken] of Object.entries(bad)) {
    const answer = await login(url, { identityToken });
    assert.equal(answer.status, 401, name);
    assert.equal(await answer.text(), "", name);
  }
  assert.equal((await pool.query("SELECT (SELECT count(*) FROM accounts)::int + (SELECT count(*) FROM sessions)::int AS n")).rows[0].n, 0);
  assert.ok(!apple.calls.some((call) => call.url.endsWith("/auth/token")), "ohne gültiges Token wird kein Code eingelöst");
});

test("AC-2: Schlüsselliste nicht erreichbar gibt 503", async (t) => {
  const apple = fakeApple();
  apple.keysUp = false;
  const { url } = await dienst(t, apple);
  assert.equal((await login(url)).status, 503);
});

test("AC-3: Apple lehnt den Code ab, ist nicht erreichbar oder liefert eine andere sub: keine Sitzung", async (t) => {
  const apple = fakeApple();
  const { url, pool } = await dienst(t, apple, [SUB, "andere.sub"]);
  apple.token = () => new Response(JSON.stringify({ error: "invalid_grant" }), { status: 400 });
  assert.equal((await login(url)).status, 401);
  apple.token = () => new Response(null, { status: 503 });
  assert.equal((await login(url)).status, 401);
  apple.token = () => new Response(JSON.stringify({ refresh_token: REFRESH, id_token: jwt({ sub: "andere.sub" }) }), { status: 200 });
  assert.equal((await login(url)).status, 401);
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM sessions")).rows[0].n, 0);
});

test("AC-5: eine Kennung, die nicht auf der Liste steht, bekommt 401 ohne Konto", async (t) => {
  const { url, pool } = await dienst(t, fakeApple(), ["jemand.anders"]);
  const answer = await login(url);
  assert.equal(answer.status, 401);
  assert.equal(await answer.text(), "");
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM accounts")).rows[0].n, 0);
});

test("AC-6: abmelden beendet genau diese Sitzung", async (t) => {
  const { url } = await dienst(t);
  const a = ((await (await login(url)).json()) as { sessionToken: string }).sessionToken;
  const b = ((await (await login(url)).json()) as { sessionToken: string }).sessionToken;
  assert.equal((await post(url, "/auth/logout", undefined, bearer(a))).status, 204);
  assert.equal((await ping(url, a)).status, 401);
  assert.equal((await ping(url, b)).status, 204);
  assert.equal((await post(url, "/auth/logout", undefined, bearer("unbekannt"))).status, 204);
  assert.equal((await post(url, "/auth/logout")).status, 401);
  assert.equal((await fetch(`${url}/auth/logout`)).status, 405);
});

test("AC-7: Konto löschen entfernt alles, widerruft mit der Client-Kennung des Tokens, zweiter Aufruf 401", async (t) => {
  const apple = fakeApple();
  const { url, pool } = await dienst(t, apple);
  const token = ((await (await login(url)).json()) as { sessionToken: string }).sessionToken;
  const id = (await pool.query("SELECT id FROM accounts")).rows[0].id;
  assert.ok((await rowsFor(pool, id)) >= 3);

  assert.equal((await post(url, "/auth/delete", undefined, bearer(token))).status, 204);
  assert.equal(await rowsFor(pool, id), 0, "keine Zeile bleibt");
  const revokes = apple.calls.filter((call) => call.url.endsWith("/auth/revoke"));
  assert.equal(revokes.length, 1);
  assert.equal(revokes[0].form.get("client_id"), CLIENT);
  assert.equal(revokes[0].form.get("token"), REFRESH);
  assert.equal((await post(url, "/auth/delete", undefined, bearer(token))).status, 401);
  assert.equal(apple.calls.filter((call) => call.url.endsWith("/auth/revoke")).length, 1, "kein zweiter Widerruf");
});

test("AC-7: scheitert der Widerruf bei Apple, bleibt es bei 204 und das Konto ist gelöscht", async (t) => {
  const apple = fakeApple();
  const original = apple.fetch;
  apple.fetch = (async (url: string, init?: RequestInit) => (String(url).endsWith("/auth/revoke") ? new Response(null, { status: 500 }) : original(url, init))) as typeof fetch;
  const { url, pool } = await dienst(t, apple);
  const token = ((await (await login(url)).json()) as { sessionToken: string }).sessionToken;
  assert.equal((await post(url, "/auth/delete", undefined, bearer(token))).status, 204);
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM accounts")).rows[0].n, 0);
});

test("AC-4: eine Sitzung läuft 90 Tage gleitend", async (t) => {
  const { url, pool } = await dienst(t);
  const token = ((await (await login(url)).json()) as { sessionToken: string }).sessionToken;
  await pool.query("UPDATE sessions SET last_used_at = now() - interval '89 days'");
  assert.equal((await ping(url, token)).status, 204, "innerhalb der Frist, verlängert");
  assert.ok((await pool.query("SELECT last_used_at > now() - interval '1 day' AS fresh FROM sessions")).rows[0].fresh);
  await pool.query("UPDATE sessions SET last_used_at = now() - interval '91 days'");
  assert.equal((await ping(url, token)).status, 401, "abgelaufen");
  assert.equal((await ping(url, token)).status, 401, "nicht belebt");
});
