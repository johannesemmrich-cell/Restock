// Aus dem Healthy-Habits-Dienst (server/src/main.ts @ d3888a1, dort aus loose-ends @ 24a6da6) gekürzt auf das Gerüst: Pool, Migration
// mit Wiederholung, Brücke node:http ↔ Request, /health, die Probe-Route /app/ping, 404/500, Fehlerfenster, Herunterfahren.
// D2 (#282): dazu die Auth-Wege (Apple-Anmeldung, Abmelden, Löschen) nach auth.ts @ d3888a1 und die Tür (ALLOWED_APPLE_SUBS, Pflicht).
// Ohne OAuth, MCP und fachliche App-Routen (D3–D6); PUBLIC_URL ist Pflicht ohne Vorgabewert. Der Dienst kennt keinen Testmodus-Schalter.
// D7 (#287): dazu /app/device (Gerätetoken) und der Waker (deps.waker) aus APNS_*; ohne sie ist der Waker ein No-op.
import http, { type IncomingMessage, type ServerResponse } from "node:http";
import type { AddressInfo } from "node:net";
import { join } from "node:path";
import { Readable } from "node:stream";
import { pipeline } from "node:stream/promises";
import { setTimeout as sleep } from "node:timers/promises";
import type { ReadableStream as NodeReadableStream } from "node:stream/web";
import pg from "pg";
import { allowedSubsFromEnv, resolveSession } from "./accounts.ts";
import { transcriptRoute } from "./app-routes.ts";
import { type ApnsConfig, apnsConfigFromEnv, createWaker, type Waker } from "./apns.ts";
import { deviceRoute } from "./app-device.ts";
import { type AppleConfig, type KeyLookup, loadAppleConfig } from "./apple.ts";
import { createJwks } from "./apple-jwks.ts";
import { authRoutes, type AuthDeps } from "./auth.ts";
import { publicUrlFromEnv } from "./config.ts";
import { ErrorWindow, healthHandler } from "./health.ts";
import { migrate } from "./migrate.ts";

