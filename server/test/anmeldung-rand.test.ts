// Übernommen aus dem Healthy-Habits-Dienst (server/test/anmeldung-rand.test.ts @ d3888a1); angepasst (#284, D4): Scope und Servername restock, Tür Pflicht (allowedSubs im Start-Helfer).
// Eigenheiten der Claude-Anmeldung ohne eigenen Fall in den übernommenen Tests (docs/claude-anmeldung-pruefliste.md, Nr. 11, 13, 17, 22). Der Dienst läuft echt, claude.ai ist ein eingereichtes fetch.
import { test } from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, randomUUID } from "node:crypto";
import http from "node:http";
import { connect } from "node:net";
import { join } from "node:path";
import pg from "pg";
import { OAuthError, OAuthErrorCode, type AuthInfo } from "@modelcontextprotocol/server";
import { findOrCreate } from "../src/accounts.ts";
import { start } from "../src/main.ts";
import { oauthKeysFromEnv } from "../src/oauth-provider.ts";

type T = { after: (fn: () => Promise<void>) => void };
type Raw = { status: number; headers: http.IncomingHttpHeaders; body: string };

const databaseUrl = process.env.DATABASE_URL;
if (!databaseUrl) throw new Error("DATABASE_URL fehlt: die Tests laufen nur gegen echtes Postgres");
const migrations = join(import.meta.dirname, "../migrations");
const ORIGIN = "https://restock.test";
const CODE_CID = "https://claude.ai/oauth/claude-code-client-metadata";
const WEB_CID = "https://claude.ai/oauth/mcp-oauth-client-metadata";
const PROXY = { host: "restock.test", "x-forwarded-proto": "https" };
const keys = oauthKeysFromEnv({
  OAUTH_COOKIE_KEYS: "cookie-schluessel-".padEnd(40, "k"),
  OAUTH_SIGNING_JWK: JSON.stringify(generateKeyPairSync("ec", { namedCurve: "P-256" }).privateKey.export({ format: "jwk" })),
})!;

// Claudes Client-Dokumente: das gehostete (Rücksprung bei claude.ai) und das von Claude Code (Loopback, kein application_type).
const documents: Record<string, object> = {
  [WEB_CID]: { client_id: WEB_CID, client_name: "Claude", redirect_uris: ["https://claude.ai/api/mcp/auth_callback"], token_endpoint_auth_method: "none",
    grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] },
  [CODE_CID]: { client_id: CODE_CID, client_name: "Claude Code", redirect_uris: ["http://localhost/callback", "http://127.0.0.1/callback"],
    token_endpoint_auth_method: "none", grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] },
};
const claudeFetch = (async (input: string | URL | Request) => {
  const url = String(input instanceof Request ? input.url : input);
  return url in documents ? Response.json(documents[url]) : new Response("not found", { status: 404 });
}) as typeof fetch;

async function service(t: T, oauth: Record<string, unknown> = {}) {
  const admin = new pg.Pool({ connectionString: databaseUrl });
  const schema = `t_${randomUUID().replaceAll("-", "")}`;
  await admin.query(`CREATE SCHEMA ${schema}`);
  const parsed = new URL(databaseUrl!);
  parsed.searchParams.set("options", `-c search_path=${schema}`);
  const running = await start({ databaseUrl: parsed.toString(), port: 0, migrationsDir: migrations, applicationName: `restock-rand-${randomUUID().slice(0, 8)}`,
    auth: { allowedSubs: new Set(["sub.henning"]) }, oauth: { publicUrl: ORIGIN, keys, fetch: claudeFetch, ...oauth } } as never);
  const pool = new pg.Pool({ connectionString: parsed.toString() });
  t.after(async () => { await running.close(); await pool.end(); await admin.query(`DROP SCHEMA ${schema} CASCADE`); await admin.end(); });
  await running.ready;
  return { ...running, pool };
}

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
const authorize = (clientId: string, redirectUri: string) => `/oauth/auth?${new URLSearchParams({
  client_id: clientId, redirect_uri: redirectUri, response_type: "code", scope: "restock offline_access", state: "s1",
  resource: `${ORIGIN}/mcp`, code_challenge: "c".repeat(43), code_challenge_method: "S256" })}`;

