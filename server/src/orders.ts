// Aus Loose Ends (server/src/orders.ts @ df675ef) und dem Healthy-Habits-Dienst (server/src/deliveries.ts @ d3888a1): Abholen in einer Anweisung
// mit FOR UPDATE SKIP LOCKED, Rückholung nach 10 min, Ergebnis nur vom haltenden Gerät; angepasst (#286, D6): eine Tabelle, Form über die
// Vertragsschemata (schema.ts) statt handgeschriebener Prüfung, Verfall nach 7 Tagen, die Uhr als Argument, Konto in jeder Anweisung.
import { join } from "node:path";
import type pg from "pg";
import { loadSchema } from "./schema.ts";
import { badText, instant } from "./transcripts.ts";

type Doc = Record<string, unknown>;
export type OrderState =
  | { state: "unknown" }
  | { state: "pending" | "expired"; kind: string }
  | { state: "result"; kind: string; result: Doc };

// A claimed order without a result goes out again once its claim is this old.
export const CLAIM_TIMEOUT_MINUTES = 10;
// An order without a result is never handed out again once it is this old; get_order_result then says expired.
export const EXPIRY_DAYS = 7;
const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Read once when the module loads: without the contract's schema files the service does not start. Same relative path in repo and image.
const schemaDir = join(import.meta.dirname, "../../contracts/claude/schema");
const orderForm = loadSchema(join(schemaDir, "order-v1.schema.json"));
const resultForm = loadSchema(join(schemaDir, "result-v1.schema.json"));

// What the order's form cannot say; the reason names path and rule, never content.
function orderRules(doc: Doc): string | undefined {
  if (doc.expectedLastModified !== undefined && Number.isNaN(instant(doc.expectedLastModified as string))) return "$.expectedLastModified: calendar";
  const lines = (doc.lines as Doc[] | undefined) ?? [];
  if (new Set(lines.map((line) => line.id)).size !== lines.length) return "$.lines: unique";
  if (lines.some(badText)) return "$.lines: text";
  return doc.fields !== undefined && badText(doc.fields as Doc) ? "$.fields: text" : undefined;
}

// As scripts/test_claude_contract.py: a line id once, added and duplicate name the item, invalid names nothing, never lines and itemID.
function resultRules(doc: Doc): string | undefined {
  const lines = doc.lines as Doc[] | undefined;
  if (lines === undefined) return undefined;
  if (doc.itemID !== undefined) return "$: lines and itemID";
  if (new Set(lines.map((line) => line.lineID)).size !== lines.length) return "$.lines: unique";
  for (const [index, line] of lines.entries()) {
    const named = line.itemID !== undefined;
    if (line.outcome === "invalid" ? named || line.storeID !== undefined : !named) return `$.lines[${index}]: itemID`;
  }
  return undefined;
}

// undefined for a document the contract allows, else a reason that never leaves the service. Only the form, never the meaning.
export function checkOrder(doc: unknown): string | undefined {
  return orderForm(doc) ?? orderRules(doc as Doc);
}
export function checkResult(doc: unknown): string | undefined {
  return resultForm(doc) ?? resultRules(doc as Doc);
}

// Form first, then one statement; created_at is the service's clock.
export async function putOrder(pool: pg.Pool, account: string, doc: unknown, nowMs: number): Promise<"stored" | "invalid"> {
  if (checkOrder(doc) !== undefined) return "invalid";
  const order = doc as Doc;
  await pool.query(
    "INSERT INTO orders (id, account_id, doc, created_at) VALUES ($1, $2, $3::jsonb, $4)",
    [order.id, account, JSON.stringify(order), new Date(nowMs)],
  );
  return "stored";
}

// Open: no result, younger than EXPIRY_DAYS ($4) and never claimed or claimed at least CLAIM_TIMEOUT_MINUTES ago ($5).
const open = (row: string): string => `${row}.account_id = $1 AND ${row}.result IS NULL AND ${row}.created_at > $4
  AND (${row}.claimed_at IS NULL OR ${row}.claimed_at <= $5)`;

// One statement: the oldest open order of the account goes to exactly this device; concurrent calls skip a locked row. At least once:
// an order claimed again can run twice, the first device then gets "refused" for its result. The document comes back unchanged.
export async function claimOrder(pool: pg.Pool, account: string, device: string, nowMs: number): Promise<Doc | undefined> {
  const result = await pool.query<{ doc: Doc }>(
    `WITH picked AS (
       SELECT o.id FROM orders o WHERE ${open("o")} ORDER BY o.created_at, o.id FOR UPDATE SKIP LOCKED LIMIT 1)
     UPDATE orders u SET claimed_by = $2, claimed_at = $3 FROM picked
     WHERE u.id = picked.id AND ${open("u")} RETURNING u.doc`,
    [account, device.toLowerCase(), new Date(nowMs), new Date(nowMs - EXPIRY_DAYS * DAY), new Date(nowMs - CLAIM_TIMEOUT_MINUTES * MINUTE)],
  );
  return result.rows[0]?.doc;
}

// Form first. Stored only from the device that holds the order and only once; a second result of the same device changes nothing
// ("repeat"); everything else (unknown, another account, never claimed, held by another device) is "refused".
export async function putResult(pool: pg.Pool, account: string, device: string, doc: unknown, nowMs: number): Promise<"stored" | "repeat" | "refused" | "invalid"> {
  if (checkResult(doc) !== undefined) return "invalid";
  const result = doc as Doc;
  const holder = device.toLowerCase();
  const stored = await pool.query(
    `UPDATE orders SET result = $4::jsonb, reported_by = $3, reported_at = $5
     WHERE id = $1 AND account_id = $2 AND claimed_by = $3 AND result IS NULL RETURNING id`,
    [result.orderID, account, holder, JSON.stringify(result), new Date(nowMs)],
  );
  if (stored.rowCount === 1) return "stored";
  const repeat = await pool.query(
    "SELECT 1 FROM orders WHERE id = $1 AND account_id = $2 AND reported_by = $3 AND result IS NOT NULL",
    [result.orderID, account, holder],
  );
  return repeat.rowCount === 1 ? "repeat" : "refused";
}

// What is no UUID is unknown without a look at the database. A result wins, also after the expiry; then expired, then pending.
export async function orderState(pool: pg.Pool, account: string, orderID: string, nowMs: number): Promise<OrderState> {
  if (!UUID.test(orderID)) return { state: "unknown" };
  const found = await pool.query<{ kind: string; result: Doc | null; expired: boolean }>(
    "SELECT kind, result, created_at <= $3 AS expired FROM orders WHERE id = $1 AND account_id = $2",
    [orderID.toUpperCase(), account, new Date(nowMs - EXPIRY_DAYS * DAY)],
  );
  const row = found.rows[0];
  if (row === undefined) return { state: "unknown" };
  if (row.result !== null) return { state: "result", kind: row.kind, result: row.result };
  return { state: row.expired ? "expired" : "pending", kind: row.kind };
}
