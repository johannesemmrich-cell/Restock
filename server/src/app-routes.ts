// Aus dem Healthy-Habits-Dienst (server/src/app-routes.ts @ d3888a1): bare Antworten mit no-store, strenges UTF-8; angepasst: nur
// POST /app/transcript, Sitzung vor Methode, 503 mit no-store, Inhaltstyp mit Parameterprüfung, Größe am gelesenen Körper (Issue #283).
import type pg from "pg";
import { isBlocked, resolveSession } from "./accounts.ts";
import { bearerToken } from "./auth.ts";
import type { Route } from "./main.ts";
import { putTranscript } from "./transcripts.ts";

// log gets only fixed events, never anything from a transcript.
export type AppDeps = { pool: pg.Pool; isReady: () => boolean; now: () => number; log: (event: string) => void };

const BODY_LIMIT = 256 * 1024;
// Every answer carries no-store and no body: a refusal never tells which check failed.
const status = (code: number, headers: Record<string, string> = {}) => new Response(null, { status: code, headers: { ...headers, "cache-control": "no-store" } });
const unauthorized = () => status(401, { "www-authenticate": "Bearer" });
// ignoreBOM keeps a leading BOM in the text, so JSON.parse refuses it.
const strictUtf8 = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });

// Exactly application/json (any case), as a parameter at most one charset=utf-8.
function isJson(request: Request): boolean {
  const [type, ...parameters] = (request.headers.get("content-type") ?? "").split(";").map((part) => part.trim().toLowerCase());
  return type === "application/json" && parameters.length <= 1 && parameters.every((parameter) => parameter === "charset=utf-8");
}

// The first violation is the answer: 503, session 401, blocked account 403, method 405, content type 415, size 413, content 400, else 204.
// An older or equally old transcript is no error: the service already holds a newer one, a retry would change nothing.
async function transcript(deps: AppDeps, request: Request): Promise<Response> {
  if (!deps.isReady()) return status(503);
  const token = bearerToken(request);
  const account = token === null ? null : await resolveSession(deps.pool, token);
  if (account === null) return unauthorized();
  if (await isBlocked(deps.pool, account)) return status(403);
  if (request.method !== "POST") return status(405, { allow: "POST" });
  if (!isJson(request)) return status(415);
  const raw = await request.arrayBuffer();
  if (raw.byteLength > BODY_LIMIT) return status(413);
  let doc: unknown;
  try {
    doc = JSON.parse(strictUtf8.decode(raw));
  } catch {
    return status(400);
  }
  try {
    return status((await putTranscript(deps.pool, account, doc, deps.now())) === "invalid" ? 400 : 204);
  } catch (error) {
    // The account vanished between session and write (foreign key): its session is gone as well.
    if ((error as { code?: unknown }).code === "23503") return unauthorized();
    throw error;
  }
}

// Any exception (also a CHECK of the database: checker and database disagree) is the service's fault: 500 and one line without data.
export function transcriptRoute(deps: AppDeps): Route {
  return async (request) => {
    try {
      return await transcript(deps, request);
    } catch {
      deps.log("transcript failed");
      return status(500);
    }
  };
}
