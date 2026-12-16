// Aus dem Healthy-Habits-Dienst (server/src/main.ts @ d3888a1, dort aus loose-ends @ 24a6da6) gekürzt auf das Gerüst: Pool, Migration
// mit Wiederholung, Brücke node:http ↔ Request, /health, die Probe-Route /app/ping, 404/500, Fehlerfenster, Herunterfahren.
// D2 (#282): dazu die Auth-Wege (Apple-Anmeldung, Abmelden, Löschen) nach auth.ts @ d3888a1 und die Tür (ALLOWED_APPLE_SUBS, Pflicht).
// D4 (#284): dazu der OAuth-Aussteller (Wege vor bridge(), mountIssuer, interactionFor, returnFor nach main.ts @ d3888a1), die Tür /mcp
// (bearerGate, MCP-Handler ohne Werkzeuge) und die Metadaten der Ressource; statt doors() der Vorlage zwei Einträge in ROUTES.
// Ohne MCP-Werkzeuge und fachliche App-Routen (D3, D5, D6); PUBLIC_URL ist Pflicht ohne Vorgabewert. Der Dienst kennt keinen Testmodus-Schalter.
// D7 (#287): dazu /app/device (Gerätetoken) und der Waker (deps.waker) aus APNS_*; ohne sie ist der Waker ein No-op.
// D6 (#286): dazu /app/orders/claim und /app/orders/result (Aufträge abholen, Ergebnis melden); der Waker entsteht vor dem MCP-Handler,
// der ihn beim Anlegen eines Auftrags ruft.
import type { EventEmitter } from "node:events";
import http, { type IncomingMessage, type ServerResponse } from "node:http";
import type { AddressInfo, Socket } from "node:net";
import { join } from "node:path";
import { Readable } from "node:stream";
import { pipeline } from "node:stream/promises";
import { setTimeout as sleep } from "node:timers/promises";
import type { ReadableStream as NodeReadableStream } from "node:stream/web";
import pg from "pg";
import type { AuthInfo, McpHttpHandler, OAuthTokenVerifier } from "@modelcontextprotocol/server";
import { type Door, doorFromEnv, isBlocked, isDoor, resolveSession } from "./accounts.ts";
import { transcriptRoute } from "./app-routes.ts";
import { type ApnsConfig, apnsConfigFromEnv, createWaker, type Waker } from "./apns.ts";
import { deviceRoute } from "./app-device.ts";
import { dropStaleDevices } from "./devices.ts";
import { claimRoute, resultRoute } from "./app-orders.ts";
import { type AppleConfig, type KeyLookup, loadAppleConfig } from "./apple.ts";
import { createJwks } from "./apple-jwks.ts";
import { authRoutes, type AuthDeps } from "./auth.ts";
import { publicUrlFromEnv } from "./config.ts";
import { ErrorWindow, healthHandler } from "./health.ts";
import { mcpHandler } from "./mcp.ts";
import { migrate } from "./migrate.ts";
import { appleInteraction } from "./oauth-interaction.ts";
import {
  createProvider, type Interaction, type OAuthKeys, oauthKeysFromEnv, productInteraction, providerVerifier,
} from "./oauth-provider.ts";
import { bearerGate, METADATA_PATH, metadataRoute, rejectAll as rejectVerifier } from "./oauth-resource.ts";
import { appleReturn, type ReturnHandler } from "./oauth-return.ts";

export type Route = (request: Request) => Promise<Response>;
export type StartOptions = {
  databaseUrl: string; port: number; host?: string; migrationsDir: string; retryMs?: number; maxAttempts?: number;
  now?: () => number; applicationName?: string; extraRoutes?: Record<string, Route>;
  // The door is mandatory: a list of Apple subs, or open with a cap on new accounts (#299). config: Apple's settings, without them /auth/apple answers 503.
  auth: { allowedSubs: Door; config?: AppleConfig; fetch?: typeof fetch };
  // The issuer and the door /mcp. publicUrl: the service's public origin (issuer, resource); keys: without them the issuer answers
  // 503 and no token is valid. verifier, interaction and appleReturn replace the product's own (tests).
  oauth?: { publicUrl?: string; keys?: OAuthKeys; fetch?: typeof fetch; verifier?: OAuthTokenVerifier; interaction?: Interaction;
    appleReturn?: ReturnHandler;
  };
  // APNs settings for the wake-up; without them the waker does nothing (the app fetches when opened).
  apns?: ApnsConfig;
  // Pause between two device sweeps (#389); only tests shorten it.
  sweepMs?: number;
};
export type Running = { url: string; ready: Promise<void>; close: () => Promise<void> };