// Nr. 11: claude.ai folgt den MCP-Revisionen 2025-03-26, 2025-06-18 und 2025-11-25 und beginnt mit initialize.
async function mcpDoor(t: T): Promise<(body: object, headers?: Record<string, string>) => Promise<{ status: number; type: string; body: Record<string, any> }>> {
  let account = "";
  const verifier = { verifyAccessToken: async (token: string): Promise<AuthInfo> => {
    if (token !== "gut") throw new OAuthError(OAuthErrorCode.InvalidToken, "unknown");
    return { token, clientId: "claude-test", scopes: ["restock"], expiresAt: Math.floor(Date.now() / 1000) + 3600, resource: new URL(`${ORIGIN}/mcp`), extra: { account } };
  } };
  const running = await service(t, { verifier });
  account = await findOrCreate(running.pool, "001234.revisionen.0815");
  return async (body, headers = {}) => {
    const answer = await raw(running.url, "/mcp", { method: "POST", body: JSON.stringify({ jsonrpc: "2.0", id: 1, ...body }),
      headers: { "content-type": "application/json", accept: "application/json, text/event-stream", authorization: "Bearer gut", ...headers } });
    const text = /^data: (.*)$/m.exec(answer.body)?.[1] ?? answer.body;
    return { status: answer.status, type: String(answer.headers["content-type"]), body: text ? JSON.parse(text) : {} };
  };
}
const initialize = (protocolVersion: string) => ({ method: "initialize", params: { protocolVersion, capabilities: {}, clientInfo: { name: "claude-ai", version: "1" } } });

test("mcp revisionen: initialize wird in allen drei Revisionen beantwortet", async (t) => {
  const send = await mcpDoor(t);
  for (const protocolVersion of ["2025-03-26", "2025-06-18", "2025-11-25"]) {
    const answer = await send(initialize(protocolVersion));
    assert.equal(answer.status, 200, `${protocolVersion}: ${answer.status} ${JSON.stringify(answer.body).slice(0, 200)}`);
    assert.equal(answer.body.result.protocolVersion, protocolVersion, `${protocolVersion}: Revision nicht bestätigt`);
    assert.equal(answer.body.result.serverInfo.name, "restock");
  }
});

// Issue #315. Spec: docs/specs/services/claude-dienst-bibliotheken.md, AC-4 und AC-5. Die Revision 2026-07-28 kennt kein initialize: jede
// Anfrage trägt die Revision im Umschlag (_meta) und in den Köpfen.
const V2026 = "2026-07-28";
const envelope = (version = V2026) => ({ _meta: { "io.modelcontextprotocol/protocolVersion": version,
  "io.modelcontextprotocol/clientInfo": { name: "claude-ai", version: "1" }, "io.modelcontextprotocol/clientCapabilities": {} } });
const heads = (method: string, version = V2026): Record<string, string> => ({ "mcp-protocol-version": version, "mcp-method": method });
const TOOLS = ["add_items", "check_off", "due_soon", "get_order_result", "list_items", "move_item", "overview", "search_items", "update_item", "withdraw_item"];

test("#315-T3: mcp 2026-07-28: discover, tools/list und tools/call werden ohne initialize bedient", async (t) => {
  const send = await mcpDoor(t);
  const discover = await send({ method: "server/discover", params: envelope() }, heads("server/discover"));
  const list = await send({ method: "tools/list", params: envelope() }, heads("tools/list"));
  const overview = await send({ method: "tools/call", params: { name: "overview", arguments: {}, ...envelope() } }, { ...heads("tools/call"), "mcp-name": "overview" });
  for (const [name, answer] of Object.entries({ discover, list, overview })) {
    assert.equal(answer.status, 200, `${name}: ${answer.status} ${JSON.stringify(answer.body).slice(0, 200)}`);
    assert.match(answer.type, /^application\/json/, name);
  }
  assert.deepEqual(discover.body.result.supportedVersions, [V2026]);
  assert.deepEqual(list.body.result.tools.map((tool: { name: string }) => tool.name).sort(), TOOLS);
  assert.notEqual(overview.body.result.isError, true);
  assert.equal(JSON.parse(overview.body.result.content[0].text).transcript, "missing");
});