export type Route = (request: Request) => Promise<Response>;
export type StartOptions = {
  databaseUrl: string; port: number; host?: string; migrationsDir: string; retryMs?: number; maxAttempts?: number;
  now?: () => number; applicationName?: string; extraRoutes?: Record<string, Route>;
  // The door is mandatory: the list of Apple subs that may get an account. config: Apple's settings, without them /auth/apple answers 503.
  auth: { allowedSubs: ReadonlySet<string>; config?: AppleConfig; fetch?: typeof fetch };
  // APNs settings for the wake-up; without them the waker does nothing (the app fetches when opened).
  apns?: ApnsConfig;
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
// Request refuses to carry these methods.
const UNBUILDABLE = ["TRACE", "TRACK", "CONNECT"];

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

// The probe: the session first, then the method. Without a valid app session always 401 (any method); with one, 204 for GET
// and 405 for anything else. No business logic, it creates nothing.
export function pingRoute(pool: pg.Pool): Route {
  return async (request) => {
    const token = bearerToken(request);
    const account = token === null ? null : await resolveSession(pool, token);
    if (account === null) {
      return new Response(null, { status: 401, headers: { "www-authenticate": "Bearer", "cache-control": "no-store" } });
    }
    if (request.method !== "GET") return new Response(null, { status: 405, headers: { allow: "GET", "cache-control": "no-store" } });
    return new Response(null, { status: 204, headers: { "cache-control": "no-store" } });
  };
}

// waker: D6 calls waker.wake(account) when it creates an order; the routes of D7 do not wake.
export type RouteDeps = { pool: pg.Pool; isReady: () => boolean; window: ErrorWindow; auth: AuthDeps; waker: Waker };

// The route table of the running service: exactly these paths, nothing else is reachable.
export const ROUTES: Record<string, (deps: RouteDeps) => Route> = {
  "/health": ({ pool, isReady, window }) => healthHandler({ pool, isMigrated: isReady, window }),
  "/app/ping": ({ pool, isReady }) => gated(isReady, pingRoute(pool)),
  // D3 (#283): answers 503 itself (with no-store); the clock is the one of start({ now }).
  "/app/transcript": ({ pool, isReady, auth }) => transcriptRoute({ pool, isReady, now: auth.now, log: logError }),
  "/app/device": ({ pool, isReady }) => gated(isReady, deviceRoute(pool)),
  "/auth/apple": ({ auth, isReady }) => gated(isReady, authRoutes(auth)["/auth/apple"]),
  "/auth/logout": ({ auth, isReady }) => gated(isReady, authRoutes(auth)["/auth/logout"]),
  "/auth/delete": ({ auth, isReady }) => gated(isReady, authRoutes(auth)["/auth/delete"]),
};

// Listens first, so /health can answer 503 while migrate still waits for the database; ready settles with migrate.
export async function start(options: StartOptions): Promise<Running> {
  const { databaseUrl, port, host = "127.0.0.1", migrationsDir, retryMs = 2000, maxAttempts = 60 } = options;
  // The door is mandatory: refused before pool and port, the message names no value.
  if (!(options.auth?.allowedSubs instanceof Set)) throw new Error("allowedSubs");
  const pool = createPool(databaseUrl, options.applicationName);
  const window = new ErrorWindow(options.now ?? Date.now);
  let migrated = false;
  const now = options.now ?? Date.now;
  const { config, allowedSubs } = options.auth;
  const keys: KeyLookup | undefined = config === undefined ? undefined : createJwks({ fetch: options.auth.fetch ?? globalThis.fetch, now }).keys;
  const auth: AuthDeps = { pool, config, keys, fetch: options.auth.fetch ?? globalThis.fetch, now, log: logError, allowedSubs };
  const waker = createWaker({ config: options.apns, pool, now, log: logError });
  const deps: RouteDeps = { pool, isReady: () => migrated, window, auth, waker };
  const table: Record<string, Route> = Object.fromEntries(Object.entries(ROUTES).map(([path, make]) => [path, make(deps)]));
  // extraRoutes (tests) may replace the auth and ping routes, never /health.
  const routes: Record<string, Route> = { ...table, ...options.extraRoutes, "/health": table["/health"] };
  const server = http.createServer((req, res) => void bridge(req, res, (request) => dispatch(routes, window, request)));
  try {
    await new Promise<void>((done, fail) => { server.once("error", fail); server.listen(port, host, done); });
  } catch (error) {
    await pool.end();
    throw error;
  }
  log("listening");
  const stop = new AbortController();
  const ready = migrateWithRetry(pool, migrationsDir, retryMs, maxAttempts, stop.signal)
    .then(() => { migrated = true; log("migrated"); });
  ready.catch(() => {});
  let closing: Promise<void> | undefined;
  const close = () => (closing ??= shutdown(server, pool, stop));
  return { url: `http://${host}:${(server.address() as AddressInfo).port}`, ready, close };
}

// Server first (open keep-alive connections are cut), then the pool; never throws.
async function shutdown(server: http.Server, pool: pg.Pool, stop: AbortController) {
  stop.abort();
  const closed = new Promise<void>((done) => server.close(() => done()));
  server.closeAllConnections();
  await closed;
  await pool.end().catch(() => logError("pool end failed"));
}

// The door's list and Apple's settings, read before pool and port. An invalid or missing value ends the process with exit 1 and the
// message names only the variable. No Apple settings at all is allowed (then /auth/apple answers 503), half of them is not.
const APPLE_VARS = ["APPLE_TEAM_ID", "APPLE_KEY_ID", "APPLE_CLIENT_IDS", "APPLE_PRIVATE_KEY", "APPLE_TOKEN_KEY", "APPLE_WEB_CLIENT_ID"];
export function appleConfigFromEnv(env: NodeJS.ProcessEnv): AppleConfig | undefined {
  if (APPLE_VARS.every((name) => !env[name]?.trim())) return undefined;
  return loadAppleConfig(env);
}
function authFromEnvOrExit(): { allowedSubs: ReadonlySet<string>; config?: AppleConfig } {
  let allowedSubs: ReadonlySet<string>;
  try {
    allowedSubs = allowedSubsFromEnv(process.env);
  } catch {
    logError("allowed subs missing or invalid: ALLOWED_APPLE_SUBS");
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
  try {
    publicUrlFromEnv(process.env);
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
  const apns = apnsFromEnvOrExit();
  const running = await start({
    auth: { allowedSubs, config }, apns,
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
