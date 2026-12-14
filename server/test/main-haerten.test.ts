// #314: Brücke härten. Host-Prüfung vor jeder Verzweigung, Antworten des HTTP-Parsers von Node mit no-store, CONNECT mit 501,
// und einheitlich cache-control: no-store. Anfragen als rohe Bytes über node:net, weil fetch und node:http weder
// kleingeschriebene Methoden noch kaputte Hosts oder einen fehlenden Host senden.
import { test } from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, randomBytes } from "node:crypto";
import { connect, createServer } from "node:net";
import { start } from "../src/main.ts";
import { oauthKeysFromEnv } from "../src/oauth-provider.ts";
import { migrations, service, type T } from "./service.ts";

const ORIGIN = "https://restock.test";
const META = "/.well-known/oauth-protected-resource/mcp";
const DISCOVERY = "/.well-known/openid-configuration";
const ES256 = generateKeyPairSync("ec", { namedCurve: "P-256" });
const KEYS = oauthKeysFromEnv({
  OAUTH_COOKIE_KEYS: `geheim-cookie-schluessel-${randomBytes(16).toString("hex")}`,
  OAUTH_SIGNING_JWK: JSON.stringify(ES256.privateKey.export({ format: "jwk" })),
});

type Answer = { status: number; headers: Record<string, string>; body: string; closed: boolean };

// Schickt die Bytes und liest, bis der Dienst schließt oder 800 ms nichts mehr kommt. closed: der Dienst hat die Verbindung beendet.
function raw(url: string, bytes: string | Buffer): Promise<Answer> {
  const { hostname, port } = new URL(url);
  return new Promise((done, fail) => {
    const socket = connect(Number(port), hostname);
    const chunks: Buffer[] = [];
    let closed = false;
    let timer: NodeJS.Timeout | undefined;
    const finish = () => {
      clearTimeout(timer);
      socket.destroy();
      done(parse(Buffer.concat(chunks).toString("latin1"), closed));
    };
    const idle = () => { clearTimeout(timer); timer = setTimeout(finish, 800); };
    socket.on("connect", () => { socket.write(bytes); idle(); });
    socket.on("data", (chunk: Buffer) => { chunks.push(chunk); idle(); });
    socket.on("end", () => { closed = true; finish(); });
    socket.on("close", () => { closed = true; finish(); });
    socket.on("error", (error: NodeJS.ErrnoException) => (error.code === "ECONNRESET" ? (closed = true, finish()) : fail(error)));
  });
}

// Erste Antwort im Strom: Statuszeile, Köpfe (klein), Körper nach content-length (ohne Länge: bis zum Ende).
function parse(text: string, closed: boolean): Answer {
  const split = text.indexOf("\r\n\r\n");
  if (split < 0) return { status: 0, headers: {}, body: text, closed };
  const [statusLine, ...lines] = text.slice(0, split).split("\r\n");
  const headers: Record<string, string> = {};
  for (const line of lines) {
    const colon = line.indexOf(":");
    headers[line.slice(0, colon).trim().toLowerCase()] = line.slice(colon + 1).trim();
  }
  const rest = text.slice(split + 4);
  const length = headers["content-length"];
  const body = length !== undefined ? rest.slice(0, Number(length)) : headers["transfer-encoding"] === "chunked" ? unchunk(rest) : rest;
  return { status: Number(statusLine.split(" ")[1] ?? 0), headers, body, closed };
}

// Körper in Teilstücken (transfer-encoding: chunked): Länge in Hex, Zeile, Daten, bis zur Länge 0.
function unchunk(text: string): string {
  let body = "";
  let rest = text;
  for (;;) {
    const line = rest.indexOf("\r\n");
    const size = line < 0 ? 0 : parseInt(rest.slice(0, line), 16);
    if (!size) return body;
    body += rest.slice(line + 2, line + 2 + size);
    rest = rest.slice(line + 2 + size + 2);
  }
}

const request = (method: string, path: string, host: string | null, extra: string[] = []) =>
  [`${method} ${path} HTTP/1.1`, ...(host === null ? [] : [`Host: ${host}`]), ...extra, "", ""].join("\r\n");

function refused(answer: Answer, status: number, note: string) {
  assert.equal(answer.status, status, `${note}: Status`);
  assert.equal(answer.headers["cache-control"], "no-store", `${note}: cache-control`);
  assert.equal(answer.headers.connection?.toLowerCase(), "close", `${note}: connection`);
  assert.equal(answer.body, "", `${note}: Körper`);
}

