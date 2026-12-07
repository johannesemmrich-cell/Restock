// Aus dem Healthy-Habits-Dienst (server/src/accounts.ts @ d3888a1, dort aus loose-ends @ 24a6da6); angepasst: Tür nur als Pflicht-Liste
// (kein „erstes Konto“, keine offene Tür), deleteAccount räumt Konto, Sitzungen, Apple-Token und seit D4 (#284) die OAuth-Zeilen des Ausstellers (Folgeschritte ergänzen ihre Tabellen hier).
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

// The door: only Apple subs on the list get in (an existing account whose sub left the list does not). One statement; the same
// sub gives the same account, also when two calls meet. null = refused, nothing written.
export async function admit(pool: pg.Pool, appleSub: string, allowed: ReadonlySet<string>): Promise<string | null> {
  if (!allowed.has(appleSub)) return null;
  return findOrCreate(pool, appleSub);
}

// An error that carries only the variable's name: its stack holds no frames, so no fragment of the value can show up there.
function invalid(variable: string): Error {
  const error = new Error(variable);
  error.stack = `Error: ${variable}`;
  return error;
}

// ALLOWED_APPLE_SUBS is mandatory: missing or blank throws; else comma-separated, trimmed, no empty entry, no "*".
// The error names only the variable, never its value.
export function allowedSubsFromEnv(env: NodeJS.ProcessEnv): ReadonlySet<string> {
  const raw = env.ALLOWED_APPLE_SUBS;
  if (raw === undefined || raw.trim() === "") throw invalid("ALLOWED_APPLE_SUBS");
  const subs = raw.split(",").map((entry) => entry.trim());
  if (subs.some((entry) => entry === "" || entry === "*")) throw invalid("ALLOWED_APPLE_SUBS");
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
