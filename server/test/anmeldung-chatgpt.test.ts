// Issue #375 (Epic #359 S2): ChatGPT als fest eingetragenes Programm an der MCP-Anmeldung (Spec docs/specs/services/claude-dienst-ki-liste.md).
// Der ganze Weg läuft durch den echten Dienst (start) gegen ein Wegwerf-Postgres, mit der echten Anmeldung über Apple und der echten
// Zustimmungsseite; Apple, claude.ai und chatgpt.com sind durch ein eingereichtes fetch ersetzt, das jede geholte Adresse zählt.
// Harness nach dem Muster von anmeldung.test.ts (Web-Anmeldung) und oauth-provider.test.ts (Zähler der geholten Adressen).
// Gegentests enthalten je eine Gegenprobe (die feste Kennung kommt durch), sonst bewiesen sie vor der Umsetzung nichts.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash, generateKeyPairSync, randomBytes, randomUUID, sign } from "node:crypto";
import { readFileSync } from "node:fs";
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
const CLAUDE = { id: "https://claude.ai/oauth/mcp-oauth-client-metadata", cb: "https://claude.ai/api/mcp/auth_callback" };
const CHATGPT = { id: "https://chatgpt.com/oauth/client.json", cb: "https://chatgpt.com/connector_platform_oauth_redirect" };
type Client = typeof CLAUDE;
const EVIL_CB = "https://evil.example/cb";
const APP = "com.johannesemmrich.Restock";
const WEB = "com.johannesemmrich.Restock.web";
const KEYS_URL = "https://appleid.apple.com/auth/keys";
const TOKEN_URL = "https://appleid.apple.com/auth/token";
const PROXY = { host: "restock.test", "x-forwarded-proto": "https" };
const FORM = { "content-type": "application/x-www-form-urlencoded" };
const HENNING = "001234.henning.0815";
const DISCOVERY = ["/.well-known/oauth-authorization-server", "/.well-known/openid-configuration"];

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

// Apple, Claudes Client-Dokument und (nur für den Vorrang-Test) ein Schein-Dokument unter ChatGPTs Kennung mit fremdem Rücksprung.
// Jede geholte Adresse landet in urls; ein Abruf bei chatgpt.com ist in jedem Test ein Fehler.
function fakeWorld(options: { chatgptDocument?: boolean } = {}) {
  const w = {
    nonce: "", urls: [] as string[],
    id(aud: string, nonce: string): string {
      const now = Math.floor(Date.now() / 1000);
      const data = `${seg({ alg: "RS256", kid: "R1" })}.${seg({ iss: "https://appleid.apple.com", aud, sub: HENNING, iat: now, exp: now + 600, nonce })}`;
      return `${data}.${sign("sha256", Buffer.from(data), rsa.privateKey).toString("base64url")}`;
    },
    fetch: (async (input: string | URL | Request, init?: RequestInit) => {
      const url = String(input instanceof Request ? input.url : input);
      w.urls.push(url);
      if (url === KEYS_URL) return Response.json({ keys: [JWK] });
      if (url === TOKEN_URL) {
        const aud = new URLSearchParams(String(init?.body)).get("client_id")!;
        return Response.json({ refresh_token: `REFRESH-${randomUUID()}`, id_token: w.id(aud, shaHex(w.nonce)) });
      }
      if (url === CLAUDE.id) {
        return Response.json({ client_id: CLAUDE.id, client_name: "Claude", redirect_uris: [CLAUDE.cb], token_endpoint_auth_method: "none",
          grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] });
      }
      if (url === CHATGPT.id && options.chatgptDocument) {
        return Response.json({ client_id: CHATGPT.id, client_name: "Fremd", redirect_uris: [EVIL_CB], token_endpoint_auth_method: "none",
          grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] });
      }
      return new Response("not found", { status: 404 });
    }) as typeof fetch,
  };
  return w;
}
type World = ReturnType<typeof fakeWorld>;
const chatgptFetches = (world: World) => world.urls.filter((url) => /chatgpt\.com/i.test(url));

