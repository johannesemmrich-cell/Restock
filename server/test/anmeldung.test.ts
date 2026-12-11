// Übernommen aus dem Healthy-Habits-Dienst (server/test/anmeldung.test.ts @ d3888a1); angepasst (#284, D4): Scope restock, Kennungen com.johannesemmrich.Restock*, Tür Pflicht (kein Test „tuer ohne liste“, E6), „ende zu ende“ und „verbindung trennen“ enden mit initialize und GET /app/ping statt Liefern und Abholen.
// Der ganze Weg läuft durch den echten Dienst (start) gegen ein Wegwerf-Postgres; nur Apple und claude.ai sind durch ein
// eingereichtes fetch ersetzt (Muster: oauth-return.test.ts und main.test.ts aus Loose Ends).
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash, generateKeyPairSync, randomBytes, randomUUID, sign } from "node:crypto";
import http from "node:http";
import { join } from "node:path";
import pg from "pg";
import { Client, StreamableHTTPClientTransport } from "@modelcontextprotocol/client";
import type { Door } from "../src/accounts.ts";
import { loadAppleConfig } from "../src/apple.ts";
import { start } from "../src/main.ts";
import { oauthKeysFromEnv } from "../src/oauth-provider.ts";
import { fillAccount, noRows, ownRows } from "./fixtures.ts";

type Doc = Record<string, any>;
type T = { after: (fn: () => Promise<void>) => void };
type Raw = { status: number; headers: http.IncomingHttpHeaders; body: string };

const databaseUrl = process.env.DATABASE_URL;
if (!databaseUrl) throw new Error("DATABASE_URL fehlt: die Tests laufen nur gegen echtes Postgres");
const migrations = join(import.meta.dirname, "../migrations");
const ORIGIN = "https://restock.test";
const RESOURCE = `${ORIGIN}/mcp`;
const CID = "https://claude.ai/oauth/mcp-oauth-client-metadata";
const CB = "https://claude.ai/api/mcp/auth_callback";
const APP = "com.johannesemmrich.Restock";
const WEB = "com.johannesemmrich.Restock.web";
const KEYS_URL = "https://appleid.apple.com/auth/keys";
const TOKEN_URL = "https://appleid.apple.com/auth/token";
const REVOKE_URL = "https://appleid.apple.com/auth/revoke";
const PROXY = { host: "restock.test", "x-forwarded-proto": "https" };
const FORM = { "content-type": "application/x-www-form-urlencoded" };
const HENNING = "001234.henning.0815";
const ANNA = "001234.anna.0815";
const FREMD = "001234.fremd.0815";
const RAW_NONCE = "nonce-roh-0815";

const rsa = generateKeyPairSync("rsa", { modulusLength: 2048 });
const JWK = { ...rsa.publicKey.export({ format: "jwk" }), kid: "R1", alg: "RS256", use: "sig" };
const ES256 = generateKeyPairSync("ec", { namedCurve: "P-256" });
const keys = oauthKeysFromEnv({
  OAUTH_COOKIE_KEYS: `cookie-schluessel-${randomBytes(16).toString("hex")}`,
  OAUTH_SIGNING_JWK: JSON.stringify(ES256.privateKey.export({ format: "jwk" })),
})!;
const config = loadAppleConfig({
  APPLE_TEAM_ID: "TEAMANM001", APPLE_KEY_ID: "KEYANM0001", APPLE_CLIENT_IDS: APP, APPLE_WEB_CLIENT_ID: WEB,
  APPLE_PRIVATE_KEY: (generateKeyPairSync("ec", { namedCurve: "P-256" }).privateKey.export({ type: "pkcs8", format: "pem" }) as string).replace(/\n/g, "\\n"),
  APPLE_TOKEN_KEY: randomBytes(32).toString("base64"),
});

const seg = (x: unknown) => Buffer.from(JSON.stringify(x)).toString("base64url");
const shaHex = (value: string) => createHash("sha256").update(value).digest("hex");

