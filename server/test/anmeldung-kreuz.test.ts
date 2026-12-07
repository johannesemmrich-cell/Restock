// Übernommen aus dem Healthy-Habits-Dienst (server/test/anmeldung-kreuz.test.ts @ d3888a1); angepasst (#284, D4): Scope restock, Kennungen com.johannesemmrich.Restock*, App-Türen sind /app/ping, /auth/logout und /auth/delete; der Test „claude-token von A sieht und aendert nur A …“ folgt in D5 (#285).
// Festgeschrieben wird: App-Sitzung und Claude-Token sind nicht austauschbar.
// Aufbau wie anmeldung.test.ts (echter Prozess, Wegwerf-Postgres, Apple und claude.ai über eingereichtes fetch).
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash, generateKeyPairSync, randomBytes, randomUUID, sign } from "node:crypto";
import http from "node:http";
import { join } from "node:path";
import pg from "pg";
import { loadAppleConfig } from "../src/apple.ts";
import { start } from "../src/main.ts";
import { oauthKeysFromEnv } from "../src/oauth-provider.ts";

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
async function service(t: T, world: World, allowedSubs: ReadonlySet<string>) {
  const admin = new pg.Pool({ connectionString: databaseUrl });
  const schema = `t_${randomUUID().replaceAll("-", "")}`;
  await admin.query(`CREATE SCHEMA ${schema}`);
  const parsed = new URL(databaseUrl!);
  parsed.searchParams.set("options", `-c search_path=${schema}`);
  const running = await start({
    databaseUrl: parsed.toString(), port: 0, migrationsDir: migrations, applicationName: `restock-kreuz-${randomUUID().slice(0, 8)}`,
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

// Restock (D4): /mcp hat noch keine Werkzeuge; die Tür zeigt sich an initialize.
const mcpStatus = async (running: Running, accessToken: string) => (await raw(running.url, "/mcp", {
  method: "POST", body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize",
    params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "claude-ai", version: "1" } } }),
  headers: { "content-type": "application/json", accept: "application/json, text/event-stream", authorization: `Bearer ${accessToken}` },
}));

// Die App-Türen von D1/D2 mit einem beliebigen Bearer-Wert.
const appDoor = (running: Running, credential: string, method: string, path: string) =>
  raw(running.url, path, { method, headers: { authorization: `Bearer ${credential}` } });
const count = async (pool: pg.Pool, table: string) => Number((await pool.query(`SELECT count(*) FROM ${table}`)).rows[0].count);

type Person = { app: string; token: Doc; account: string };
// Zwei Konten, je mit App-Sitzung und Claude-Token.
async function twoAccounts(t: T) {
  const world = fakeWorld();
  const running = await service(t, world, new Set([HENNING, ANNA]));
  async function person(sub: string): Promise<Person> {
    const app = await appSignIn(running, world, sub);
    assert.equal(app.status, 200);
    const { token } = await claudeToken(running, world, sub);
    const account = (await running.pool.query("SELECT id FROM accounts WHERE apple_sub = $1", [sub])).rows[0].id as string;
    return { app: app.sessionToken!, token, account };
  }
  const a = await person(HENNING);
  const b = await person(ANNA);
  return { running, a, b };
}

// 1. Eine App-Sitzung ist kein Claude-Token.
test("kreuz: gueltige app-sitzung an /mcp -> 401 mit www-authenticate", async (t) => {
  const { running, a } = await twoAccounts(t);
  const answer = await mcpStatus(running, a.app);
  assert.equal(answer.status, 401);
  assert.match(String(answer.headers["www-authenticate"]), /^Bearer /);
  assert.match(String(answer.headers["www-authenticate"]), /resource_metadata="https:\/\/restock\.test\/\.well-known\/oauth-protected-resource\/mcp"/);
  assert.equal((await mcpStatus(running, a.token.access_token)).status, 200, "Gegenprobe: das echte Claude-Token wird angenommen");
});

// 2. Claude-Access- und Refresh-Token sind keine App-Sitzung. App-Türen in Restock: GET /app/ping, POST /app/transcript (D3), POST /app/device (D7), POST /auth/logout, POST /auth/delete.
// /auth/logout antwortet nach D2 auch auf ein unbekanntes Token mit 204 (die Antwort verrät nie, ob ein Token galt); hier zählt,
// dass es nichts beendet: weder die App-Sitzung noch das Claude-Token.
test("kreuz: claude-access- und refresh-token an den app-tueren -> 401", async (t) => {
  const { running, a } = await twoAccounts(t);
  const sessions = await count(running.pool, "sessions");
  for (const credential of [a.token.access_token, a.token.refresh_token] as string[]) {
    const name = credential.slice(0, 6);
    assert.equal((await appDoor(running, credential, "GET", "/app/ping")).status, 401, `/app/ping mit ${name}`);
    assert.equal((await appDoor(running, credential, "POST", "/app/transcript")).status, 401, `/app/transcript mit ${name} (D3, #283)`);
    assert.equal((await appDoor(running, credential, "POST", "/app/device")).status, 401, `/app/device mit ${name} (D7, #287)`);
    assert.equal((await appDoor(running, credential, "POST", "/app/orders/claim")).status, 401, `/app/orders/claim mit ${name} (D6, #286)`);
    assert.equal((await appDoor(running, credential, "POST", "/app/orders/result")).status, 401, `/app/orders/result mit ${name} (D6, #286)`);
    assert.equal((await appDoor(running, credential, "POST", "/auth/delete")).status, 401, `/auth/delete mit ${name}`);
    assert.equal((await appDoor(running, credential, "POST", "/auth/logout")).status, 204, `/auth/logout mit ${name}: D2 antwortet immer 204`);
  }
  assert.equal(await count(running.pool, "accounts"), 2, "kein Konto gelöscht");
  assert.equal(await count(running.pool, "transcripts"), 0, "ein Claude-Token hat eine Abschrift abgelegt");
  assert.equal(await count(running.pool, "device_tokens"), 0, "ein Claude-Token hat ein Gerät angemeldet");
  assert.equal(await count(running.pool, "orders"), 0, "ein Claude-Token hat an der App-Tür einen Auftrag berührt");
  assert.equal(await count(running.pool, "sessions"), sessions, "eine Sitzung beendet");
  assert.equal((await appDoor(running, a.app, "GET", "/app/ping")).status, 204, "Gegenprobe: die App-Sitzung wird angenommen");
  assert.equal((await mcpStatus(running, a.token.access_token)).status, 200, "das Claude-Token gilt nach dem Abmeldeversuch weiter");
});

// 3. „kreuz: claude-token von A sieht und aendert nur A, app-sitzung von A holt nichts von B“ folgt in D5 (#285): der Test braucht
// Werkzeuge und fachliche App-Wege, die es in D4 nicht gibt.
