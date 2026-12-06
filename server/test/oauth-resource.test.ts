// Übernommen aus dem Healthy-Habits-Dienst (server/test/oauth-resource.test.ts @ d3888a1, dort aus loose-ends @ 24a6da6); angepasst (#284, D4): Tür Pflicht (allowedSubs im Start-Helfer); entfallen die Tests zu publicUrlFromEnv der Vorlage (Restock: config.ts, config.test.ts aus D1); „konto durchgereicht“ und „konten getrennt“ folgen in D5 (#285)
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import http from "node:http";
import { createServer } from "node:net";
import { join } from "node:path";
import pg from "pg";
import { OAuthError, OAuthErrorCode, type AuthInfo, type OAuthTokenVerifier } from "@modelcontextprotocol/server";
import { start } from "../src/main.ts";
import { createSession, findOrCreate } from "../src/accounts.ts";

// Schnitt 1 of #621: the service as an OAuth protected resource (RFC 9728, RFC 8707, RFC 6750). B2b: PUBLIC_URL has no default.
// Restock: the door is mandatory, so every start gets a list (DOOR).

type Doc = Record<string, any>;
type T = { after: (fn: () => Promise<void>) => void; mock: any };
type Options = Partial<Parameters<typeof start>[0]> & Record<string, unknown>;

const databaseUrl = process.env.DATABASE_URL;
if (!databaseUrl) throw new Error("DATABASE_URL fehlt: die Tests laufen nur gegen echtes Postgres");
const migrations = join(import.meta.dirname, "../migrations");
const ROOT = join(import.meta.dirname, "../..");
const ORIGIN = "https://restock.example";
const RESOURCE = `${ORIGIN}/mcp`;
const META_PATH = "/.well-known/oauth-protected-resource/mcp";
const META = `${ORIGIN}${META_PATH}`;
const DOCUMENT = { resource: RESOURCE, authorization_servers: [ORIGIN], bearer_methods_supported: ["header"] };
const DOOR = { allowedSubs: new Set(["sub.henning"]) };
const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z/;

// Each service gets its own schema (search_path in the URL) and its own application_name, so runs never meet.
async function service(t: T, options: Options = {}) {
  const schema = `t_${randomUUID().replaceAll("-", "")}`;
  const applicationName = `restock-oauth-${schema.slice(2, 14)}`;
  const admin = new pg.Pool({ connectionString: databaseUrl });
  await admin.query(`CREATE SCHEMA ${schema}`);
  const url = new URL(databaseUrl!);
  url.searchParams.set("options", `-c search_path=${schema}`);
  // The public address is mandatory with the issuer; the default for these tests is ORIGIN, a test can hand in its own.
  const oauth = { publicUrl: ORIGIN, ...(options.oauth as object | undefined) };
  const running = await start({ databaseUrl: url.toString(), port: 0, migrationsDir: migrations, applicationName, auth: DOOR, ...options, oauth } as never);
  t.after(async () => {
    await running.close();
    await admin.query(`DROP SCHEMA ${schema} CASCADE`);
    await admin.end();
  });
  return { ...running, admin, databaseUrl: url.toString() };
}

function dataPool(t: T, url: string): pg.Pool {
  const pool = new pg.Pool({ connectionString: url });
  t.after(async () => { await pool.end(); });
  return pool;
}

async function freePort(): Promise<number> {
  const probe = createServer();
  await new Promise<void>((done) => probe.listen(0, "127.0.0.1", done));
  const port = (probe.address() as { port: number }).port;
  await new Promise((done) => probe.close(done));
  return port;
}

function capturedLines(t: T): string[] {
  const lines: string[] = [];
  for (const name of ["log", "error", "warn", "info", "debug"]) {
    t.mock.method(console, name, (...args: unknown[]) => { lines.push(args.map(String).join(" ")); });
  }
  return lines;
}

const inAnHour = () => Math.floor(Date.now() / 1000) + 3600;
function info(token: string, change: Partial<AuthInfo> = {}): AuthInfo {
  return { token, clientId: "claude-test", scopes: [], expiresAt: inAnHour(), resource: new URL(RESOURCE), extra: {}, ...change };
}

// Maps a token string to its AuthInfo; anything else is an unknown token. Counts every call.
function verifier(table: Record<string, AuthInfo>) {
  const v = { calls: 0, verifyAccessToken: async (token: string): Promise<AuthInfo> => {
    v.calls++;
    const found = table[token];
    if (found === undefined) throw new OAuthError(OAuthErrorCode.InvalidToken, "unknown token");
    return found;
  } };
  return v;
}

type Raw = { status: number; headers: http.IncomingHttpHeaders; body: string };
// node:http, so the Host header can be set (fetch would refuse it).
function raw(url: string, path: string, options: { method?: string; headers?: Record<string, string>; body?: string } = {}): Promise<Raw> {
  return new Promise((done, fail) => {
    const request = http.request(`${url}${path}`, { method: options.method ?? "GET", headers: options.headers }, (answer) => {
      let body = "";
      answer.setEncoding("utf8");
      answer.on("data", (chunk) => { body += chunk; });
      answer.on("end", () => done({ status: answer.statusCode!, headers: answer.headers, body }));
    });
    request.on("error", fail);
    request.end(options.body);
  });
}