// One line per event, ISO time first; never user data, database error text or connection data.
const log = (event: string) => console.log(`${new Date().toISOString()} ${event}`);
// Never throws: console.error can fail on a closed stderr (EPIPE), and a log line must not end the process.
const logError = (event: string) => {
  try { console.error(`${new Date().toISOString()} ${event}`); } catch {}
};
const BODY_LIMIT = 1024 * 1024;

// The error listener keeps an idle client's failure (database restart, network cut) from ending the process.
export function createPool(databaseUrl: string, applicationName = "restock"): pg.Pool {
  const pool = new pg.Pool({ connectionString: databaseUrl, application_name: applicationName });
  pool.on("error", () => logError("pool error"));
  return pool;
}

// Retries while the database is not reachable yet; gives up after maxAttempts or when stopped.
async function migrateWithRetry(pool: pg.Pool, dir: string, retryMs: number, maxAttempts: number, signal: AbortSignal) {
  for (let attempt = 1; ; attempt++) {
    try {
      await migrate(pool, dir);
      return;
    } catch {
      if (attempt >= maxAttempts || signal.aborted) throw new Error("migrate gave up");
      logError(`migrate failed, retrying (${attempt}/${maxAttempts})`);
      await sleep(retryMs, undefined, { signal });
    }
  }
}

// Device sweep (#389): once right away, then every sweepMs until stopped. Never throws; a failed run is logged and the next one
// still comes. A run cut off by the shutdown leaves no error line.
async function sweepDevices(pool: pg.Pool, signal: AbortSignal, sweepMs = 24 * 60 * 60 * 1000): Promise<void> {
  while (!signal.aborted) {
    try {
      log(`device sweep removed=${await dropStaleDevices(pool)}`);
    } catch {
      if (!signal.aborted) logError("device sweep failed");
    }
    await sleep(sweepMs, undefined, { signal }).catch(() => {});
  }
}

// Unknown path 404, an exception 500, both without a body; every answer but /health counts in the window.
async function dispatch(routes: Record<string, Route>, window: ErrorWindow, request: Request): Promise<Response> {
  const path = new URL(request.url).pathname;
  const route = Object.hasOwn(routes, path) ? routes[path] : undefined;
  let response: Response;
  try {
    response = route === undefined ? new Response(null, { status: 404 }) : await route(request);
  } catch {
    response = new Response(null, { status: 500 });
  }
  if (path !== "/health") window.record(response.status);
  return response;
}

// Counted while reading (Content-Length may lie or be absent); past the limit the rest is drained, never kept, and the
// answer is null. Draining to the end lets the 413 arrive: closing on unread data would reset the connection first.
function buffered(req: IncomingMessage): Promise<Buffer | null> {
  return new Promise((done, fail) => {
    let chunks: Buffer[] | null = [];
    let size = 0;
    req.on("data", (chunk: Buffer) => {
      size += chunk.length;
      if (size > BODY_LIMIT) chunks = null;
      else chunks?.push(chunk);
    });
    req.once("end", () => done(chunks === null ? null : Buffer.concat(chunks)));
    req.once("error", fail);
  });
}

// The bridge's own answers: bare, never cached.
const bare = (res: ServerResponse, status: number, headers: Record<string, string> = {}) =>
  void res.writeHead(status, { ...headers, "cache-control": "no-store" }).end();
// Request refuses to carry this method; TRACK and CONNECT never get here (the parser and the connect event answer them).
const UNBUILDABLE = ["TRACE"];

// null for a request Request cannot express (broken Host, a request line that gives no usable URL).
function buildRequest(req: IncomingMessage, method: string, raw: Buffer | undefined): Request | null {
  try {
    const headers = new Headers();
    for (let i = 0; i < req.rawHeaders.length; i += 2) headers.append(req.rawHeaders[i], req.rawHeaders[i + 1]);
    const body = raw === undefined ? undefined : new Uint8Array(raw);
    return new Request(`http://${req.headers.host ?? "localhost"}${req.url ?? "/"}`, { method, headers, body });
  } catch {
    return null;
  }
}