test("#315-T4: mcp 2026-07-28: widerspruechliche, fehlende und unbekannte revision werden abgelehnt", async (t) => {
  const send = await mcpDoor(t);
  const list = { method: "tools/list", params: envelope() };
  const refused: [string, number, Awaited<ReturnType<typeof send>>][] = [
    ["Umschlag ohne Kopf", -32020, await send(list)],
    ["Kopf gegen Umschlag", -32020, await send(list, heads("tools/list", "2025-11-25"))],
    ["unbekannte Revision", -32022, await send({ method: "tools/list", params: envelope("2099-01-01") }, heads("tools/list", "2099-01-01"))],
    ["Kopf ohne Umschlag", -32602, await send({ method: "tools/list", params: {} }, heads("tools/list"))],
    ["initialize mit Kopf", -32020, await send(initialize(V2026), { "mcp-protocol-version": V2026 })],
  ];
  for (const [name, code, answer] of refused) assert.deepEqual([answer.status, answer.body.error?.code], [400, code], `${name}: ${JSON.stringify(answer.body)}`);
  assert.deepEqual(refused[2][2].body.error.data.supported, [V2026]);
  const negotiated = await send(initialize(V2026));
  assert.deepEqual([negotiated.status, negotiated.body.result?.protocolVersion], [200, "2025-11-25"], "initialize ohne Kopf");
  assert.equal((await send(list, { ...heads("tools/list"), authorization: "Bearer falsch" })).status, 401, "ohne gültiges Token");
});

// Nr. 13: Claude Code ruft mit einem Loopback-Rücksprung samt Port zurück; sein Dokument hat kein application_type: native.
// Das ist wie in Loose Ends nicht unterstützt. Der Test hält fest, dass der Dienst dann nicht zum Loopback weiterleitet.
test("claude code: loopback-ruecksprung mit port wird abgelehnt, ohne weiterleitung", async (t) => {
  const running = await service(t);
  const refused = await raw(running.url, authorize(CODE_CID, "http://localhost:51234/callback"), { headers: PROXY });
  assert.equal(refused.status, 400);
  assert.match(refused.body, /invalid_redirect_uri/);
  assert.equal(refused.headers.location, undefined, "Weiterleitung zum Loopback");
  const listed = await raw(running.url, authorize(CODE_CID, "http://localhost/callback"), { headers: PROXY });
  assert.equal(listed.status, 303, "der im Dokument genannte Rücksprung ohne Port gilt");
});