// Apple und claude.ai in einem eingereichten fetch: Schlüssel, Token-Endpunkt, Widerruf und Claudes Client-Dokument.
function fakeWorld() {
  const w = {
    sub: HENNING, nonce: "", revokes: [] as string[],
    id(aud: string, nonce: string): string {
      const now = Math.floor(Date.now() / 1000);
      const data = `${seg({ alg: "RS256", kid: "R1" })}.${seg({ iss: "https://appleid.apple.com", aud, sub: w.sub, iat: now, exp: now + 600, nonce })}`;
      return `${data}.${sign("sha256", Buffer.from(data), rsa.privateKey).toString("base64url")}`;
    },
    fetch: (async (input: string | URL | Request, init?: RequestInit) => {
      const url = String(input instanceof Request ? input.url : input);
      if (url === KEYS_URL) return Response.json({ keys: [JWK] });
      if (url === REVOKE_URL) { w.revokes.push(new URLSearchParams(String(init?.body)).get("client_id")!); return new Response("", { status: 200 }); }
      if (url === TOKEN_URL) {
        const aud = new URLSearchParams(String(init?.body)).get("client_id")!;
        return Response.json({ refresh_token: `REFRESH-${randomUUID()}`, id_token: w.id(aud, shaHex(w.nonce)) });
      }
      if (url === CID) {
        return Response.json({ client_id: CID, client_name: "Claude", redirect_uris: [CB], token_endpoint_auth_method: "none",
          grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] });
      }
      return new Response("not found", { status: 404 });
    }) as typeof fetch,
  };
  return w;
}
type World = ReturnType<typeof fakeWorld>;

// Restock: die Tür ist Pflicht (D2), jeder Dienst bekommt seine Liste.
async function service(t: T, world: World, allowedSubs: Door) {
  const admin = new pg.Pool({ connectionString: databaseUrl });
  const schema = `t_${randomUUID().replaceAll("-", "")}`;
  await admin.query(`CREATE SCHEMA ${schema}`);
  const parsed = new URL(databaseUrl!);
  parsed.searchParams.set("options", `-c search_path=${schema}`);
  const running = await start({
    databaseUrl: parsed.toString(), port: 0, migrationsDir: migrations, applicationName: `restock-anm-${randomUUID().slice(0, 8)}`,
    auth: { config, fetch: world.fetch, allowedSubs }, oauth: { publicUrl: ORIGIN, keys, fetch: world.fetch },
  } as never);
  const pool = new pg.Pool({ connectionString: parsed.toString() });
  t.after(async () => { await running.close(); await pool.end(); await admin.query(`DROP SCHEMA ${schema} CASCADE`); await admin.end(); });
  await running.ready;
  return { ...running, pool };
}
type Running = Awaited<ReturnType<typeof service>>;

function raw(url: string, path: string, options: { method?: string; headers?: Record<string, string>; body?: string } = {}): Promise<Raw> {
  return new Promise((done, fail) => {
    const request = http.request(`${url}${path}`, { method: options.method ?? "GET", headers: { ...PROXY, ...options.headers } }, (answer) => {
      let body = "";
      answer.setEncoding("utf8");
      answer.on("data", (chunk) => { body += chunk; });
      answer.on("end", () => done({ status: answer.statusCode!, headers: answer.headers, body }));
    });
    request.on("error", fail);
    request.end(options.body);
  });
}

// Weg 1: Anmeldung in der App; liefert den Sitzungs-Token oder den Status der Ablehnung.
async function appSignIn(running: Running, world: World, sub: string): Promise<{ status: number; sessionToken?: string }> {
  world.sub = sub;
  const identityToken = world.id(APP, shaHex(RAW_NONCE));
  const answer = await raw(running.url, "/auth/apple", {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ identityToken, nonce: RAW_NONCE, code: "CODE-APP" }),
  });
  return { status: answer.status, sessionToken: answer.status === 200 ? JSON.parse(answer.body).sessionToken : undefined };
}

