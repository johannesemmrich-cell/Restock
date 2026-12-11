// Aus dem Healthy-Habits-Dienst (server/src/accounts.ts @ d3888a1, dort aus loose-ends @ 24a6da6); angepasst: Tür ist Pflicht (kein „erstes Konto“),
// als Liste oder seit #299 offen mit Tagesgrenze (nach loose-ends @ bf1fccf); deleteAccount räumt Konto, Sitzungen, Apple-Token und seit D4 (#284) die OAuth-Zeilen des Ausstellers (Folgeschritte ergänzen ihre Tabellen hier).
import { createHash, randomBytes } from "node:crypto";
import type pg from "pg";

const hash = (token: string): Buffer => createHash("sha256").update(token).digest();

// Test and dev-fixture helper; the product goes through admit.
// One statement: the same apple_sub gives the same account, also when two calls meet.
export async function findOrCreate(pool: pg.Pool, appleSub: string): Promise<string> {
  const result = await pool.query(
    "INSERT INTO accounts (apple_sub) VALUES ($1) ON CONFLICT (apple_sub) DO UPDATE SET apple_sub = EXCLUDED.apple_sub RETURNING id",
    [appleSub],
  );
  return result.rows[0].id;
}

// 32 random bytes as base64url; only their SHA-256 is stored, the token leaves only as the return value.
// Called by auth.ts after a checked Apple sign-in, by tests and by scripts/dev-fixture.ts.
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

// #310: the operator's block on one account (blocked_at, set only in the database). resolveSession ignores it on purpose:
// signing out and deleting the account stay possible; every other way asks here after the session or token is known.
export async function isBlocked(pool: pg.Pool, accountId: string): Promise<boolean> {
  return (await pool.query("SELECT 1 FROM accounts WHERE id = $1 AND blocked_at IS NOT NULL", [accountId])).rowCount === 1;
}

// Advisory lock for new accounts at the open door (#299); distinct from MIGRATE_LOCK_ID.
export const ACCOUNT_LOCK_ID = 7_281_001_002;

// The door: a list of Apple subs, or open with a cap on new accounts per day (#299).
export type Door = ReadonlySet<string> | { open: true; perDay: number };

const validCap = (perDay: number): boolean => Number.isInteger(perDay) && perDay >= 1 && perDay <= 10000;

// For start(): a list, or open with a valid cap; anything else is no door.
export function isDoor(door: unknown): door is Door {
  const { open, perDay } = (door ?? {}) as { open?: unknown; perDay?: unknown };
  return door instanceof Set || (open === true && typeof perDay === "number" && validCap(perDay));
}

// With a list only its subs get in (an existing account whose sub left the list does not); open: existing accounts always, new
// ones up to perDay in 24 hours. The same sub gives the same account, also when two calls meet. null = refused, nothing written.
// A blocked account (#310) is refused at either door.
export async function admit(pool: pg.Pool, appleSub: string, door: Door): Promise<string | null> {
  if (!("open" in door) && !door.has(appleSub)) return null;
  const account = "open" in door ? await admitOpen(pool, appleSub, door.perDay) : await findOrCreate(pool, appleSub);
  return account !== null && (await isBlocked(pool, account)) ? null : account;
}

// One transaction under ACCOUNT_LOCK_ID: an existing sub gets its account, also over the cap; a new one only while fewer
// than perDay accounts were created in the last 24 hours (database clock). A deleted account no longer counts.
async function admitOpen(pool: pg.Pool, appleSub: string, perDay: number): Promise<string | null> {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    await client.query("SELECT pg_advisory_xact_lock($1)", [ACCOUNT_LOCK_ID]);
    const found = await client.query("SELECT id FROM accounts WHERE apple_sub = $1", [appleSub]);
    if (found.rowCount === 1) {
      await client.query("COMMIT");
      return found.rows[0].id;
    }
    const counted = await client.query("SELECT count(*)::int AS n FROM accounts WHERE created_at > now() - interval '24 hours'");
    if (counted.rows[0].n >= perDay) {
      await client.query("ROLLBACK");
      return null;
    }
    const created = await client.query("INSERT INTO accounts (apple_sub) VALUES ($1) RETURNING id", [appleSub]);
    await client.query("COMMIT");
    return created.rows[0].id;
  } catch (error) {
    await client.query("ROLLBACK");
    throw error;
  } finally {
    client.release();
  }
}

