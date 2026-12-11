// Aus Loose Ends (Routen /app/orders/claim und /app/orders/result in server/src/app-routes.ts @ df675ef); angepasst (#286, D6): Prüfreihenfolge
// nach der Spec (503, Methode, Sitzung, X-Device, Inhaltstyp, Größe, Form), 503 und 500 mit no-store, die Uhr als Argument, Dokument ohne Umschlag.
import { isBlocked, resolveSession } from "./accounts.ts";
import type { AppDeps } from "./app-routes.ts";
import { bearerToken } from "./auth.ts";
import { isDeviceId } from "./devices.ts";
import type { Route } from "./main.ts";
import { claimOrder, putResult } from "./orders.ts";

const BODY_LIMIT = 65536;
// Every answer carries no-store; a refusal has no body and never tells which check failed.
const status = (code: number, headers: Record<string, string> = {}) => new Response(null, { status: code, headers: { ...headers, "cache-control": "no-store" } });
// ignoreBOM keeps a leading BOM in the text, so JSON.parse refuses it.
const strictUtf8 = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });

// Exactly application/json (any case), as a parameter at most one charset=utf-8.
function isJson(request: Request): boolean {
  const [type, ...parameters] = (request.headers.get("content-type") ?? "").split(";").map((part) => part.trim().toLowerCase());
  return type === "application/json" && parameters.length <= 1 && parameters.every((parameter) => parameter === "charset=utf-8");
}

// Keys sorted at every level, as the contract's examples: jsonb gives them back in its own order.
function sorted(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(sorted);
  if (typeof value !== "object" || value === null) return value;
  return Object.fromEntries(Object.entries(value).sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)).map(([key, inner]) => [key, sorted(inner)]));
}

// The checks both ways share, the first violation is the answer: 503, method 405, session 401, blocked account 403, X-Device 400.
async function caller(deps: AppDeps, request: Request): Promise<Response | { account: string; device: string }> {
  if (!deps.isReady()) return status(503);
  if (request.method !== "POST") return status(405, { allow: "POST" });
  const token = bearerToken(request);
  const account = token === null ? null : await resolveSession(deps.pool, token);
  if (account === null) return status(401, { "www-authenticate": "Bearer" });
  if (await isBlocked(deps.pool, account)) return status(403);
  const device = request.headers.get("x-device");
  return isDeviceId(device) ? { account, device } : status(400);
}

// At most one order per call, the document without an envelope; the request's body is never read.
async function claim(deps: AppDeps, request: Request): Promise<Response> {
  const who = await caller(deps, request);
  if (who instanceof Response) return who;
  const doc = await claimOrder(deps.pool, who.account, who.device, deps.now());
  if (doc === undefined) return status(204);
  return new Response(JSON.stringify(sorted(doc)), { status: 200, headers: { "content-type": "application/json", "cache-control": "no-store" } });
}

// Then content type 415, size 413, content 400; stored or a repeat of the same device 204, a device that does not hold the order 409.
async function result(deps: AppDeps, request: Request): Promise<Response> {
  const who = await caller(deps, request);
  if (who instanceof Response) return who;
  if (!isJson(request)) return status(415);
  const raw = await request.arrayBuffer();
  if (raw.byteLength > BODY_LIMIT) return status(413);
  let doc: unknown;
  try {
    doc = JSON.parse(strictUtf8.decode(raw));
  } catch {
    return status(400);
  }
  const outcome = await putResult(deps.pool, who.account, who.device, doc, deps.now());
  return status(outcome === "invalid" ? 400 : outcome === "refused" ? 409 : 204);
}

// Any exception is the service's fault: 500 without a body and one line without data.
function safe(deps: AppDeps, run: (deps: AppDeps, request: Request) => Promise<Response>): Route {
  return async (request) => {
    try {
      return await run(deps, request);
    } catch {
      deps.log("orders failed");
      return status(500);
    }
  };
}

export const claimRoute = (deps: AppDeps): Route => safe(deps, claim);
export const resultRoute = (deps: AppDeps): Route => safe(deps, result);