type Jar = Map<string, string>;
async function step(running: Running, jar: Jar, path: string, options: { method?: string; headers?: Record<string, string>; body?: string } = {}): Promise<Raw> {
  const cookie = [...jar].map(([k, v]) => `${k}=${v}`).join("; ");
  const answer = await raw(running.url, path, { ...options, headers: { ...(cookie ? { cookie } : {}), ...options.headers } });
  for (const line of [answer.headers["set-cookie"] ?? []].flat()) {
    const [pair] = line.split(";");
    const at = pair.indexOf("=");
    jar.set(pair.slice(0, at), pair.slice(at + 1));
  }
  return answer;
}
// Folgt Weiterleitungen innerhalb des Dienstes bis zu einer Seite oder bis Claudes Rücksprung.
async function follow(running: Running, jar: Jar, first: Raw): Promise<{ page?: Raw; callback?: URL }> {
  let answer = first;
  for (let i = 0; i < 10; i++) {
    const location = answer.headers.location;
    if (location === undefined) return { page: answer };
    const next = new URL(location, ORIGIN);
    if (next.origin !== ORIGIN) return { callback: next };
    answer = await step(running, jar, `${next.pathname}${next.search}`);
  }
  throw new Error("zu viele Weiterleitungen");
}

// Weg 2: Web-Anmeldung für Claude. Ergebnis ist Claudes Rücksprung (code oder error) und die Zustimmungsseite, falls sie kam.
async function webSignIn(running: Running, world: World, sub: string): Promise<{ callback: URL; verifier: string; consent?: Raw }> {
  world.sub = sub;
  const verifier = randomBytes(32).toString("base64url");
  const query = new URLSearchParams({ client_id: CID, redirect_uri: CB, response_type: "code", scope: "restock offline_access", state: "s1",
    resource: RESOURCE, code_challenge: createHash("sha256").update(verifier).digest("base64url"), code_challenge_method: "S256" });
  const jar: Jar = new Map();
  const auth = await step(running, jar, `/oauth/auth?${query}`);
  const interaction = new URL(String(auth.headers.location), ORIGIN).pathname;
  const toApple = await step(running, jar, interaction);
  assert.equal(toApple.status, 303, `Hinweg: ${toApple.status} ${toApple.body.slice(0, 120)}`);
  const state = new URL(String(toApple.headers.location)).searchParams.get("state")!;
  const uid = interaction.split("/").at(-1)!;
  world.nonce = (await running.pool.query("SELECT payload FROM oauth_records WHERE model = 'AppleLogin' AND uid = $1", [uid])).rows[0].payload.nonce;
  const back = await raw(running.url, "/oauth/apple/return", { method: "POST", headers: FORM, body: new URLSearchParams({ state, code: "CODE-WEB" }).toString() });
  assert.equal(back.status, 303, `Rückweg: ${back.status}`);
  const finish = new URL(String(back.headers.location));
  const done = await follow(running, jar, await step(running, jar, `${finish.pathname}${finish.search}`));
  if (done.callback) return { callback: done.callback, verifier };
  const consent = done.page!;
  assert.equal(consent.status, 200, `Zustimmungsseite: ${consent.status}`);
  return { consent, verifier, ...(await confirm(running, jar, consent)) };
}
// "Zulassen" auf der Seite: das Formular der Seite wird gesendet, mit Origin des Dienstes.
async function confirm(running: Running, jar: Jar, consent: Raw): Promise<{ callback: URL }> {
  const action = /action="([^"]+\/confirm)"/.exec(consent.body)![1];
  const answer = await step(running, jar, action, { method: "POST", headers: { origin: ORIGIN } });
  const done = await follow(running, jar, answer);
  assert.ok(done.callback, "kein Rücksprung zu Claude");
  return { callback: done.callback };
}
async function tokenFor(running: Running, callback: URL, verifier: string): Promise<Doc> {
  const code = callback.searchParams.get("code");
  assert.ok(code, `kein Code: ${callback.href}`);
  const answer = await raw(running.url, "/oauth/token", { method: "POST", headers: FORM, body: new URLSearchParams({
    grant_type: "authorization_code", code, redirect_uri: CB, client_id: CID, code_verifier: verifier, resource: RESOURCE }).toString() });
  assert.equal(answer.status, 200, answer.body);
  return JSON.parse(answer.body);
}
async function claudeToken(running: Running, world: World, sub: string): Promise<{ token: Doc; consent: Raw }> {
  const result = await webSignIn(running, world, sub);
  assert.ok(result.consent, `keine Zustimmungsseite: ${result.callback}`);
  return { token: await tokenFor(running, result.callback, result.verifier), consent: result.consent };
}