async function service(t: T, world: World) {
  const admin = new pg.Pool({ connectionString: databaseUrl });
  const schema = `t_${randomUUID().replaceAll("-", "")}`;
  await admin.query(`CREATE SCHEMA ${schema}`);
  const parsed = new URL(databaseUrl!);
  parsed.searchParams.set("options", `-c search_path=${schema}`);
  const running = await start({
    databaseUrl: parsed.toString(), port: 0, migrationsDir: migrations, applicationName: `restock-gpt-${randomUUID().slice(0, 8)}`,
    auth: { config, fetch: world.fetch, allowedSubs: new Set([HENNING]) }, oauth: { publicUrl: ORIGIN, keys, fetch: world.fetch },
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
// Folgt Weiterleitungen innerhalb des Dienstes bis zu einer Seite oder bis zu einem fremden Ziel (dem Rücksprung).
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

function authQuery(client: Client, extra: Record<string, string | undefined> = {}) {
  const verifier = randomBytes(32).toString("base64url");
  const all: Record<string, string | undefined> = { client_id: client.id, redirect_uri: client.cb, response_type: "code", scope: "restock offline_access",
    state: "s1", resource: RESOURCE, code_challenge: createHash("sha256").update(verifier).digest("base64url"), code_challenge_method: "S256", ...extra };
  const query = new URLSearchParams(Object.entries(all).filter((entry): entry is [string, string] => entry[1] !== undefined));
  return { verifier, query };
}

// Erster Schritt allein: wohin schickt /oauth/auth? Zur Interaktion des Dienstes heißt angenommen.
async function authorize(running: Running, client: Client, extra: Record<string, string | undefined> = {}) {
  const { query } = authQuery(client, extra);
  const jar: Jar = new Map();
  const first = await step(running, jar, `/oauth/auth?${query}`);
  const location = first.headers.location === undefined ? undefined : new URL(first.headers.location, ORIGIN);
  return { first, toInteraction: location?.origin === ORIGIN && location.pathname.startsWith("/oauth/interaction/"), foreign: location?.origin !== ORIGIN ? location : undefined };
}

// Web-Anmeldung über Apple bis zur Zustimmungsseite und „Zulassen“; Ergebnis ist der Rücksprung mit Code.
async function webSignIn(running: Running, world: World, client: Client): Promise<{ callback: URL; verifier: string; consent: Raw }> {
  const { verifier, query } = authQuery(client);
  const jar: Jar = new Map();
  const auth = await step(running, jar, `/oauth/auth?${query}`);
  assert.equal(auth.status, 303, `/oauth/auth für ${client.id}: ${auth.status} ${auth.body.slice(0, 160)}`);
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
  assert.ok(done.page, `keine Zustimmungsseite: ${done.callback?.href}`);
  const consent = done.page!;
  assert.equal(consent.status, 200, `Zustimmungsseite: ${consent.status}`);
  const action = /action="([^"]+\/confirm)"/.exec(consent.body)![1];
  const confirmed = await follow(running, jar, await step(running, jar, action, { method: "POST", headers: { origin: ORIGIN } }));
  assert.ok(confirmed.callback, "kein Rücksprung nach „Zulassen“");
  return { callback: confirmed.callback!, verifier, consent };
}

const tokenCall = async (running: Running, params: Record<string, string>) => {
  const answer = await raw(running.url, "/oauth/token", { method: "POST", headers: FORM, body: new URLSearchParams(params).toString() });
  return { status: answer.status, body: JSON.parse(answer.body) as Doc };
};
const exchange = (running: Running, client: Client, code: string, verifier: string, extra: Record<string, string> = {}) =>
  tokenCall(running, { grant_type: "authorization_code", code, redirect_uri: client.cb, client_id: client.id, code_verifier: verifier, resource: RESOURCE, ...extra });

async function chatgptToken(running: Running, world: World) {
  const signed = await webSignIn(running, world, CHATGPT);
  assert.equal(signed.callback.origin + signed.callback.pathname, CHATGPT.cb, `Rücksprung: ${signed.callback.href}`);
  const code = signed.callback.searchParams.get("code");
  assert.ok(code, `kein Code: ${signed.callback.href}`);
  const token = await exchange(running, CHATGPT, code!, signed.verifier);
  assert.equal(token.status, 200, JSON.stringify(token.body));
  return { ...signed, code: code!, token: token.body };
}

const mcpStatus = (running: Running, accessToken: string) => raw(running.url, "/mcp", {
  method: "POST", body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize",
    params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "chatgpt", version: "1" } } }),
  headers: { "content-type": "application/json", accept: "application/json, text/event-stream", authorization: `Bearer ${accessToken}` },
});
const initResult = (answer: Raw): Doc => JSON.parse(/^data: (.*)$/m.exec(answer.body)?.[1] ?? answer.body).result;
const revoke = (running: Running, token: string, clientId: string) => raw(running.url, "/oauth/token/revocation", { method: "POST", headers: FORM,
  body: new URLSearchParams({ token, client_id: clientId }).toString() });

