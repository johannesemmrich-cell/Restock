// Aus dem Healthy-Habits-Dienst (server/test/fixtures.ts @ d3888a1); angepasst: nur die Tabellen von D2 (Konto, Sitzung, Apple-Token).
// Jeder spätere Dienstschritt (Aufträge D6) ergänzt hier seine Tabellen samt Zeilen für fillAccount. D3 (#283): transcripts, D7 (#287): device_tokens.
import { randomBytes, randomUUID } from "node:crypto";
import type pg from "pg";
import { createSession } from "../src/accounts.ts";

export const OWN_TABLES = ["accounts", "sessions", "apple_tokens", "transcripts", "device_tokens"] as const;

// Eine zusätzliche Sitzung und eine (leere) Abschrift; Apple-Token legt die Anmeldung an (oder der Test selbst mit storeRefreshToken).
export async function fillAccount(pool: pg.Pool, account: string): Promise<void> {
  await createSession(pool, account);
  const doc = { version: 1, generatedAt: "2026-12-06T09:00:00Z", stores: [], items: [], recentlyCompleted: [], dueSoon: [] };
  await pool.query("INSERT INTO transcripts (account_id, doc, generated_at) VALUES ($1, $2::jsonb, $3)", [account, JSON.stringify(doc), doc.generatedAt]);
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