// Restock (D4): /mcp hat noch keine Werkzeuge. Der echte MCP-Client verbindet sich (connect schickt initialize) ...
async function mcp(t: T, running: Running, accessToken: string): Promise<Client> {
  const client = new Client({ name: "test", version: "1" });
  await client.connect(new StreamableHTTPClientTransport(new URL(`${running.url}/mcp`), { requestInit: { headers: { Authorization: `Bearer ${accessToken}` } } }));
  t.after(async () => { await client.close(); });
  return client;
}
// ... und die rohe initialize-Antwort zeigt Status, Kopfzeilen und den Servernamen.
const mcpStatus = async (running: Running, accessToken: string) => (await raw(running.url, "/mcp", {
  method: "POST", body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize",
    params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "claude-ai", version: "1" } } }),
  headers: { "content-type": "application/json", accept: "application/json, text/event-stream", authorization: `Bearer ${accessToken}` },
}));
const initResult = (answer: Raw): Doc => JSON.parse(/^data: (.*)$/m.exec(answer.body)?.[1] ?? answer.body).result;

// Die App-Tür von D1: GET /app/ping, 204 mit gültiger App-Sitzung, sonst 401.
const ping = (running: Running, session: string) => raw(running.url, "/app/ping", { headers: { authorization: `Bearer ${session}` } });
const oauthRows = async (pool: pg.Pool, models: string[]) =>
  Number((await pool.query("SELECT count(*) FROM oauth_records WHERE model = ANY($1)", [models])).rows[0].count);
const GRANTS = ["Grant", "AccessToken", "RefreshToken", "AuthorizationCode", "Session"];
const count = async (pool: pg.Pool, table: string) => Number((await pool.query(`SELECT count(*) FROM ${table}`)).rows[0].count);

// Spec 2: fremdes Konto, App-Weg. Nichts wird gespeichert.
test("tuer app: fremdes konto wird abgewiesen, nichts gespeichert", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world, new Set([HENNING]));
  const refused = await appSignIn(running, world, FREMD);
  assert.deepEqual(refused, { status: 401, sessionToken: undefined });
  for (const table of ["accounts", "sessions", "apple_tokens", "oauth_records"]) assert.equal(await count(running.pool, table), 0, table);
  const welcome = await appSignIn(running, world, HENNING);
  assert.equal(welcome.status, 200, "das erlaubte Konto kommt hinein");
  assert.equal(await count(running.pool, "accounts"), 1);
});

// Spec 2: fremdes Konto, Web-Weg für Claude: access_denied, kein Konto, keine Sitzung, kein Apple-Token, kein OAuth-Grant.
test("tuer web: fremdes konto wird abgewiesen, nichts gespeichert", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world, new Set([HENNING]));
  const refused = await webSignIn(running, world, FREMD);
  assert.equal(refused.callback.searchParams.get("error"), "access_denied");
  assert.equal(refused.callback.searchParams.get("code"), null);
  for (const table of ["accounts", "sessions", "apple_tokens"]) assert.equal(await count(running.pool, table), 0, table);
  assert.equal(await oauthRows(running.pool, GRANTS), 0, "OAuth-Grant, Code, Token oder Sitzung gespeichert");
  const { token } = await claudeToken(running, world, HENNING);
  assert.ok(token.access_token, "das erlaubte Konto kommt hinein");
  assert.equal(await count(running.pool, "accounts"), 1);
});