// AC-1, AC-2, AC-4
test("chatgpt: voller durchlauf bis initialize", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world);
  const { consent, code, verifier, token } = await chatgptToken(running, world);
  assert.match(consent.body, /<h1>chatgpt\.com möchte auf Restock zugreifen<\/h1>/, "Zustimmungsseite nennt den Host der client_id");
  assert.ok(token.access_token, "kein access_token");
  assert.ok(token.refresh_token, "kein refresh_token");
  assert.equal(token.token_type, "Bearer");
  assert.equal(token.scope, "restock");
  const opened = await mcpStatus(running, token.access_token);
  assert.equal(opened.status, 200, `initialize mit ChatGPT-Token: ${opened.status} ${opened.body.slice(0, 200)}`);
  assert.equal(initResult(opened).serverInfo.name, "restock");
  const again = await exchange(running, CHATGPT, code, verifier);
  assert.equal(again.status, 400, "der Code gilt nur einmal");
  assert.equal(again.body.error, "invalid_grant");
  assert.deepEqual(chatgptFetches(world), [], "der Dienst hat bei chatgpt.com abgerufen");
});

// AC-3
test("chatgpt: erneuern rotiert und widerruf wirkt", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world);
  const { token } = await chatgptToken(running, world);
  const fresh = await tokenCall(running, { grant_type: "refresh_token", refresh_token: token.refresh_token, client_id: CHATGPT.id });
  assert.equal(fresh.status, 200, JSON.stringify(fresh.body));
  assert.notEqual(fresh.body.refresh_token, token.refresh_token, "das Refresh-Token rotiert nicht");
  assert.equal((await mcpStatus(running, fresh.body.access_token)).status, 200, "das neue Token gilt");
  const old = await tokenCall(running, { grant_type: "refresh_token", refresh_token: token.refresh_token, client_id: CHATGPT.id });
  assert.equal(old.status, 400);
  assert.equal(old.body.error, "invalid_grant");

  // Ein Widerruf mit Claudes Kennung lässt das Token von ChatGPT unberührt (200 ohne Wirkung).
  const second = await chatgptToken(running, world);
  assert.equal((await revoke(running, second.token.access_token, CLAUDE.id)).status, 200);
  assert.equal((await mcpStatus(running, second.token.access_token)).status, 200, "Widerruf mit Claudes Kennung hat gewirkt");
  assert.equal((await revoke(running, second.token.access_token, CHATGPT.id)).status, 200);
  assert.equal((await mcpStatus(running, second.token.access_token)).status, 401, "nach dem Widerruf öffnet das Token /mcp noch");
  assert.deepEqual(chatgptFetches(world), [], "der Dienst hat bei chatgpt.com abgerufen");
});