// Nr. 17: TLS endet am nginx; provider.proxy = true heißt, X-Forwarded-Proto zählt. Mit https markiert der Dienst sein Cookie secure.
test("proxy: x-forwarded-proto bestimmt das secure-cookie, der aussteller bleibt der konfigurierte origin", async (t) => {
  const running = await service(t);
  const cookies = async (headers: Record<string, string>) => {
    const answer = await raw(running.url, authorize(WEB_CID, "https://claude.ai/api/mcp/auth_callback"), { headers });
    assert.equal(answer.status, 303, answer.body);
    return [answer.headers["set-cookie"] ?? []].flat();
  };
  const behind = await cookies(PROXY);
  assert.ok(behind.length > 0 && behind.every((line) => /;\s*secure/i.test(line)), `Cookies hinter dem Proxy ohne secure: ${behind.join(" | ")}`);
  const direct = await cookies({ host: "restock.test" });
  assert.ok(direct.length > 0 && direct.every((line) => !/;\s*secure/i.test(line)), "ohne X-Forwarded-Proto gilt die Verbindung als unverschlüsselt");
  for (const host of ["restock.test", "evil.example"]) {
    const meta = JSON.parse((await raw(running.url, "/.well-known/oauth-authorization-server", { headers: { ...PROXY, host } })).body);
    assert.equal(meta.issuer, ORIGIN, `Aussteller folgt dem Host ${host}`);
  }
  // Gegenprüfung Runde 1 (F002): auch die Endpunkt-Adressen folgen weder Host noch X-Forwarded-Host, auf beiden Discovery-Pfaden.
  const foreign: Record<string, string>[] = [
    { ...PROXY, host: "evil.example" }, { ...PROXY, "x-forwarded-host": "evil.example" },
    { ...PROXY, host: "evil.example", "x-forwarded-host": "boese.example" }, { host: "evil.example", "x-forwarded-proto": "https", "x-forwarded-host": "boese.example, evil.example" },
  ];
  for (const path of ["/.well-known/oauth-authorization-server", "/.well-known/openid-configuration"]) {
    for (const headers of foreign) {
      const answer = await raw(running.url, path, { headers });
      const where = `${path} mit ${JSON.stringify(headers)}`;
      assert.equal(answer.status, 200, where);
      assert.ok(!/evil\.example|boese\.example/.test(answer.body), `${where}: fremder Host im Dokument`);
      const meta = JSON.parse(answer.body);
      assert.equal(meta.issuer, ORIGIN, where);
      const addresses = Object.entries(meta).filter(([key, value]) => typeof value === "string" && (key.endsWith("_endpoint") || key === "jwks_uri"));
      for (const name of ["authorization_endpoint", "token_endpoint", "jwks_uri", "revocation_endpoint"]) {
        assert.ok(addresses.some(([key]) => key === name), `${where}: ${name} fehlt`);
      }
      for (const [key, value] of addresses) assert.ok(String(value).startsWith(`${ORIGIN}/oauth/`), `${where}: ${key} = ${value}`);
    }
  }
  // Der Fluss selbst bleibt beim konfigurierten Ursprung: die Weiterleitung zur Interaktion ist ein Pfad des Dienstes.
  const redirected = await raw(running.url, authorize(WEB_CID, "https://claude.ai/api/mcp/auth_callback"), { headers: foreign[2] });
  assert.equal(redirected.status, 303, redirected.body);
  assert.ok(!/evil\.example|boese\.example/.test(String(redirected.headers.location)), `Weiterleitung nennt den fremden Host: ${redirected.headers.location}`);
});

// Gegenprüfung Runde 2 (F002-R): eine absolute Request-URI (GET http://fremd/pfad) lässt sich mit node:http nicht senden, daher roh über
// einen Socket. Sie darf die Adressen des Ausstellers so wenig verschieben wie der Host-Kopf.
function rawLine(url: string, target: string, headers: Record<string, string>): Promise<{ status: number; body: string }> {
  const { hostname, port } = new URL(url);
  return new Promise((done, fail) => {
    const socket = connect(Number(port), hostname, () => {
      socket.write(`GET ${target} HTTP/1.1\r\n${Object.entries(headers).map(([k, v]) => `${k}: ${v}\r\n`).join("")}Connection: close\r\n\r\n`);
    });
    let text = "";
    socket.setEncoding("utf8");
    socket.on("data", (chunk) => { text += chunk; });
    socket.on("end", () => done({ status: Number(/^HTTP\/1\.1 (\d{3})/.exec(text)?.[1]), body: text.slice(text.indexOf("\r\n\r\n") + 4) }));
    socket.on("error", fail);
  });
}