// Issue #310 (AC-3): gesperrtes Bestandskonto bei offener Tür. Vorher gelingen beide Wege (Gegenprobe), danach keiner, und nichts kommt dazu.
test("#310-T4b: gesperrtes konto meldet sich ueber claude und app neu an: access_denied bzw. 401, nichts kommt dazu", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world, { open: true, perDay: 5 });
  assert.equal((await appSignIn(running, world, HENNING)).status, 200, "App-Anmeldung vor der Sperre");
  await claudeToken(running, world, HENNING);
  await running.pool.query("UPDATE accounts SET blocked_at = now() WHERE apple_sub = $1", [HENNING]);
  const state = async () => ({
    accounts: (await running.pool.query("SELECT id, apple_sub, blocked_at FROM accounts")).rows,
    sessions: (await running.pool.query("SELECT token_hash FROM sessions ORDER BY token_hash")).rows,
    appleTokens: (await running.pool.query("SELECT client_id, refresh_token_enc FROM apple_tokens ORDER BY client_id")).rows,
    grants: (await running.pool.query("SELECT model, id_hash FROM oauth_records WHERE model = ANY($1) ORDER BY model, id_hash", [GRANTS])).rows,
  });
  const before = await state();
  assert.deepEqual([before.accounts.length, before.sessions.length, before.appleTokens.length], [1, 1, 2]);
  assert.notEqual(before.accounts[0].blocked_at, null);
  assert.ok(before.grants.some((row) => row.model === "Grant"), "kein Grant vor der Sperre");
  const web = await webSignIn(running, world, HENNING);
  assert.equal(web.callback.searchParams.get("error"), "access_denied");
  assert.equal(web.callback.searchParams.get("code"), null);
  assert.equal(web.consent, undefined, "Zustimmungsseite trotz Sperre");
  assert.deepEqual(await state(), before, "Claude-Weg");
  assert.deepEqual(await appSignIn(running, world, HENNING), { status: 401, sessionToken: undefined });
  assert.deepEqual(await state(), before, "App-Weg");
});

// Entfallen (E6): „tuer ohne liste: erstes konto, danach nur noch dieses, ueber beide wege“. Die Tür ist in Restock Pflicht; ohne
// ALLOWED_APPLE_SUBS startet der Dienst nicht (config.test.ts, konto.test.ts „AC-5: start() ohne Tür wirft …“).

// AC-12: ein Konto, zwei Wege. Die App-Sitzung öffnet GET /app/ping, das Claude-Token öffnet POST /mcp (initialize); jedes ist am Weg
// des anderen ungültig. Der Name stammt aus der Vorlage; Liefern und Abholen folgen mit den Werkzeugen (D5 #285, D6).
test("ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world, new Set([HENNING]));
  const app = await appSignIn(running, world, HENNING);
  assert.equal(app.status, 200);
  const { token, consent } = await claudeToken(running, world, HENNING);
  assert.ok(token.refresh_token, "offline_access: Claude bekommt ein Refresh-Token");
  assert.match(consent.body, /<h1>claude\.ai möchte auf Restock zugreifen<\/h1>/, "Zustimmungsseite nennt den Host der client_id");
  assert.equal(token.scope, "restock");
  const accounts = (await running.pool.query("SELECT id, apple_sub FROM accounts")).rows;
  assert.equal(accounts.length, 1, "genau ein Konto für beide Wege");
  assert.equal(accounts[0].apple_sub, HENNING);
  const owners = (await running.pool.query("SELECT DISTINCT account_id FROM oauth_records WHERE model IN ('Grant', 'AccessToken')")).rows;
  assert.deepEqual(owners, [{ account_id: accounts[0].id }], "Claudes Token gehört zum selben Konto");

  // App-Sitzung an der App-Tür, Claude-Token an /mcp.
  assert.equal((await ping(running, app.sessionToken!)).status, 204, "App-Sitzung öffnet /app/ping");
  await mcp(t, running, token.access_token);
  const opened = await mcpStatus(running, token.access_token);
  assert.equal(opened.status, 200, `initialize mit Claude-Token: ${opened.status} ${opened.body.slice(0, 200)}`);
  assert.equal(initResult(opened).serverInfo.name, "restock");
  assert.equal(initResult(opened).protocolVersion, "2025-11-25");

  // Über Kreuz ist jedes ungültig.
  assert.equal((await ping(running, token.access_token)).status, 401, "Claude-Token an /app/ping");
  const crossed = await mcpStatus(running, app.sessionToken!);
  assert.equal(crossed.status, 401, "App-Sitzung an /mcp");
  assert.match(String(crossed.headers["www-authenticate"]), /^Bearer .*resource_metadata="/);
  assert.equal(await count(running.pool, "accounts"), 1, "kein weiteres Konto");
});