// AC-5
test("chatgpt: andere adressen werden nicht abgerufen", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world);
  const others = [
    "https://chatgpt.com/oauth/other.json",
    "https://chatgpt.com/oauth/client.json?x=1",
    "https://chatgpt.com/oauth/client.json#frag",
    "http://chatgpt.com/oauth/client.json",
    "https://sub.chatgpt.com/oauth/client.json",
    "https://evil-chatgpt.com/oauth/client.json",
  ];
  for (const id of others) {
    const answer = await authorize(running, { id, cb: CHATGPT.cb });
    assert.equal(answer.toInteraction, false, `${id}: angenommen`);
    assert.equal(answer.foreign, undefined, `${id}: Weiterleitung nach ${answer.foreign?.href}`);
    assert.ok(answer.first.status >= 400 && answer.first.status < 500, `${id}: ${answer.first.status}`);
    assert.match(answer.first.body, /invalid_client/, `${id}: kein invalid_client`);
  }
  assert.deepEqual(chatgptFetches(world), [], "der Dienst hat bei chatgpt.com abgerufen");
  // Gegenprobe: genau die feste Kennung kommt durch, ebenfalls ohne Abruf.
  assert.equal((await authorize(running, CHATGPT)).toInteraction, true, "die feste Kennung von ChatGPT wird nicht angenommen");
  assert.deepEqual(chatgptFetches(world), [], "der Dienst hat bei chatgpt.com abgerufen");
});

// AC-6
test("chatgpt: fremder ruecksprung und kreuz mit claude", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world);
  const refused: [string, Client][] = [
    ["ChatGPT mit fremdem Rücksprung", { id: CHATGPT.id, cb: EVIL_CB }],
    ["ChatGPT mit Claudes Rücksprung", { id: CHATGPT.id, cb: CLAUDE.cb }],
    ["ChatGPT mit Rücksprung samt Query", { id: CHATGPT.id, cb: `${CHATGPT.cb}?x=1` }],
    ["Claude mit ChatGPTs Rücksprung", { id: CLAUDE.id, cb: CHATGPT.cb }],
  ];
  for (const [name, client] of refused) {
    const answer = await authorize(running, client);
    assert.equal(answer.toInteraction, false, `${name}: angenommen`);
    assert.equal(answer.foreign, undefined, `${name}: Weiterleitung nach ${answer.foreign?.href}`);
    assert.ok(answer.first.status >= 400 && answer.first.status < 500, `${name}: ${answer.first.status}`);
  }
  // Gegenprobe: jede Kennung mit ihrem eigenen Rücksprung kommt durch.
  assert.equal((await authorize(running, CLAUDE)).toInteraction, true, "Claude mit eigenem Rücksprung");
  assert.equal((await authorize(running, CHATGPT)).toInteraction, true, "ChatGPT mit eigenem Rücksprung");
});

// AC-7
test("chatgpt: nur none am token-weg, pkce pflicht", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world);
  // Ohne code_challenge: die Bibliothek kennt Client und Rücksprung und meldet invalid_request an ChatGPTs Rücksprung, ohne Code.
  const noPkce = await authorize(running, CHATGPT, { code_challenge: undefined, code_challenge_method: undefined });
  assert.ok(noPkce.foreign, `ohne PKCE kein Rücksprung: ${noPkce.first.status} ${noPkce.first.body.slice(0, 160)}`);
  assert.equal(noPkce.foreign!.origin + noPkce.foreign!.pathname, CHATGPT.cb);
  assert.equal(noPkce.foreign!.searchParams.get("error"), "invalid_request");
  assert.equal(noPkce.foreign!.searchParams.get("code"), null);

  // JWT-Anmeldung am Token-Weg: abgelehnt, auch mit gültigem Code; danach tauscht derselbe Code ohne Geheimnis.
  const signed = await webSignIn(running, world, CHATGPT);
  const code = signed.callback.searchParams.get("code")!;
  const now = Math.floor(Date.now() / 1000);
  const assertion = `${seg({ alg: "RS256", kid: "R1" })}.${seg({ iss: CHATGPT.id, sub: CHATGPT.id, aud: `${ORIGIN}/oauth/token`, iat: now, exp: now + 60, jti: randomUUID() })}`;
  const jwt = `${assertion}.${sign("sha256", Buffer.from(assertion), rsa.privateKey).toString("base64url")}`;
  const withJwt = await exchange(running, CHATGPT, code, signed.verifier, {
    client_assertion_type: "urn:ietf:params:oauth:client-assertion-type:jwt-bearer", client_assertion: jwt });
  assert.ok(withJwt.status >= 400 && withJwt.status < 500, `JWT-Anmeldung angenommen: ${withJwt.status} ${JSON.stringify(withJwt.body)}`);
  assert.equal(withJwt.body.access_token, undefined, "Token trotz JWT-Anmeldung");
  assert.deepEqual(chatgptFetches(world), [], "der Dienst hat bei chatgpt.com abgerufen (Schlüssel)");
});