// An error that carries only the variable's name: its stack holds no frames, so no fragment of the value can show up there.
function invalid(variable: string): Error {
  const error = new Error(variable);
  error.stack = `Error: ${variable}`;
  return error;
}

// ALLOWED_APPLE_SUBS is mandatory: missing or blank throws; exactly "*" → open with NEW_ACCOUNTS_PER_DAY (default 20, digits
// only, 1 to 10000); else comma-separated, trimmed, no empty entry, no "*". NEW_ACCOUNTS_PER_DAY without "*" is an error.
// The error names only the variable, never its value.
export function doorFromEnv(env: NodeJS.ProcessEnv): Door {
  const raw = env.ALLOWED_APPLE_SUBS;
  const cap = env.NEW_ACCOUNTS_PER_DAY;
  const capSet = cap !== undefined && cap.trim() !== "";
  if (raw === undefined || raw.trim() === "") throw invalid("ALLOWED_APPLE_SUBS");
  if (raw.trim() === "*") {
    if (!capSet) return { open: true, perDay: 20 };
    if (!/^[0-9]+$/.test(cap) || !validCap(Number(cap))) throw invalid("NEW_ACCOUNTS_PER_DAY");
    return { open: true, perDay: Number(cap) };
  }
  const subs = raw.split(",").map((entry) => entry.trim());
  if (subs.some((entry) => entry === "" || entry === "*")) throw invalid("ALLOWED_APPLE_SUBS");
  if (capSet) throw invalid("NEW_ACCOUNTS_PER_DAY");
  return new Set(subs);
}

// Ends exactly this one session; false if there was none.
export async function endSession(pool: pg.Pool, token: string): Promise<boolean> {
  if (typeof token !== "string" || token === "") return false;
  const result = await pool.query("DELETE FROM sessions WHERE token_hash = $1", [hash(token)]);
  return result.rowCount === 1;
}

export type Deletion = { deleted: boolean; tokens: { blob: Buffer; clientId: string }[] };

// One transaction: lock the account first (a concurrent deletion waits and then finds nothing), read its Apple tokens ordered by
// client id, remove the account; sessions and the Apple tokens follow by their foreign keys. Later steps add their own tables
// here (and to test/fixtures.ts). D6 (#286): orders, with their results, follow by ON DELETE CASCADE as well. An unknown account changes nothing.
export async function deleteAccount(pool: pg.Pool, accountId: string): Promise<Deletion> {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const locked = await client.query("SELECT id FROM accounts WHERE id = $1 FOR UPDATE", [accountId]);
    if (locked.rowCount !== 1) {
      await client.query("ROLLBACK");
      return { deleted: false, tokens: [] };
    }
    // FOR UPDATE on the token rows too: an upsert that only changes a value takes no lock on accounts, and without it a fresh
    // token could commit between this read and the cascade and stay unrevoked.
    const found = await client.query(
      "SELECT refresh_token_enc, client_id FROM apple_tokens WHERE account_id = $1 ORDER BY client_id FOR UPDATE",
      [accountId],
    );
    // D4 (#284): OAuth rows known only by one of the account's grants (Interaction); rows with account_id follow by cascade.
    await client.query(
      "DELETE FROM oauth_records WHERE grant_id IN (SELECT grant_id FROM oauth_records WHERE account_id = $1 AND grant_id IS NOT NULL)",
      [accountId],
    );
    // An interaction between sign-in and consent has neither account_id nor grant_id: the library keeps the account only in
    // its payload (session, result of the login, last submission). Exact JSON paths, no text pattern.
    await client.query(
      `DELETE FROM oauth_records WHERE model = 'Interaction' AND $1 IN (
         payload #>> '{session,accountId}', payload #>> '{result,login,accountId}', payload #>> '{lastSubmission,login,accountId}')`,
      [accountId],
    );
    await client.query("DELETE FROM accounts WHERE id = $1", [accountId]);
    await client.query("COMMIT");
    return { deleted: true, tokens: found.rows.map((row) => ({ blob: row.refresh_token_enc, clientId: row.client_id })) };
  } catch (error) {
    await client.query("ROLLBACK");
    throw error;
  } finally {
    client.release();
  }
}