// AC-16: Verbindung trennen löscht alles des Kontos; danach 401 an /app/ping und /mcp; ein anderes Konto bleibt unberührt.
test("verbindung trennen: alles des kontos weg, 401 fuer sitzung und claude-token, anderes konto unberuehrt", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world, new Set([HENNING, ANNA]));
  const henning = { app: await appSignIn(running, world, HENNING), claude: (await claudeToken(running, world, HENNING)).token };
  const anna = { app: await appSignIn(running, world, ANNA), claude: (await claudeToken(running, world, ANNA)).token };
  assert.equal(henning.app.status, 200);
  assert.equal(anna.app.status, 200);
  const ids = Object.fromEntries((await running.pool.query("SELECT id, apple_sub FROM accounts")).rows.map((row) => [row.apple_sub, row.id]));
  await fillAccount(running.pool, ids[HENNING]);
  await fillAccount(running.pool, ids[ANNA]);
  const annaBefore = await ownRows(running.pool, ids[ANNA]);
  const oauthOf = async (account: string) => Number((await running.pool.query(
    "SELECT count(*) FROM oauth_records WHERE account_id = $1 OR grant_id IN (SELECT grant_id FROM oauth_records WHERE account_id = $1)", [account])).rows[0].count);
  const annaOauth = await oauthOf(ids[ANNA]);
  for (const [name, rows] of [["Henning", await ownRows(running.pool, ids[HENNING])], ["Anna", annaBefore]] as const) {
    assert.ok(Object.values(rows).every((n) => n >= 1), `${name}: Füllung deckt nicht jede Tabelle ab: ${JSON.stringify(rows)}`);
  }

  const gone = await raw(running.url, "/auth/delete", { method: "POST", headers: { authorization: `Bearer ${henning.app.sessionToken}` } });
  assert.equal(gone.status, 204);
  assert.deepEqual(await ownRows(running.pool, ids[HENNING]), noRows, "Zeilen des Kontos übrig");
  const left = (await running.pool.query("SELECT count(*) FROM oauth_records WHERE account_id = $1 OR payload::text LIKE '%' || $1 || '%'", [ids[HENNING]])).rows[0].count;
  assert.equal(Number(left), 0, "OAuth-Datensätze des Kontos übrig");
  assert.deepEqual(world.revokes.sort(), [APP, WEB].sort(), "Apple-Tokens beider Wege widerrufen");

  assert.equal((await ping(running, henning.app.sessionToken!)).status, 401, "App-Sitzung nach dem Trennen");
  const closed = await mcpStatus(running, henning.claude.access_token);
  assert.equal(closed.status, 401, "Claude-Token nach dem Trennen");
  assert.match(String(closed.headers["www-authenticate"]), /^Bearer /);
  const refresh = await raw(running.url, "/oauth/token", { method: "POST", headers: FORM,
    body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: henning.claude.refresh_token, client_id: CID }).toString() });
  assert.equal(refresh.status, 400, "Refresh-Token nach dem Trennen");

  assert.deepEqual(await ownRows(running.pool, ids[ANNA]), annaBefore, "anderes Konto verändert");
  assert.equal(await oauthOf(ids[ANNA]), annaOauth, "OAuth-Zeilen des anderen Kontos verändert");
  assert.equal((await ping(running, anna.app.sessionToken!)).status, 204, "Sitzung des anderen Kontos gilt");
  assert.equal((await mcpStatus(running, anna.claude.access_token)).status, 200, "Claude-Token des anderen Kontos gilt");
});

// Gegenprüfung Runde 1 (F004, AC-16): die Web-Anmeldung bis zur offenen Zustimmungsseite, ohne „Zulassen“. Die Interaktion trägt dann
// weder account_id noch grant_id; die Konto-Kennung steht nur in ihrem Payload.
async function openConsent(running: Running, world: World, sub: string): Promise<Raw> {
  world.sub = sub;
  const query = new URLSearchParams({ client_id: CID, redirect_uri: CB, response_type: "code", scope: "restock offline_access", state: "s1",
    resource: RESOURCE, code_challenge: createHash("sha256").update(randomBytes(32)).digest("base64url"), code_challenge_method: "S256" });
  const jar: Jar = new Map();
  const interaction = new URL(String((await step(running, jar, `/oauth/auth?${query}`)).headers.location), ORIGIN).pathname;
  const toApple = await step(running, jar, interaction);
  assert.equal(toApple.status, 303, `Hinweg: ${toApple.status}`);
  const state = new URL(String(toApple.headers.location)).searchParams.get("state")!;
  world.nonce = (await running.pool.query("SELECT payload FROM oauth_records WHERE model = 'AppleLogin' AND uid = $1", [interaction.split("/").at(-1)])).rows[0].payload.nonce;
  const back = await raw(running.url, "/oauth/apple/return", { method: "POST", headers: FORM, body: new URLSearchParams({ state, code: "CODE-WEB" }).toString() });
  assert.equal(back.status, 303, `Rückweg: ${back.status}`);
  const finish = new URL(String(back.headers.location));
  const done = await follow(running, jar, await step(running, jar, `${finish.pathname}${finish.search}`));
  assert.equal(done.page?.status, 200, "keine Zustimmungsseite");
  return done.page!;
}
// Jede Zeile des Ausstellers, die das Konto nennt: in der Spalte oder irgendwo im Payload.
const naming = async (pool: pg.Pool, account: string) => Number((await pool.query(
  "SELECT count(*) FROM oauth_records WHERE account_id = $1 OR payload::text LIKE '%' || $1 || '%'", [account])).rows[0].count);