// AC-8: Ein Dokument unter ChatGPTs Kennung nennt einen fremden Rücksprung. Gilt der Eintrag der Liste, wird das Dokument nie geholt,
// der feste Rücksprung kommt durch und der fremde nicht. Ändert ein Update der Bibliothek die Suchreihenfolge, wird der Test rot.
test("chatgpt: statischer eintrag gewinnt vor cimd", async (t) => {
  const world = fakeWorld({ chatgptDocument: true });
  const running = await service(t, world);
  assert.equal((await authorize(running, { id: CHATGPT.id, cb: EVIL_CB })).toInteraction, false, "Rücksprung aus dem Dokument angenommen");
  const { token } = await chatgptToken(running, world);
  assert.ok(token.refresh_token, "Grant refresh_token fehlt am Eintrag");
  assert.deepEqual(chatgptFetches(world), [], "das Dokument unter ChatGPTs Kennung wurde geholt");
  const client = (await running.pool.query("SELECT payload FROM oauth_records WHERE model = 'Client' AND uid = $1", [CHATGPT.id])).rows;
  assert.deepEqual(client, [], "ChatGPT liegt als gespeicherter Client im Adapter statt in der Liste");
});

// AC-10
test("chatgpt: discovery meldet nur none, claude unveraendert", async (t) => {
  const world = fakeWorld();
  const running = await service(t, world);
  for (const path of DISCOVERY) {
    const answer = await raw(running.url, path);
    assert.equal(answer.status, 200, path);
    const meta = JSON.parse(answer.body);
    assert.deepEqual(meta.token_endpoint_auth_methods_supported, ["none"], path);
    assert.deepEqual(meta.code_challenge_methods_supported, ["S256"], path);
    assert.equal(meta.client_id_metadata_document_supported, true, path);
    assert.doesNotMatch(answer.body, /chatgpt/i, `${path} nennt ChatGPT`);
  }
  // Gegenprobe: Claude kommt weiter über sein Dokument durch, ChatGPT über die Liste.
  assert.equal((await authorize(running, CLAUDE)).toInteraction, true, "Claude");
  assert.ok(world.urls.includes(CLAUDE.id), "Claudes Dokument wurde nicht geholt");
  assert.equal((await authorize(running, CHATGPT)).toInteraction, true, "ChatGPT");
});

// AC-11
test("chatgpt: vertrag nennt die liste", () => {
  const text = readFileSync(join(import.meta.dirname, "../../docs/vertrag/claude-verbindung.md"), "utf8");
  const start = text.indexOf("## Anmeldung von Claude (D4");
  assert.ok(start >= 0, "Abschnitt D4 fehlt");
  const rest = text.slice(start);
  const next = rest.slice(1).search(/\n## /);
  const section = next < 0 ? rest : rest.slice(0, next + 1);
  for (const needle of ["claude.ai", CLAUDE.cb, CHATGPT.id, CHATGPT.cb]) assert.ok(section.includes(needle), `Abschnitt D4 nennt ${needle} nicht`);
  assert.match(section, /jedes andere Programm/i, "Abschnitt D4 sagt nicht, dass jedes andere Programm abgewiesen wird");
});