// node:http in, Request and Response through the route, node:http out; the body is streamed. Before any route: 501 for a
// method Request cannot carry, 413 past the body limit, 400 for a request that cannot be built; all with no-store.
async function bridge(req: IncomingMessage, res: ServerResponse, handle: Route): Promise<void> {
  try {
    const method = req.method ?? "GET";
    if (UNBUILDABLE.includes(method.toUpperCase())) return bare(res, 501, { connection: "close" });
    const raw = method === "GET" || method === "HEAD" ? undefined : await buffered(req);
    if (raw === null) return bare(res, 413, { connection: "close" });
    const request = buildRequest(req, method, raw);
    if (request === null) return bare(res, 400);
    const response = await handle(request);
    res.writeHead(response.status, [...response.headers].flat());
    if (response.body === null) res.end();
    else await pipeline(Readable.fromWeb(response.body as NodeReadableStream), res);
  } catch {
    if (!res.headersSent) bare(res, 500);
    else res.destroy();
  }
}

// 503 without a body until migrate is done: the route needs the database.
export function gated(isReady: () => boolean, route: Route): Route {
  return async (request) => (isReady() ? route(request) : new Response(null, { status: 503 }));
}

// The value behind "Bearer " (scheme in any case), null for a missing header, another scheme, empty or more than one token.
export function bearerToken(request: Request): string | null {
  const match = /^bearer ([^\s]+)$/i.exec(request.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

// The probe: the session first, then the method. Without a valid app session always 401 (any method), a blocked account 403; else 204 for GET
// and 405 for anything else. No business logic, it creates nothing.
export function pingRoute(pool: pg.Pool): Route {
  return async (request) => {
    const token = bearerToken(request);
    const account = token === null ? null : await resolveSession(pool, token);
    if (account === null) {
      return new Response(null, { status: 401, headers: { "www-authenticate": "Bearer", "cache-control": "no-store" } });
    }
    if (await isBlocked(pool, account)) return new Response(null, { status: 403, headers: { "cache-control": "no-store" } });
    if (request.method !== "GET") return new Response(null, { status: 405, headers: { allow: "GET", "cache-control": "no-store" } });
    return new Response(null, { status: 204, headers: { "cache-control": "no-store" } });
  };
}

// Checks a request's token: a Response is a finished refusal, an AuthInfo (account in extra.account) lets the request through.
export type Authenticate = (request: Request) => Promise<AuthInfo | Response>;

// Without a public address (and so without an issuer) nothing is valid: every method answers 401.
export const rejectAll: Authenticate = async () =>
  new Response(null, { status: 401, headers: { "www-authenticate": "Bearer", "cache-control": "no-store" } });

// /mcp behind the check; the handler gets the account only from the checked token.
export function mcpRoute(handler: Pick<McpHttpHandler, "fetch">, authenticate: Authenticate): Route {
  return async (request) => {
    const checked = await authenticate(request);
    return checked instanceof Response ? checked : handler.fetch(request, { authInfo: checked });
  };
}

const notFound: Route = async () => new Response(null, { status: 404 });

// D4 adds publicUrl, authenticate and mcp; later steps only add fields, none is removed.
// waker: D6 calls waker.wake(account) when it creates an order; the routes of D7 do not wake.
export type RouteDeps = {
  pool: pg.Pool; isReady: () => boolean; window: ErrorWindow; auth: AuthDeps;
  publicUrl?: string; authenticate: Authenticate; mcp: Pick<McpHttpHandler, "fetch">; waker: Waker;
};

// The route table of the running service: exactly these paths, nothing else is reachable through dispatch. The issuer's
// paths (/oauth/*, the two discovery documents) branch off before bridge() and are not listed here.
export const ROUTES: Record<string, (deps: RouteDeps) => Route> = {
  "/mcp": ({ mcp, authenticate, isReady }) => gated(isReady, mcpRoute(mcp, authenticate)),
  // Needs no database, so it is not gated; without a public address there is no resource to describe.
  [METADATA_PATH]: ({ publicUrl }) => (publicUrl === undefined ? notFound : metadataRoute(publicUrl)),
  "/health": ({ pool, isReady, window }) => healthHandler({ pool, isMigrated: isReady, window }),
  "/app/ping": ({ pool, isReady }) => gated(isReady, pingRoute(pool)),
  // D3 (#283): answers 503 itself (with no-store); the clock is the one of start({ now }).
  "/app/transcript": ({ pool, isReady, auth }) => transcriptRoute({ pool, isReady, now: auth.now, log: logError }),
  "/app/device": ({ pool, isReady }) => gated(isReady, deviceRoute(pool)),
  // D6 (#286): both answer 503 themselves (with no-store); the clock is the one of start({ now }).
  "/app/orders/claim": ({ pool, isReady, auth }) => claimRoute({ pool, isReady, now: auth.now, log: logError }),
  "/app/orders/result": ({ pool, isReady, auth }) => resultRoute({ pool, isReady, now: auth.now, log: logError }),
  "/auth/apple": ({ auth, isReady }) => gated(isReady, authRoutes(auth)["/auth/apple"]),
  "/auth/logout": ({ auth, isReady }) => gated(isReady, authRoutes(auth)["/auth/logout"]),
  "/auth/delete": ({ auth, isReady }) => gated(isReady, authRoutes(auth)["/auth/delete"]),
};

// Listens first, so /health can answer 503 while migrate still waits for the database; ready settles with migrate.
export async function start(options: StartOptions): Promise<Running> {
  const { databaseUrl, port, host = "127.0.0.1", migrationsDir, retryMs = 2000, maxAttempts = 60 } = options;
  // The door is mandatory: refused before pool and port, the message names no value.
  if (!isDoor(options.auth?.allowedSubs)) throw new Error("allowedSubs");
  // OAuth keys without a public address would make the issuer guess its own origin: refused before pool and port.
  if (options.oauth?.keys !== undefined && options.oauth.publicUrl === undefined) throw new Error("PUBLIC_URL");
  const pool = createPool(databaseUrl, options.applicationName);
  const window = new ErrorWindow(options.now ?? Date.now);
  const now = options.now ?? Date.now;
  const waker = createWaker({ config: options.apns, pool, now, log: logError });
  const mcp = mcpHandler(pool, now, logError, waker);
  let migrated = false;
  const isReady = () => migrated;
  const { config, allowedSubs } = options.auth;
  // One lazy JWKS instance per start, only with a config; shared by the auth routes and the issuer's interaction.
  const keys: KeyLookup | undefined = config === undefined ? undefined : createJwks({ fetch: options.auth.fetch ?? globalThis.fetch, now }).keys;
  const auth: AuthDeps = { pool, config, keys, fetch: options.auth.fetch ?? globalThis.fetch, now, log: logError, allowedSubs };
  const { publicUrl } = options.oauth ?? {};
  const issuer = mountIssuer(options, pool, isReady, window, keys);
  const verifier = options.oauth?.verifier ?? (issuer.provider && publicUrl ? providerVerifier(issuer.provider, publicUrl, pool) : rejectVerifier);
  const authenticate = publicUrl === undefined ? rejectAll : bearerGate(publicUrl, verifier);
  const deps: RouteDeps = { pool, isReady, window, auth, publicUrl, authenticate, mcp, waker };
  const table: Record<string, Route> = Object.fromEntries(Object.entries(ROUTES).map(([path, make]) => [path, make(deps)]));
  // extraRoutes (tests) may replace the auth and ping routes, never /health, /mcp or the resource metadata.
  const routes: Record<string, Route> = {
    ...table, ...options.extraRoutes, "/health": table["/health"], "/mcp": table["/mcp"], [METADATA_PATH]: table[METADATA_PATH],
  };
  const server = harden(http.createServer({ requireHostHeader: false },
    frontDoor(issuer.handle, (request) => dispatch(routes, window, request))));
  try {
    await new Promise<void>((done, fail) => { server.once("error", fail); server.listen(port, host, done); });
  } catch (error) {
    await pool.end();
    throw error;
  }
  log("listening");
  const stop = new AbortController();
  let sweeping = Promise.resolve();
  const ready = migrateWithRetry(pool, migrationsDir, retryMs, maxAttempts, stop.signal)
    .then(() => { migrated = true; log("migrated"); sweeping = sweepDevices(pool, stop.signal, options.sweepMs); });
  ready.catch(() => {});
  let closing: Promise<void> | undefined;
  const close = () => (closing ??= shutdown(server, pool, mcp.close, stop, sweeping));
  return { url: `http://${host}:${(server.address() as AddressInfo).port}`, ready, close };
}

// Server first (open keep-alive connections are cut), then a device sweep still running, then the pool; never throws.
async function shutdown(
  server: http.Server, pool: pg.Pool, closeMcp: () => Promise<void>, stop: AbortController, sweeping: Promise<void>,
) {
  stop.abort();
  const closed = new Promise<void>((done) => server.close(() => done()));
  server.closeAllConnections();
  await closed;
  await sweeping;
  await pool.end().catch(() => logError("pool end failed"));
  await closeMcp().catch(() => logError("mcp close failed"));
}

const DISCOVERY = new Set(["/.well-known/oauth-authorization-server", "/.well-known/openid-configuration"]);
type NodeHandler = (req: IncomingMessage, res: ServerResponse) => void;
const unavailable: NodeHandler = (_req, res) => void res.writeHead(503).end();

// A Host the URL cannot be built from safely: reg-name or IPv4 or [IPv6], optional port, at most 255 characters.
const HOST = /^(?:(?:[a-z0-9\-._~!$&'()*+,;=]|%[0-9a-f]{2})+|\[[0-9a-f:.]+\])(?::[0-9]{1,5})?$/i;
const validHost = (host: string | undefined) => host !== undefined && host.length <= 255 && HOST.test(host);

// Every answer defaults to no-store (own writeHead and ctx.set values override it). A missing or broken Host is refused
// before any route and before the issuer, which builds its URLs from the Host.
function frontDoor(issuer: NodeHandler, handle: Route): NodeHandler {
  return (req, res) => {
    res.setHeader("cache-control", "no-store");
    if (!validHost(req.headers.host)) return bare(res, 400, { connection: "close" });
    if (isIssuerPath(req.url)) return issuer(req, res);
    void bridge(req, res, handle);
  };
}

// The parser's own answers, written raw to the socket: no-store, close, no body.
const rawAnswer = (status: number) =>
  `HTTP/1.1 ${status} ${http.STATUS_CODES[status]}\r\ncache-control: no-store\r\nconnection: close\r\ncontent-length: 0\r\n\r\n`;

// 431 for a header past Node's limit, 408 for a request timeout, else 400; a reset or no longer writable socket is only destroyed.
function onClientError(error: NodeJS.ErrnoException, socket: Socket): void {
  if (error.code === "ECONNRESET" || !socket.writable) return void socket.destroy();
  const status = error.code === "HPE_HEADER_OVERFLOW" ? 431 : error.code === "ERR_HTTP_REQUEST_TIMEOUT" ? 408 : 400;
  socket.end(rawAnswer(status));
}

// Answers of Node's parser (clientError) and CONNECT (501) with no-store; the socket is closed after the answer.
function harden(server: http.Server): http.Server {
  server.on("clientError", onClientError);
  server.on("connect", (_req: IncomingMessage, socket: Socket) => {
    socket.on("error", () => socket.destroy());
    socket.end(rawAnswer(501));
  });
  return server;
}

// The issuer's paths: everything under /oauth/ and the two discovery documents.
function isIssuerPath(url: string | undefined): boolean {
  const path = URL.parse(url ?? "/", "http://localhost")?.pathname ?? "/";
  return path.startsWith("/oauth/") || DISCOVERY.has(path);
}

// A handed-in interaction wins (tests); with an Apple web client id the login goes to Apple; else the fixed 501.
function interactionFor(options: StartOptions, pool: pg.Pool, now: () => Date, keys: KeyLookup | undefined): Interaction {
  const { publicUrl = "", interaction } = options.oauth ?? {};
  const { config } = options.auth;
  if (interaction !== undefined) return interaction;
  if (config?.webClientId === undefined || keys === undefined) return productInteraction;
  return appleInteraction({ pool, config, publicUrl, now, fallback: productInteraction, keys, log: logError, consent: { publicUrl, log: logError } });
}

// Apple's way back, under exactly the conditions of appleInteraction; a handed-in one wins (tests). The door is the same
// as for the app's sign-in.
function returnFor(options: StartOptions, pool: pg.Pool, now: () => Date, keys: KeyLookup | undefined): ReturnHandler | undefined {
  const { publicUrl = "", interaction, appleReturn: handedIn } = options.oauth ?? {};
  const { config, allowedSubs } = options.auth;
  if (handedIn !== undefined) return handedIn;
  if (interaction !== undefined || config?.webClientId === undefined || keys === undefined) return undefined;
  const fetch = options.auth.fetch ?? globalThis.fetch;
  return appleReturn({ pool, config, publicUrl, now, fetch, keys, log: logError, allowedSubs });
}

// The issuer gets the raw request (it reads the body itself); 503 without a body before migrate or without keys.
// Its answers count in the error window, except the product interaction's deliberate 501. Library errors are logged
// as fixed event names only: an error object can carry values (the FK detail names the account).
function mountIssuer(options: StartOptions, pool: pg.Pool, isReady: () => boolean, window: ErrorWindow, jwks: KeyLookup | undefined) {
  const { publicUrl, keys, fetch = globalThis.fetch } = options.oauth ?? {};
  if (keys === undefined || publicUrl === undefined) return { handle: unavailable, provider: undefined };
  const clock = options.now ?? Date.now;
  const now = () => new Date(clock());
  const interaction = interactionFor(options, pool, now, jwks);
  const returnHandler = returnFor(options, pool, now, jwks);
  const provider = createProvider({ publicUrl, pool, now, fetch, keys, interaction, appleReturn: returnHandler });
  provider.on("server_error", () => logError("oauth server error"));
  // Koa's own "error" event (missing from the provider's types); a listener replaces Koa's default console output.
  (provider as unknown as EventEmitter).on("error", () => logError("oauth error"));
  const callback = provider.callback();
  const handle: NodeHandler = (req, res) => {
    if (!isReady()) return unavailable(req, res);
    res.once("finish", () => { if (res.statusCode !== 501) window.record(res.statusCode); });
    void callback(req, res);
  };
  return { handle, provider };
}

// The door and Apple's settings, read before pool and port. An invalid or missing value ends the process with exit 1 and the
// message names only the variable. No Apple settings at all is allowed (then /auth/apple answers 503), half of them is not.
const APPLE_VARS = ["APPLE_TEAM_ID", "APPLE_KEY_ID", "APPLE_CLIENT_IDS", "APPLE_PRIVATE_KEY", "APPLE_TOKEN_KEY", "APPLE_WEB_CLIENT_ID"];
export function appleConfigFromEnv(env: NodeJS.ProcessEnv): AppleConfig | undefined {
  if (APPLE_VARS.every((name) => !env[name]?.trim())) return undefined;
  return loadAppleConfig(env);
}
function authFromEnvOrExit(): { allowedSubs: Door; config?: AppleConfig } {
  let allowedSubs: Door;
  try {
    allowedSubs = doorFromEnv(process.env);
  } catch (error) {
    logError(`door invalid: ${(error as Error).message}`);
    process.exit(1);
  }
  try {
    return { allowedSubs, config: appleConfigFromEnv(process.env) };
  } catch (error) {
    logError(`apple config invalid: ${(error as Error).message}`);
    process.exit(1);
  }
}

// APNs settings, read before pool and port: none is allowed (no wake-up), half of them or an unreadable key ends the process
// with exit 1, the message names only the variable.
function apnsFromEnvOrExit(): ApnsConfig | undefined {
  try {
    return apnsConfigFromEnv(process.env);
  } catch (error) {
    logError(`apns config invalid: ${(error as Error).message}`);
    process.exit(1);
  }
}

// The process: PUBLIC_URL and DATABASE_URL before pool and port, one shutdown on SIGTERM or SIGINT, exit 1 when migrate gives up.
// An invalid setting ends the process with exit 1, the message names only the variable, never its value.
async function main(): Promise<void> {
  let publicUrl: string;
  try {
    publicUrl = publicUrlFromEnv(process.env);
  } catch {
    logError("public url missing or invalid: PUBLIC_URL");
    process.exit(1);
  }
  const databaseUrl = process.env.DATABASE_URL;
  if (databaseUrl === undefined || databaseUrl === "") {
    logError("DATABASE_URL missing");
    process.exit(1);
  }
  const { config, allowedSubs } = authFromEnvOrExit();
  // Both OAuth keys or none: one alone or an invalid value ends the process, the message is only the variable's name.
  let keys: OAuthKeys | undefined;
  try {
    keys = oauthKeysFromEnv(process.env);
  } catch (error) {
    logError(`oauth config invalid: ${(error as Error).message}`);
    process.exit(1);
  }
  const apns = apnsFromEnvOrExit();
  const running = await start({
    auth: { allowedSubs, config }, oauth: { publicUrl, keys }, apns,
    databaseUrl, port: Number(process.env.PORT ?? 8080), host: process.env.HOST ?? "127.0.0.1",
    migrationsDir: join(import.meta.dirname, "../migrations"),
  });
  let stopping = false;
  const stop = async (code: number) => {
    if (stopping) return;
    stopping = true;
    log("shutting down");
    await running.close();
    log("stopped");
    process.exit(code);
  };
  process.on("SIGTERM", () => void stop(0));
  process.on("SIGINT", () => void stop(0));
  running.ready.catch(() => { logError("migrate gave up"); void stop(1); });
}

if (import.meta.main) await main();