const INIT = JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize",
  params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "probe", version: "1" } } });
const mcpPost = (url: string, headers: Record<string, string> = {}, host?: string) => raw(url, "/mcp", {
  method: "POST", body: INIT,
  headers: { "content-type": "application/json", accept: "application/json, text/event-stream", ...(host ? { host } : {}), ...headers },
});

function assertChallenge(answer: Raw, meta = META, name = "") {
  assert.equal(answer.status, 401, `${name}: ${answer.status} ${answer.body}`);
  const challenge = String(answer.headers["www-authenticate"] ?? "");
  assert.match(challenge, /^Bearer /, `${name}: ${challenge}`);
  assert.ok(challenge.includes(`resource_metadata="${meta}"`), `${name}: ${challenge}`);
  return challenge;
}

test("oauth-resource: metadaten dokument", async (t) => {
  const running = await service(t);
  await running.ready;
  const answer = await raw(running.url, META_PATH);
  assert.equal(answer.status, 200, answer.body);
  assert.match(String(answer.headers["content-type"]), /^application\/json/);
  assert.deepEqual(JSON.parse(answer.body), DOCUMENT);
  assert.equal(answer.headers["access-control-allow-origin"], undefined);
});

test("oauth-resource: metadaten nur get", async (t) => {
  const running = await service(t);
  await running.ready;
  for (const method of ["POST", "PUT", "DELETE", "HEAD"]) {
    const answer = await raw(running.url, META_PATH, { method });
    assert.equal(answer.status, 405, method);
    assert.equal(answer.headers.allow, "GET", method);
    assert.equal(answer.body, "", method);
  }
});

test("oauth-resource: metadaten vor migrate", async (t) => {
  const port = await freePort();
  const running = await start({
    databaseUrl: `postgres://postgres@127.0.0.1:${port}/postgres`, port: 0, migrationsDir: migrations, retryMs: 50, maxAttempts: 20,
    auth: DOOR, oauth: { publicUrl: ORIGIN },
  });
  t.after(running.close);
  const refused = assert.rejects(running.ready);
  const meta = await raw(running.url, META_PATH);
  assert.equal(meta.status, 200, "Metadaten brauchen keine Datenbank");
  assert.deepEqual(JSON.parse(meta.body), DOCUMENT);
  const mcp = await mcpPost(running.url);
  assert.equal(mcp.status, 503, "vor migrate 503, nicht 401");
  assert.equal(mcp.body, "");
  await refused;
  const live = await service(t);
  await live.ready;
  assertChallenge(await mcpPost(live.url), META, "nach ready");
});

test("oauth-resource: mcp ohne token 401", async (t) => {
  const running = await service(t);
  await running.ready;
  const answer = await mcpPost(running.url);
  const challenge = assertChallenge(answer);
  assert.ok(challenge.includes('error="invalid_token"'), challenge);
  const body = JSON.parse(answer.body);
  assert.equal(body.error, "invalid_token");
  assert.equal(body.jsonrpc, undefined, "kein MCP-Antwortkörper");
  assert.equal(body.result, undefined, "kein MCP-Antwortkörper");
});

test("oauth-resource: ablehnungstabelle", async (t) => {
  const past = Math.floor(Date.now() / 1000) - 60;
  const v = verifier({
    fremd: info("fremd", { resource: new URL("https://anderer.example/mcp") }),
    ohne_resource: info("ohne_resource", { resource: undefined }),
    ohne_ablauf: info("ohne_ablauf", { expiresAt: undefined }),
    abgelaufen: info("abgelaufen", { expiresAt: past }),
  });
  const running = await service(t, { oauth: { verifier: v } });
  await running.ready;
  const cases: [string, string, RegExp | undefined][] = [
    ["(a) Basic", "Basic eDp4", undefined],
    ["(b) unbekannt", "Bearer unbekannt", undefined],
    ["(c) fremde Ressource", "Bearer fremd", /not issued for this resource/],
    ["(d) ohne Ressource", "Bearer ohne_resource", undefined],
    ["(e) ohne Ablauf", "Bearer ohne_ablauf", /no expiration time/],
    ["(f) abgelaufen", "Bearer abgelaufen", undefined],
  ];
  for (const [name, authorization, description] of cases) {
    const answer = await mcpPost(running.url, { authorization });
    const challenge = assertChallenge(answer, META, name);
    if (description) assert.match(`${challenge} ${answer.body}`, description, name);
  }
});