// Ein Dienst mit Aussteller (Schlüssel und öffentliche Adresse) und einer gezählten Probe-Route statt /app/ping.
async function dienst(t: T) {
  let hits = 0;
  const running = await service(t, {
    oauth: { publicUrl: ORIGIN, keys: KEYS },
    extraRoutes: { "/app/ping": async () => { hits += 1; return new Response(null, { status: 204, headers: { "cache-control": "no-store" } }); } },
  });
  await running.ready;
  return { ...running, hits: () => hits, hostPort: new URL(running.url).host };
}

const BROKEN_HOSTS = ["a?b", "a/b", "a#b", "a b", "a@b", "["];

test("#314-T1/AC-1: ein Host mit / ? # Leerzeichen @ oder [ ergibt 400 mit no-store und connection: close, keine Route läuft", async (t) => {
  const { url, hits } = await dienst(t);
  for (const host of BROKEN_HOSTS) {
    refused(await raw(url, request("GET", "/app/ping", host)), 400, `GET /app/ping, Host ${host}`);
    refused(await raw(url, request("POST", "/app/ping", host, ["Content-Length: 0"])), 400, `POST /app/ping, Host ${host}`);
    refused(await raw(url, request("GET", "/oauth/auth", host)), 400, `GET /oauth/auth, Host ${host}`);
    refused(await raw(url, request("POST", "/oauth/token", host, ["Content-Length: 0"])), 400, `POST /oauth/token, Host ${host}`);
  }
  assert.equal(hits(), 0, "die Route lief trotz kaputtem Host");
});

test("#314-T2/AC-2: eine HTTP/1.1-Anfrage ohne Host ergibt 400 mit no-store", async (t) => {
  const { url, hits } = await dienst(t);
  for (const path of ["/health", "/app/ping", DISCOVERY]) {
    const answer = await raw(url, request("GET", path, null));
    assert.equal(answer.status, 400, `${path} ohne Host`);
    assert.equal(answer.headers["cache-control"], "no-store", `${path} ohne Host: cache-control`);
  }
  assert.equal(hits(), 0);
});

test("#314-T3/AC-3: gültige Hosts (Name, IPv4, [IPv6], Großbuchstaben, je mit Port) werden nicht abgewiesen", async (t) => {
  const { url } = await dienst(t);
  const port = new URL(url).port;
  for (const host of [`localhost:${port}`, `127.0.0.1:${port}`, `[::1]:${port}`, `LOCALHOST:${port}`, "restock.henemm.com", "Restock.Henemm.Com:443"]) {
    const answer = await raw(url, request("GET", "/health", host, ["Connection: close"]));
    assert.equal(answer.status, 200, `/health, Host ${host}`);
    assert.equal(JSON.parse(answer.body).status, "ok", `/health, Host ${host}: Körper`);
  }
});

test("#314-T4/AC-4: Aussteller-Wege mit kaputtem Host beantwortet die Brücke mit 400, bevor der Aussteller läuft", async (t) => {
  const { url } = await dienst(t);
  for (const path of ["/oauth/auth", DISCOVERY, "/.well-known/oauth-authorization-server", "/oauth/jwks"]) {
    refused(await raw(url, request("GET", path, "a/b")), 400, `${path}, Host a/b`);
    refused(await raw(url, request("GET", path, "a?b")), 400, `${path}, Host a?b`);
  }
});

test("#314-T5/AC-5: TRACK und kleingeschriebene Methoden ergeben 400 mit no-store, connection: close und leerem Körper", async (t) => {
  const { url, hostPort, hits } = await dienst(t);
  for (const method of ["TRACK", "post", "get", "FOO"]) {
    const answer = await raw(url, request(method, "/app/ping", hostPort, ["Content-Length: 0"]));
    refused(answer, 400, method);
  }
  assert.equal(hits(), 0);
});

test("#314-T6/AC-6: ein Kopf über der Grenze von Node ergibt 431 mit no-store", async (t) => {
  const { url, hostPort } = await dienst(t);
  const answer = await raw(url, request("GET", "/health", hostPort, [`X-Gross: ${"a".repeat(32 * 1024)}`]));
  assert.equal(answer.status, 431);
  assert.equal(answer.headers["cache-control"], "no-store");
  assert.equal(answer.headers.connection?.toLowerCase(), "close");
});

