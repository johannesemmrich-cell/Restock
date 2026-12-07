// Aus Loose Ends (server/src/apns.ts @ df675ef); angepasst: Nutzlast-Schlüssel restock, Drossel in der Datenbank (claimWake) statt im
// Speicher, Versand als { origin, path, headers, body } (http2Send), ohne Konfiguration ein No-op, Fehler nennen nur den Variablennamen.
import { createPrivateKey, sign, type KeyObject } from "node:crypto";
import http2, { type IncomingHttpHeaders } from "node:http2";
import type pg from "pg";
import { claimWake, type DeviceDoc, type DeviceRow, dropToken, type Environment, listDevices } from "./devices.ts";

export type ApnsConfig = { teamId: string; keyId: string; privateKey: KeyObject; topic: string };
export type ApnsRequest = { origin: string; path: string; headers: Record<string, string>; body: string };
export type ApnsResponse = { status: number; body: string; apnsId?: string; uniqueId?: string };
export type Waker = { wake(account: string): Promise<void> };
type Origins = Record<Environment, string>;
type Schedule = (run: () => void | Promise<void>, delayMs: number) => { cancel(): void };

const NAMES = ["APNS_TEAM_ID", "APNS_KEY_ID", "APNS_PRIVATE_KEY", "APNS_TOPIC"] as const;
const ORIGINS: Origins = { sandbox: "https://api.sandbox.push.apple.com", production: "https://api.push.apple.com" };
const BODY = JSON.stringify({ aps: { "content-available": 1 }, restock: { v: 1 } });
const MIN = 60_000;
const RENEW_AFTER = 50 * MIN;
const MIN_AGE = 20 * MIN;
const TIMEOUT_MS = 5000;
// At most one wake-up per device in this window (Lehre #960): iOS throttles silent pushes sent more often.
export const MIN_GAP_MS = 15 * MIN;
// Apple's reasons that mean the token is no good for this app; everything else keeps the row.
const DROP = new Set(["410 Unregistered", "400 BadDeviceToken", "400 DeviceTokenNotForTopic"]);
const UUID = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

// An error that carries only the variable's name: its stack holds no frames, so no fragment of a value can show up there.
function invalid(variable: string): Error {
  const error = new Error(variable);
  error.stack = `Error: ${variable}`;
  return error;
}

// None set → undefined (no wake-up); some or a key that is no readable EC P-256 key → an error naming only the variable.
export function apnsConfigFromEnv(env: NodeJS.ProcessEnv): ApnsConfig | undefined {
  const values = NAMES.map((name) => env[name]?.trim() ?? "");
  if (values.every((value) => value === "")) return undefined;
  NAMES.forEach((name, i) => { if (values[i] === "") throw invalid(name); });
  const [teamId, keyId, pem, topic] = values;
  let privateKey: KeyObject;
  try {
    privateKey = createPrivateKey(pem.replace(/\\n/g, "\n"));
  } catch {
    throw invalid("APNS_PRIVATE_KEY");
  }
  if (privateKey.asymmetricKeyType !== "ec" || privateKey.asymmetricKeyDetails?.namedCurve !== "prime256v1") throw invalid("APNS_PRIVATE_KEY");
  return { teamId, keyId, privateKey, topic };
}

const segment = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");