test("proxy: eine absolute request-uri mit fremdem host verschiebt keine adresse des ausstellers", async (t) => {
  const running = await service(t);
  const targets = ["http://evil.example:8080", "https://evil.example:8443", "HTTP://EVIL.example"];
  const heads: Record<string, string>[] = [
    { Host: "restock.test", "X-Forwarded-Proto": "https" }, { Host: "evil.example:8080", "X-Forwarded-Proto": "https" },
    { Host: "restock.test", "X-Forwarded-Proto": "https", "X-Forwarded-Host": "boese.example" },
  ];
  let checked = 0;
  for (const path of ["/.well-known/oauth-authorization-server", "/.well-known/openid-configuration"]) {
    for (const target of targets) {
      for (const headers of heads) {
        const answer = await rawLine(running.url, `${target}${path}`, headers);
        const where = `GET ${target}${path} mit ${JSON.stringify(headers)}`;
        assert.equal(answer.status, 200, `${where}: ${answer.body.slice(0, 200)}`);
        assert.ok(!/evil\.example|boese\.example/i.test(answer.body), `${where}: fremder Host im Dokument`);
        const meta = JSON.parse(answer.body.slice(answer.body.indexOf("{"), answer.body.lastIndexOf("}") + 1));
        assert.equal(meta.issuer, ORIGIN, where);
        for (const name of ["authorization_endpoint", "token_endpoint", "jwks_uri", "revocation_endpoint"]) {
          assert.ok(String(meta[name]).startsWith(`${ORIGIN}/oauth/`), `${where}: ${name} = ${meta[name]}`);
        }
        for (const [key, value] of Object.entries(meta)) {
          if (key.endsWith("_endpoint")) assert.ok(String(value).startsWith(`${ORIGIN}/oauth/`), `${where}: ${key} = ${value}`);
        }
        checked++;
      }
    }
  }
  assert.equal(checked, 18);
  // Auch der Beginn des Flusses bleibt beim Dienst: Query der absoluten URI wird gelesen, die Weiterleitung nennt keinen fremden Host.
  const begun = await rawLine(running.url, `http://evil.example:8080${authorize(WEB_CID, "https://claude.ai/api/mcp/auth_callback")}`, heads[1]);
  assert.equal(begun.status, 303, begun.body.slice(0, 200));
  // Außerhalb des Ausstellers folgt nichts der absoluten URI: die Metadaten der Ressource nennen nur PUBLIC_URL.
  const resource = await rawLine(running.url, "http://evil.example:8080/.well-known/oauth-protected-resource/mcp", heads[1]);
  assert.ok(!/evil\.example/i.test(resource.body), `Ressourcen-Metadaten nennen den fremden Host: ${resource.status} ${resource.body.slice(0, 200)}`);
  const door = await raw(running.url, "/mcp", { headers: { host: "evil.example:8080" } });
  assert.equal(door.status, 401);
  assert.ok(String(door.headers["www-authenticate"]).includes(`resource_metadata="${ORIGIN}/.well-known/oauth-protected-resource/mcp"`), String(door.headers["www-authenticate"]));
});

// Gegenprüfung Runde 1 (F007): Pushed Authorization Requests stehen nicht in der Wegetabelle der Spec und sind abgeschaltet.
test("par: abgeschaltet, die discovery nennt ihn nicht und POST /oauth/request ist 404", async (t) => {
  const running = await service(t);
  for (const path of ["/.well-known/oauth-authorization-server", "/.well-known/openid-configuration"]) {
    const meta = JSON.parse((await raw(running.url, path, { headers: PROXY })).body);
    assert.equal(meta.pushed_authorization_request_endpoint, undefined, path);
    assert.equal(meta.require_pushed_authorization_requests, undefined, path);
    assert.ok(!JSON.stringify(meta).includes("/oauth/request"), `${path} nennt den Weg`);
  }
  const pushed = await raw(running.url, "/oauth/request", { method: "POST", headers: { ...PROXY, "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: WEB_CID, redirect_uri: "https://claude.ai/api/mcp/auth_callback", response_type: "code",
      code_challenge: "c".repeat(43), code_challenge_method: "S256" }).toString() });
  assert.equal(pushed.status, 404, pushed.body);
  assert.equal(await (async () => Number((await running.pool.query("SELECT count(*) FROM oauth_records WHERE model = 'PushedAuthorizationRequest'")).rows[0].count))(), 0);
});

// Nr. 22: id_token_signed_response_alg ES256, weil der Dienst nur einen ES256-Schlüssel hat; sonst wäre Claudes Dokument ohne Angabe ungültig.
test("es256: der aussteller kennt nur ES256 und claudes dokument ohne angabe wird angenommen", async (t) => {
  const running = await service(t);
  const meta = JSON.parse((await raw(running.url, "/.well-known/openid-configuration", { headers: PROXY })).body);
  assert.deepEqual(meta.id_token_signing_alg_values_supported, ["ES256"]);
  assert.equal((await raw(running.url, authorize(WEB_CID, "https://claude.ai/api/mcp/auth_callback"), { headers: PROXY })).status, 303);
});