test("#314-T7/AC-7: CONNECT ergibt 501 mit no-store, danach schließt der Dienst", async (t) => {
  const { url, hostPort } = await dienst(t);
  const answer = await raw(url, request("CONNECT", "anderswo.example:443", "anderswo.example:443"));
  assert.equal(answer.status, 501);
  assert.equal(answer.headers["cache-control"], "no-store");
  assert.equal(answer.closed, true, "Verbindung bleibt offen");
  // Danach läuft der Dienst weiter.
  assert.equal((await raw(url, request("GET", "/health", hostPort, ["Connection: close"]))).status, 200);
});

test("#314-T8/AC-8: ein Abbruch mitten im Kopf bringt den Dienst nicht zu Fall", async (t) => {
  const { url, hostPort } = await dienst(t);
  const { hostname, port } = new URL(url);
  for (let i = 0; i < 5; i += 1) {
    await new Promise<void>((done) => {
      const socket = connect(Number(port), hostname, () => {
        socket.write(`GET /health HTTP/1.1\r\nHost: ${hostPort}\r\nX-Halb: abc`);
        setTimeout(() => { socket.destroy(); done(); }, 50);
      });
      socket.on("error", () => done());
    });
  }
  // Ein kaputter Kopf, den der Parser ablehnt, während der Client schon weg ist.
  await new Promise<void>((done) => {
    const socket = connect(Number(port), hostname, () => { socket.end("GET /health HTTP/1.1\r\nKaputt\r\n\r\n"); socket.destroy(); done(); });
    socket.on("error", () => done());
  });
  await new Promise((done) => setTimeout(done, 200));
  assert.equal((await raw(url, request("GET", "/health", hostPort, ["Connection: close"]))).status, 200);
});

test("#314-T9/AC-9: 404, /health, Metadaten der Ressource und Discovery tragen no-store", async (t) => {
  const { url, hostPort } = await dienst(t);
  const proxied = ["Host: restock.test", "X-Forwarded-Proto: https", "Connection: close"];
  const cases: [string, string, number][] = [
    ["unbekannter Weg", request("GET", "/gibt-es-nicht", hostPort, ["Connection: close"]), 404],
    ["/health", request("GET", "/health", hostPort, ["Connection: close"]), 200],
    ["Metadaten", request("GET", META, null, proxied), 200],
    ["Discovery", request("GET", DISCOVERY, null, proxied), 200],
    ["jwks", request("GET", "/oauth/jwks", null, proxied), 200],
  ];
  for (const [note, bytes, status] of cases) {
    const answer = await raw(url, bytes);
    assert.equal(answer.status, status, `${note}: Status`);
    assert.equal(answer.headers["cache-control"], "no-store", `${note}: cache-control`);
  }
});

test("#314-T9/AC-9: vor der Migration tragen 503 von gated, /health und der Aussteller no-store", async () => {
  const probe = createServer();
  await new Promise<void>((done) => probe.listen(0, "127.0.0.1", done));
  const port = (probe.address() as { port: number }).port;
  await new Promise((done) => probe.close(done));
  const running = await start({
    databaseUrl: `postgres://postgres@127.0.0.1:${port}/postgres`, port: 0, migrationsDir: migrations,
    auth: { allowedSubs: new Set(["sub.henning"]) }, oauth: { publicUrl: ORIGIN, keys: KEYS }, retryMs: 50, maxAttempts: 40,
  });
  running.ready.catch(() => {});
  try {
    const hostPort = new URL(running.url).host;
    for (const [path, status] of [["/app/ping", 503], ["/app/device", 503], ["/health", 503], [DISCOVERY, 503]] as const) {
      const answer = await raw(running.url, request("GET", path, hostPort, ["Connection: close"]));
      assert.equal(answer.status, status, `${path}: Status`);
      assert.equal(answer.headers["cache-control"], "no-store", `${path}: cache-control`);
    }
  } finally {
    await running.close();
  }
});

test("#314-T10/AC-10: TRACE mit gültigem Host bleibt 501 mit no-store", async (t) => {
  const { url, hostPort, hits } = await dienst(t);
  for (const path of ["/app/ping", "/health", "/gibt-es-nicht"]) {
    const answer = await raw(url, request("TRACE", path, hostPort));
    assert.equal(answer.status, 501, `TRACE ${path}`);
    assert.equal(answer.headers["cache-control"], "no-store", `TRACE ${path}: cache-control`);
    assert.equal(answer.headers.connection?.toLowerCase(), "close", `TRACE ${path}: connection`);
  }
  assert.equal(hits(), 0);
});
