// Aus dem Healthy-Habits-Dienst (server/test/fixtures.ts @ d3888a1); angepasst: nur die Tabellen von D2 (Konto, Sitzung, Apple-Token).
// D4 (#284): dazu oauth_records des Ausstellers. D3 (#283): transcripts, D7 (#287): device_tokens. Jeder spätere Dienstschritt
// ergänzt hier seine Tabellen samt Zeilen für fillAccount. D6 (#286): orders.
import { createHash, randomBytes, randomUUID } from "node:crypto";
import type pg from "pg";
import { createSession } from "../src/accounts.ts";

export const OWN_TABLES = ["accounts", "sessions", "apple_tokens", "oauth_records", "transcripts", "device_tokens", "orders"] as const;

// Die Erlaubnis (grant_id) der Füllung: fest je Konto, damit ownRows auch Zeilen findet, die nur über sie am Konto hängen.
export const fillGrantId = (account: string): string => `fill-grant-${account}`;
const OAUTH_OF_ACCOUNT = `SELECT count(*)::int AS n FROM oauth_records WHERE account_id = $1 OR grant_id = $2
  OR grant_id IN (SELECT grant_id FROM oauth_records WHERE account_id = $1 AND grant_id IS NOT NULL)`;

// Eine zusätzliche Sitzung, eine (leere) Abschrift und ein Gerät; Apple-Token legt die Anmeldung an (oder der Test selbst mit storeRefreshToken).
// Dazu die Zeilen des Ausstellers, wie PgAdapter sie ablegt (Schema: Spec claude-dienst-anmeldung.md, Abschnitt „Migration“):
// Grant, Access- und Refresh-Token mit account_id, eine Interaktion nur mit grant_id (account_id NULL).
export async function fillAccount(pool: pg.Pool, account: string): Promise<void> {
  await createSession(pool, account);
  const doc = { version: 1, generatedAt: "2026-12-06T09:00:00Z", stores: [], items: [], recentlyCompleted: [], dueSoon: [] };
  await pool.query("INSERT INTO transcripts (account_id, doc, generated_at) VALUES ($1, $2::jsonb, $3)", [account, JSON.stringify(doc), doc.generatedAt]);
  await pool.query("INSERT INTO device_tokens (account_id, device, token, environment) VALUES ($1, $2, $3, 'sandbox')", [account, randomUUID(), randomBytes(32).toString("hex")]);
  // D6 (#286): ein abgeholter Auftrag mit Ergebnis.
  const order = { version: 1, id: randomUUID().toUpperCase(), kind: "check_off", itemID: randomUUID().toUpperCase(), expectedLastModified: "2026-12-05T18:12:40Z" };
  await pool.query(
    `INSERT INTO orders (id, account_id, doc, created_at, claimed_by, claimed_at, result, reported_by, reported_at)
     VALUES ($1, $2, $3::jsonb, now(), 'fill-device', now(), $4::jsonb, 'fill-device', now())`,
    [order.id, account, JSON.stringify(order), JSON.stringify({ orderID: order.id, outcome: "done" })],
  );
  const rows: [string, string | null, string | null][] = [
    ["Grant", account, null], ["AccessToken", account, null], ["RefreshToken", account, null], ["Interaction", null, `fill-uid-${randomUUID()}`],
  ];
  for (const [model, owner, uid] of rows) {
    await pool.query(
      "INSERT INTO oauth_records (model, id_hash, payload, grant_id, uid, account_id, expires_at) VALUES ($1, $2, $3, $4, $5, $6, now() + interval '1 hour')",
      [model, createHash("sha256").update(randomUUID()).digest(), JSON.stringify({ kind: model }), fillGrantId(account), uid, owner],
    );
  }
}

// Zeilen je Tabelle für ein Konto (oauth_records auch über die Erlaubnisse des Kontos und der Füllung).
export async function ownRows(pool: pg.Pool, account: string): Promise<Record<string, number>> {
  const result: Record<string, number> = {};
  for (const table of OWN_TABLES) {
    if (table === "oauth_records") {
      result[table] = (await pool.query(OAUTH_OF_ACCOUNT, [account, fillGrantId(account)])).rows[0].n;
      continue;
    }
    const sql = table === "accounts" ? "SELECT count(*)::int AS n FROM accounts WHERE id = $1"
      : `SELECT count(*)::int AS n FROM ${table} WHERE account_id = $1`;
    result[table] = (await pool.query(sql, [account])).rows[0].n;
  }
  return result;
}
export const noRows = Object.fromEntries(OWN_TABLES.map((table) => [table, 0]));