test("oauth-resource: verifizierer wirft 500", async (t) => {
  const lines = capturedLines(t);
  const SECRET = "geheimnis-im-fehler-4711";
  const TOKEN = "token-das-nie-ins-log-darf-4711";
  const throwing = { verifyAccessToken: async (): Promise<AuthInfo> => { throw new Error(SECRET); } };
  const running = await service(t, { oauth: { verifier: throwing } });
  await running.ready;
  const answer = await mcpPost(running.url, { authorization: `Bearer ${TOKEN}` });
  assert.equal(answer.status, 500);
  assert.equal(JSON.parse(answer.body).error, "server_error");
  const health = await (await fetch(`${running.url}/health`)).json();
  assert.ok(health.errorRate > 0, `500 nicht im Fehlerfenster: ${JSON.stringify(health)}`);
  await running.close();
  for (const line of lines) {
    assert.ok(!line.includes(TOKEN), `Token im Log: ${line}`);
    assert.ok(!line.includes(SECRET), `Ausnahmetext im Log: ${line}`);
    assert.match(line, ISO);
  }
});

test("oauth-resource: app-sitzung abgelehnt", async (t) => {
  const running = await service(t, { oauth: {} });
  await running.ready;
  const pool = dataPool(t, running.databaseUrl);
  const account = await findOrCreate(pool, "001234.app-sitzung.0815");
  const session = await createSession(pool, account);
  for (const token of [session, "irgendwas", randomUUID()]) assertChallenge(await mcpPost(running.url, { authorization: `Bearer ${token}` }), META, token);
  const bare = await service(t);
  await bare.ready;
  assertChallenge(await mcpPost(bare.url, { authorization: `Bearer ${session}` }), META, "ohne oauth-Option");
});

test("oauth-resource: mcp vor migrate 503", async (t) => {
  const port = await freePort();
  const v = verifier({ gut: info("gut") });
  const running = await start({
    databaseUrl: `postgres://postgres@127.0.0.1:${port}/postgres`, port: 0, migrationsDir: migrations, retryMs: 50, maxAttempts: 20,
    auth: DOOR, oauth: { publicUrl: ORIGIN, verifier: v },
  } as never);
  t.after(running.close);
  const refused = assert.rejects(running.ready);
  for (const headers of [{ authorization: "Bearer gut" }, {}] as Record<string, string>[]) {
    const answer = await mcpPost(running.url, headers);
    assert.equal(answer.status, 503, JSON.stringify(headers));
    assert.equal(answer.body, "");
  }
  assert.equal(v.calls, 0, "Verifizierer vor migrate aufgerufen");
  await refused;
  const w = verifier({});
  const live = await service(t, { oauth: { verifier: w } });
  await live.ready;
  assertChallenge(await mcpPost(live.url, { authorization: "Bearer gut" }), META, "nach ready");
  assert.equal(w.calls, 1, "nach ready prüft der Verifizierer");
});

test("oauth-resource: ressource folgt public url", async (t) => {
  const local = "http://127.0.0.1";
  const localMeta = `${local}${META_PATH}`;
  const v = verifier({
    eigen: info("eigen", { resource: new URL(`${local}/mcp`), extra: {} }),
    boese: info("boese", { resource: new URL("http://evil.example/mcp") }),
  });
  const running = await service(t, { oauth: { publicUrl: local, verifier: v } });
  await running.ready;
  for (const host of [undefined, "evil.example"]) {
    const meta = await raw(running.url, META_PATH, host ? { headers: { host } } : {});
    assert.equal(meta.status, 200, String(host));
    assert.deepEqual(JSON.parse(meta.body), { resource: `${local}/mcp`, authorization_servers: [local], bearer_methods_supported: ["header"] });
    assertChallenge(await mcpPost(running.url, {}, host), localMeta, `ohne Token, Host ${host}`);
    assertChallenge(await mcpPost(running.url, { authorization: "Bearer boese" }, host), localMeta, `fremde Audience, Host ${host}`);
  }
  const accepted = await mcpPost(running.url, { authorization: "Bearer eigen" }, "evil.example");
  assert.notEqual(accepted.status, 401, "das Token der konfigurierten Ressource gilt");
});

test("oauth-resource: nicht ueberschreibbar", async (t) => {
  const fake = async () => new Response("gefaelscht", { status: 418 });
  const running = await service(t, { auth: DOOR, extraRoutes: { [META_PATH]: fake, "/mcp": fake } });
  await running.ready;
  const meta = await raw(running.url, META_PATH);
  assert.equal(meta.status, 200);
  assert.deepEqual(JSON.parse(meta.body), DOCUMENT);
  assertChallenge(await mcpPost(running.url), META, "/mcp");
  // Since #621 S3 the issuer owns this path; without keys it answers 503 (AC-13), never the extra route.
  assert.equal((await raw(running.url, "/.well-known/oauth-authorization-server")).status, 503, "Aussteller ohne Schlüssel");
});

// The file boundary of S1 is checked once at validation, not here: a diff against origin/main fails in a shallow CI
// checkout and on main itself after the merge.
test("oauth-resource: grenze", () => {
  const resource = readFileSync(join(ROOT, "server/src/oauth-resource.ts"), "utf8");
  assert.doesNotMatch(resource, /console\./, "kein console.* in oauth-resource.ts");
  assert.doesNotMatch(resource, /DEFAULT_PUBLIC_URL|henemm\.com/, "keine Vorgabe-Adresse");
});