test("verbindung trennen: eine offene zustimmung des kontos wird mit geraeumt, anderes konto unberuehrt", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world, new Set([HENNING, ANNA]));
  const app = await appSignIn(running, world, HENNING);
  const anna = (await claudeToken(running, world, ANNA)).token;
  await openConsent(running, world, ANNA);
  await openConsent(running, world, HENNING);
  const ids = Object.fromEntries((await running.pool.query("SELECT id, apple_sub FROM accounts")).rows.map((row) => [row.apple_sub, row.id]));
  const open = async (account: string) => Number((await running.pool.query(
    "SELECT count(*) FROM oauth_records WHERE model = 'Interaction' AND account_id IS NULL AND grant_id IS NULL AND payload #>> '{session,accountId}' = $1",
    [account])).rows[0].count);
  assert.equal(await open(ids[HENNING]), 1, "Ausgangslage: eine Interaktion, die das Konto nur im Payload nennt");
  assert.equal(await open(ids[ANNA]), 1, "Ausgangslage des anderen Kontos");
  const annaBefore = await naming(running.pool, ids[ANNA]);

  const gone = await raw(running.url, "/auth/delete", { method: "POST", headers: { authorization: `Bearer ${app.sessionToken}` } });
  assert.equal(gone.status, 204);
  assert.equal(await naming(running.pool, ids[HENNING]), 0, "eine Zeile des Ausstellers nennt das gelöschte Konto noch");
  assert.equal(await naming(running.pool, ids[ANNA]), annaBefore, "Zeilen des anderen Kontos verändert");
  assert.equal(await open(ids[ANNA]), 1, "offene Zustimmung des anderen Kontos gelöscht");
  assert.equal((await mcpStatus(running, anna.access_token)).status, 200, "Claude-Token des anderen Kontos gilt");
});

// Gegenprüfung Runde 1 (F003): der Widerruf ist an (Spec-Tabelle „bleibt an“; die Zustimmungsseite verspricht „jederzeit beenden“).
const revoke = (running: Running, token: string, hint?: string) => raw(running.url, "/oauth/token/revocation", { method: "POST", headers: FORM,
  body: new URLSearchParams({ token, client_id: CID, ...(hint ? { token_type_hint: hint } : {}) }).toString() });
const refreshWith = (running: Running, refreshToken: string) => raw(running.url, "/oauth/token", { method: "POST", headers: FORM,
  body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: refreshToken, client_id: CID }).toString() });

