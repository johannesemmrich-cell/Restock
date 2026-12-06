// Aus dem Healthy-Habits-Dienst (server/src/accounts.ts @ d3888a1, dort aus loose-ends @ 24a6da6) gekürzt: nur Konto, Sitzung
// anlegen und Sitzung auflösen; Anmeldung (admit), Abmelden und Löschen kommen mit D2.
import { createHash, randomBytes } from "node:crypto";
import type pg from "pg";

const hash = (token: string): Buffer => createHash("sha256").update(token).digest();

// Test and dev-fixture helper; no route of the service calls it.
// One statement: the same apple_sub gives the same account, also when two calls meet.
export async function findOrCreate(pool: pg.Pool, appleSub: string): Promise<string> {
  const result = await pool.query(
    "INSERT INTO accounts (apple_sub) VALUES ($1) ON CONFLICT (apple_sub) DO UPDATE SET apple_sub = EXCLUDED.apple_sub RETURNING id",
    [appleSub],
  );
  return result.rows[0].id;
}

// 32 random bytes as base64url; only their SHA-256 is stored, the token leaves only as the return value.
// Called only by tests and scripts/dev-fixture.ts, never by a route in src/.
export async function createSession(pool: pg.Pool, accountId: string): Promise<string> {
  const token = randomBytes(32).toString("base64url");
  await pool.query("INSERT INTO sessions (token_hash, account_id) VALUES ($1, $2)", [hash(token), accountId]);
  return token;
}

// Sliding expiry: a session lives while used within this many days, by the database clock.
export const SESSION_IDLE_DAYS = 90;

// One statement: the account of a valid session, last_used_at refreshed. Anything else is null, never an error.
// Only while used within SESSION_IDLE_DAYS; an expired row is neither extended nor deleted.
export async function resolveSession(pool: pg.Pool, token: string): Promise<string | null> {
  if (typeof token !== "string" || token === "") return null;
  const result = await pool.query(
    "UPDATE sessions SET last_used_at = now() WHERE token_hash = $1 AND last_used_at > now() - make_interval(days => $2) RETURNING account_id",
    [hash(token), SESSION_IDLE_DAYS],
  );
  return result.rows[0]?.account_id ?? null;
}
