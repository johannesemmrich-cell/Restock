// Aus Loose Ends (server/src/devices.ts @ df675ef); angepasst: eigene Formprüfung (parseDevice, isDeviceId) statt shape aus transcripts.ts,
// listDevices mit Gerät und last_woken_at, claimWake vergibt den Weckruf je Gerät atomar in der Datenbank (Drossel übersteht Neustarts).
import type pg from "pg";
import { SESSION_IDLE_DAYS } from "./accounts.ts";

export type Environment = "sandbox" | "production";
export type DeviceDoc = { token: string; environment: Environment };
export type DeviceRow = { device: string; token: string; environment: Environment; lastWokenAt: Date | null };

// At most this many devices per account; the oldest give way to a new one.
export const MAX_DEVICES = 10;

// Apple fixes no length, so only hex, an even length and a wide span.
const HEX = /^[0-9a-f]+$/i;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// The body of POST /app/device, or null for anything else; never says which check failed.
export function parseDevice(value: unknown): DeviceDoc | null {
  if (value === null || typeof value !== "object" || Array.isArray(value)) return null;
  const { token, environment } = value as Record<string, unknown>;
  if (typeof token !== "string" || !HEX.test(token) || token.length % 2 !== 0 || token.length < 64 || token.length > 200) return null;
  if (environment !== "sandbox" && environment !== "production") return null;
  return { token, environment };
}

// The X-Device header: a UUID in any case.
export function isDeviceId(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

// One transaction: a token that moved leaves its old owner, the device's row is written (last_woken_at stays), and past
// MAX_DEVICES the oldest rows of the account go (updated_at, then device, ascending), never the one just written.
export async function putDevice(pool: pg.Pool, account: string, device: string, doc: DeviceDoc): Promise<void> {
  const value = doc.token.toLowerCase();
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    await client.query("DELETE FROM device_tokens WHERE token = $1 AND (account_id, device) <> ($2, $3)", [value, account, device]);
    await client.query(
      `INSERT INTO device_tokens (account_id, device, token, environment, updated_at) VALUES ($1, $2, $3, $4, now())
       ON CONFLICT (account_id, device) DO UPDATE SET token = EXCLUDED.token, environment = EXCLUDED.environment, updated_at = now()`,
      [account, device, value, doc.environment],
    );
    // Keep the written row and the MAX_DEVICES - 1 newest others; everything older goes.
    await client.query(
      `DELETE FROM device_tokens WHERE account_id = $1 AND device IN (
         SELECT device FROM device_tokens WHERE account_id = $1 AND device <> $2
         ORDER BY updated_at DESC, device DESC OFFSET $3)`,
      [account, device, MAX_DEVICES - 1],
    );
    await client.query("COMMIT");
  } catch (error) {
    await client.query("ROLLBACK");
    throw error;
  } finally {
    client.release();
  }
}

// Every device row of the account, by device ascending; database errors reach the caller.
export async function listDevices(pool: pg.Pool, account: string): Promise<DeviceRow[]> {
  const { rows } = await pool.query(
    "SELECT device, token, environment, last_woken_at FROM device_tokens WHERE account_id = $1 ORDER BY device",
    [account],
  );
  return rows.map((row) => ({
    device: row.device as string, token: row.token as string, environment: row.environment as Environment,
    lastWokenAt: row.last_woken_at === null ? null : new Date(row.last_woken_at),
  }));
}

// Drops only the row holding this token in this environment, so a row re-registered meanwhile stays.
export async function dropToken(pool: pg.Pool, token: string, environment: Environment): Promise<boolean> {
  const result = await pool.query("DELETE FROM device_tokens WHERE token = $1 AND environment = $2", [token.toLowerCase(), environment]);
  return (result.rowCount ?? 0) > 0;
}

// Drops the row (account, device) on sign-out (#295); the account always comes from the session, never from the request.
export async function dropDevice(pool: pg.Pool, account: string, device: string): Promise<void> {
  await pool.query("DELETE FROM device_tokens WHERE account_id = $1 AND device = $2", [account, device.toLowerCase()]);
}

// One statement (#389): drops the rows of accounts without a valid session and the rows silent for SESSION_IDLE_DAYS, by the
// database clock; returns how many. The hour protects a sign-in during the run: after a lock wait Postgres re-checks the row,
// but still reads sessions from the old snapshot.
export async function dropStaleDevices(pool: pg.Pool): Promise<number> {
  const result = await pool.query(
    `DELETE FROM device_tokens d WHERE d.updated_at <= now() - make_interval(days => $1)
       OR (d.updated_at <= now() - interval '1 hour' AND NOT EXISTS (
         SELECT 1 FROM sessions s WHERE s.account_id = d.account_id AND s.last_used_at > now() - make_interval(days => $1)))`,
    [SESSION_IDLE_DAYS],
  );
  return result.rowCount ?? 0;
}

// One statement: the wake-up of this device at `now`, if its last one is at least gapMs old (or there was none). Concurrent
// calls wait on the row lock and then see the new last_woken_at, so exactly one gets the row. null = not now (or no such device).
export async function claimWake(pool: pg.Pool, account: string, device: string, now: Date, gapMs: number): Promise<DeviceDoc | null> {
  const { rows } = await pool.query(
    `UPDATE device_tokens SET last_woken_at = $3
     WHERE account_id = $1 AND device = $2
       AND (last_woken_at IS NULL OR last_woken_at <= $3::timestamptz - ($4::double precision * interval '1 millisecond'))
     RETURNING token, environment`,
    [account, device, now, gapMs],
  );
  const row = rows[0];
  return row === undefined ? null : { token: row.token as string, environment: row.environment as Environment };
}