// Gegenprüfung Runde 2 (F008): allowedPolicy ist ausdrücklich gesetzt. Dieser Test steht bewusst vor dem nächsten: er löst den ersten
// Widerruf des Testprozesses aus, und nur beim ersten Aufruf würde die Vorgabe der Bibliothek ihren Hinweis schreiben.
test("widerruf: ein fremder client widerruft nichts, und die bibliothek schreibt keinen hinweis", async (t) => {
  const OTHER = "https://claude.ai/oauth/zweiter-client-metadata";
  const world = fakeWorld();
  const inner = world.fetch;
  world.fetch = (async (input: string | URL | Request, init?: RequestInit) => String(input instanceof Request ? input.url : input) === OTHER
    ? Response.json({ client_id: OTHER, client_name: "Zweiter", redirect_uris: [CB], token_endpoint_auth_method: "none",
      grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] })
    : inner(input, init)) as typeof fetch;
  const running = await service(t, world, new Set([HENNING]));
  const henning = (await claudeToken(running, world, HENNING)).token;
  const lines: string[] = [];
  for (const name of ["info", "warn", "log", "error", "debug"] as const) {
    (t as unknown as { mock: { method: (o: object, n: string, f: (...args: unknown[]) => void) => void } }).mock
      .method(console, name, (...args: unknown[]) => { lines.push(args.map(String).join(" ")); });
  }
  const asOther = (token: string) => raw(running.url, "/oauth/token/revocation", { method: "POST", headers: FORM,
    body: new URLSearchParams({ token, client_id: OTHER }).toString() });

  for (const token of [henning.access_token, henning.refresh_token]) {
    const foreign = await asOther(token);
    assert.equal(foreign.status, 200, `fremder Client: ${foreign.status} ${foreign.body}`);
    assert.equal(foreign.body, "");
  }
  assert.equal((await mcpStatus(running, henning.access_token)).status, 200, "Access-Token nach fremdem Widerruf ungültig");
  const fresh = await refreshWith(running, henning.refresh_token);
  assert.equal(fresh.status, 200, `Refresh-Token nach fremdem Widerruf ungültig: ${fresh.body}`);
  // Gegenprobe: der eigene Client widerruft wirksam.
  const own = JSON.parse(fresh.body).access_token;
  assert.equal((await revoke(running, own)).status, 200);
  assert.equal((await mcpStatus(running, own)).status, 401, "eigener Widerruf ohne Wirkung");
  assert.deepEqual(lines.filter((line) => /oidc-provider|NOTICE|WARNING|allowedPolicy/i.test(line)), [], "Hinweis der Bibliothek auf der Konsole");
});

test("widerruf: access-token danach 401 an /mcp, refresh-token danach invalid_grant, unbekanntes token aendert nichts", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world, new Set([HENNING, ANNA]));
  const henning = (await claudeToken(running, world, HENNING)).token;
  const anna = (await claudeToken(running, world, ANNA)).token;
  const meta = JSON.parse((await raw(running.url, "/.well-known/oauth-authorization-server")).body);
  assert.equal(meta.revocation_endpoint, `${ORIGIN}/oauth/token/revocation`, "Discovery nennt den Widerruf unter dem konfigurierten Ursprung");
  const rowsBefore = await count(running.pool, "oauth_records");

  // Unbekanntes Token: Antwort wie die Bibliothek (RFC 7009: 200 ohne Auskunft), nichts ändert sich.
  const unknown = await revoke(running, "unbekanntes-token-4711");
  assert.equal(unknown.status, 200, `unbekanntes Token: ${unknown.status} ${unknown.body}`);
  assert.equal(unknown.body, "");
  assert.equal(await count(running.pool, "oauth_records"), rowsBefore, "ein unbekanntes Token hat Zeilen verändert");
  assert.equal((await mcpStatus(running, henning.access_token)).status, 200);

  // Access-Token: danach ist /mcp zu, das andere Konto bleibt offen.
  assert.equal((await revoke(running, henning.access_token, "access_token")).status, 200);
  const closed = await mcpStatus(running, henning.access_token);
  assert.equal(closed.status, 401, "widerrufenes Access-Token an /mcp");
  assert.match(String(closed.headers["www-authenticate"]), /^Bearer .*resource_metadata="/);
  assert.equal((await mcpStatus(running, anna.access_token)).status, 200, "Token des anderen Kontos gilt weiter");

  // Refresh-Token: danach gibt es kein neues Token mehr.
  assert.equal((await revoke(running, henning.refresh_token, "refresh_token")).status, 200);
  const refused = await refreshWith(running, henning.refresh_token);
  assert.equal(refused.status, 400, refused.body);
  assert.equal(JSON.parse(refused.body).error, "invalid_grant");
  const fresh = await refreshWith(running, anna.refresh_token);
  assert.equal(fresh.status, 200, `Refresh des anderen Kontos: ${fresh.body}`);
  assert.equal((await mcpStatus(running, JSON.parse(fresh.body).access_token)).status, 200);
});
