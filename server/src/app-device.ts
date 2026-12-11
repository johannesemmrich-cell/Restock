// Aus Loose Ends (Route /app/device in server/src/app-routes.ts @ df675ef); angepasst: eigene Prüfreihenfolge nach der Spec (Methode,
// Sitzung, X-Device, Content-Type, Größe, Form), eigene Formprüfung aus devices.ts, keine Abhängigkeit von transcripts.ts (D3).
import type pg from "pg";
import { isBlocked, resolveSession } from "./accounts.ts";
import { isDeviceId, parseDevice, putDevice } from "./devices.ts";
import type { Route } from "./main.ts";

const BODY_LIMIT = 16 * 1024;

// Every refusal is a bare status with no-store: the answer never tells which check failed.
const status = (code: number, headers: Record<string, string> = {}) =>
  new Response(null, { status: code, headers: { "cache-control": "no-store", ...headers } });

// The value behind "Bearer " (scheme in any case), null for a missing header, another scheme, empty or more than one token.
function bearer(request: Request): string | null {
  const match = /^bearer ([^\s]+)$/i.exec(request.headers.get("authorization") ?? "");
  return match ? match[1] : null;
}

function isJson(request: Request): boolean {
  const type = request.headers.get("content-type") ?? "";
  return type.split(";")[0].trim().toLowerCase() === "application/json";
}

// The body as text, counted while reading (Content-Length may lie); null once it passes the limit.
async function readLimited(request: Request): Promise<string | null> {
  if (request.body === null) return "";
  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > BODY_LIMIT) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  return Buffer.concat(chunks).toString("utf8");
}

// POST /app/device: the device's Apple token for the wake-up; a new token replaces the device's old one. Stores also without
// APNs settings. Exceptions are not caught here: dispatch in main.ts turns them into 500 without a body.
export function deviceRoute(pool: pg.Pool): Route {
  return async (request) => {
    if (request.method !== "POST") return status(405, { allow: "POST" });
    const token = bearer(request);
    const account = token === null ? null : await resolveSession(pool, token);
    if (account === null) return status(401, { "www-authenticate": "Bearer" });
    if (await isBlocked(pool, account)) return status(403);
    const device = request.headers.get("x-device");
    if (!isDeviceId(device)) return status(400);
    if (!isJson(request)) return status(415);
    const raw = await readLimited(request);
    if (raw === null) return status(413);
    let value: unknown;
    try { value = JSON.parse(raw); } catch { return status(400); }
    const doc = parseDevice(value);
    if (doc === null) return status(400);
    await putDevice(pool, account, device.toLowerCase(), doc);
    return status(204);
  };
}
