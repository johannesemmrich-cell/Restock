// Aus dem Healthy-Habits-Dienst (server/test/fixtures.ts @ d3888a1); angepasst: nur die Tabellen von D2 (Konto, Sitzung, Apple-Token).
// Jeder spätere Dienstschritt (Abschrift D3, Aufträge D6) ergänzt hier seine Tabellen samt Zeilen für fillAccount.
import { randomBytes, randomUUID } from "node:crypto";
import type pg from "pg";
import { createSession } from "../src/accounts.ts";

export const OWN_TABLES = ["accounts", "sessions", "apple_tokens", "device_tokens"] as const;

// Eine zusätzliche Sitzung; Apple-Token legt die Anmeldung an (oder der Test selbst mit storeRefreshToken).
export async function fillAccount(pool: pg.Pool, account: string): Promise<void> {
  await createSession(pool, account);
  await pool.query("INSERT INTO device_tokens (account_id, device, token, environment) VALUES ($1, $2, $3, 'sandbox')", [account, randomUUID(), randomBytes(32).toString("hex")]);
}

// Zeilen je Tabelle für ein Konto.
export async function ownRows(pool: pg.Pool, account: string): Promise<Record<string, number>> {
  const result: Record<string, number> = {};
  for (const table of OWN_TABLES) {
    const sql = table === "accounts" ? "SELECT count(*)::int AS n FROM accounts WHERE id = $1"
      : `SELECT count(*)::int AS n FROM ${table} WHERE account_id = $1`;
    result[table] = (await pool.query(sql, [account])).rows[0].n;
  }
  return result;
}
export const noRows = Object.fromEntries(OWN_TABLES.map((table) => [table, 0]));