function providerJwt(config: ApnsConfig, now: number): string {
  if (!Number.isFinite(now)) throw new Error("clock is not a number");
  const data = `${segment({ alg: "ES256", kid: config.keyId })}.${segment({ iss: config.teamId, iat: Math.floor(now / 1000) })}`;
  return `${data}.${sign("sha256", Buffer.from(data), { key: config.privateKey, dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
}

// Apple's ids only as one canonical UUID string each; anything else is left out and never logged.
export function apnsIds(headers: IncomingHttpHeaders): { apnsId?: string; uniqueId?: string } {
  const valid = (value: unknown) => (typeof value === "string" && UUID.test(value) ? value : undefined);
  const [apnsId, uniqueId] = [valid(headers["apns-id"]), valid(headers["apns-unique-id"])];
  return { ...(apnsId ? { apnsId } : {}), ...(uniqueId ? { uniqueId } : {}) };
}

// One HTTP/2 session per call, closed in finally; a session error, a closed stream or the time limit rejects.
export async function http2Send(request: ApnsRequest, timeoutMs = TIMEOUT_MS): Promise<ApnsResponse> {
  const session = http2.connect(request.origin);
  let timer: NodeJS.Timeout | undefined;
  try {
    return await new Promise<ApnsResponse>((resolve, reject) => {
      timer = setTimeout(() => reject(new Error("apns timeout")), timeoutMs);
      session.on("error", reject);
      const stream = session.request({ ...request.headers, ":method": "POST", ":path": request.path });
      const chunks: Buffer[] = [];
      let status = 0;
      let ids: ReturnType<typeof apnsIds> = {};
      stream.on("response", (headers) => { status = Number(headers[":status"]); ids = apnsIds(headers); });
      stream.on("data", (chunk: Buffer) => chunks.push(chunk));
      // Without a response header (status 0) the stream ended unanswered, which the close handler rejects.
      stream.on("end", () => { if (status) resolve({ status, body: Buffer.concat(chunks).toString("utf8"), ...ids }); });
      stream.on("error", reject);
      stream.on("close", () => reject(new Error("apns stream closed")));
      stream.end(request.body);
    });
  } finally {
    clearTimeout(timer);
    session.destroy();
  }
}

// " STATUS ENV[ id=…][ unique=…]", the end of every outcome line; the ids are checked again before they are written.
function describe(response: ApnsResponse, env: Environment): string {
  const ids = apnsIds({ "apns-id": response.apnsId, "apns-unique-id": response.uniqueId });
  return ` ${response.status} ${env}${ids.apnsId ? ` id=${ids.apnsId}` : ""}${ids.uniqueId ? ` unique=${ids.uniqueId}` : ""}`;
}

function reasonOf(body: string): string | undefined {
  try {
    const reason: unknown = JSON.parse(body)?.reason;
    return typeof reason === "string" ? reason : undefined;
  } catch {
    return undefined;
  }
}

export type WakerOptions = {
  config: ApnsConfig | undefined; pool: pg.Pool; send?: (request: ApnsRequest) => Promise<ApnsResponse>;
  now?: () => number; log?: (event: string) => void; origins?: Origins; minGapMs?: number; schedule?: Schedule; timeoutMs?: number;
};

// unref, so a planned later wake never keeps the process from ending.
const laterTimer: Schedule = (run, delayMs) => {
  const timer = setTimeout(() => void run(), delayMs);
  timer.unref();
  return { cancel: () => clearTimeout(timer) };
};

// wake(account) sends a silent push to every device of the account and drops dead tokens; it never throws. Per device at most one
// push per minGapMs, granted by the database (claimWake), so it holds across instances and restarts; a wake inside the window plans
// exactly one later wake per device (in memory), which reads the device again. Without config it does nothing at all.
export function createWaker(opts: WakerOptions): Waker {
  const { config, pool, now = Date.now, origins = ORIGINS, minGapMs = MIN_GAP_MS, schedule = laterTimer } = opts;
  const timeoutMs = opts.timeoutMs ?? TIMEOUT_MS;
  const send = opts.send ?? ((request: ApnsRequest) => http2Send(request, timeoutMs));
  const log = (event: string) => { try { opts.log?.(event); } catch { /* a broken log never stops a wake */ } };
  if (config === undefined) return { wake: async () => {} };
  let cached: { jwt: string; issuedAt: number } | undefined;
  const planned = new Set<string>();

  // Renew at 50 minutes; after ExpiredProviderToken renew only if at least 20 minutes old (undefined = no retry).
  function providerToken(at: number, rejected?: string): string | undefined {
    if (cached && rejected && cached.jwt !== rejected) return cached.jwt;
    if (cached && rejected && at - cached.issuedAt < MIN_AGE) return undefined;
    if (cached && !rejected && at - cached.issuedAt < RENEW_AFTER) return cached.jwt;
    cached = { jwt: providerJwt(config!, at), issuedAt: at };
    return cached.jwt;
  }

  async function deliver(device: DeviceDoc): Promise<void> {
    let jwt: string | undefined;
    try { jwt = providerToken(now()); } catch { log("apns jwt failed"); return; }
    try {
      const request = (token: string) => send({
        origin: origins[device.environment], path: `/3/device/${device.token}`, body: BODY,
        headers: {
          authorization: `bearer ${token}`, "apns-topic": config!.topic, "apns-push-type": "background", "apns-priority": "5",
          "content-type": "application/json",
        },
      });
      let response = await request(jwt!);
      const retry = response.status === 403 && reasonOf(response.body) === "ExpiredProviderToken" ? providerToken(now(), jwt) : undefined;
      if (retry) response = await request(retry);
      const outcome = describe(response, device.environment);
      if (response.status >= 200 && response.status < 300) return log(`apns sent${outcome}`);
      if (!DROP.has(`${response.status} ${reasonOf(response.body)}`)) return log(`apns send failed${outcome}`);
      await dropToken(pool, device.token, device.environment);
      log(`apns token dropped${outcome}`);
    } catch {
      log(`apns send failed error ${device.environment}`);
    }
  }

  // The device's window: claim it and send, or plan one later wake at the window's end (none if one is planned already).
  async function pace(account: string, row: DeviceRow): Promise<void> {
    const at = now();
    const claimed = await claimWake(pool, account, row.device, new Date(at), minGapMs);
    if (claimed !== null) return deliver(claimed);
    const key = `${account}\u0000${row.device}`;
    if (planned.has(key)) return log(`apns wake throttled ${row.environment}`);
    planned.add(key);
    // The row read before the claim may be stale (a concurrent wake took it just now); then the full window is left.
    const last = row.lastWokenAt?.getTime();
    const delay = last !== undefined && last + minGapMs > at ? last + minGapMs - at : minGapMs;
    log(`apns wake later ${row.environment}`);
    schedule(() => later(account, row.device, key), delay);
  }

  // The later wake reads the device again; a device that is gone drops the plan. Never throws.
  async function later(account: string, device: string, key: string): Promise<void> {
    planned.delete(key);
    try {
      const row = (await listDevices(pool, account)).find((entry) => entry.device === device);
      if (row !== undefined) await pace(account, row);
    } catch {
      log("apns send failed list");
    }
  }

  return {
    async wake(account) {
      try {
        const devices = await listDevices(pool, account);
        log(`apns wake devices=${devices.length}`);
        const results = await Promise.allSettled(devices.map((row) => pace(account, row)));
        if (results.some((result) => result.status === "rejected")) log("apns send failed claim");
      } catch {
        log("apns send failed list");
      }
    },
  };
}
