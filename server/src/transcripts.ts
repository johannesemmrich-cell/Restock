// Aus dem Healthy-Habits-Dienst (server/src/transcripts.ts @ d3888a1): putTranscript/getTranscript mit einem Statement; angepasst:
// Form über den eigenen Prüfer (schema.ts) aus der Vertragsdatei, Zusatzregeln des Restock-Vertrags, die Uhr als Argument (Issue #283).
import { join } from "node:path";
import type pg from "pg";
import { loadSchema } from "./schema.ts";

type Entry = Record<string, unknown>;
export type Transcript = { version: 1; generatedAt: string; stores: Entry[]; items: Entry[]; recentlyCompleted: Entry[]; dueSoon: Entry[] };

// Read once when the module loads: without the contract's schema file the service does not start. Same relative path in repo and image.
const form = loadSchema(join(import.meta.dirname, "../../contracts/claude/schema/transcript-v1.schema.json"));
const AHEAD_MS = 15 * 60_000;
// The lists whose entries carry instants and a storeID, with the keys of their instants.
const LISTS = [["items", ["lastModified"]], ["recentlyCompleted", ["completedAt", "lastModified"]], ["dueSoon", ["dueSince"]]] as const;

// Milliseconds of a real calendar instant from 1970 on, else NaN: Date.UTC rolls 30 February over, the way back shows it.
export function instant(text: string): number {
  const [year, month, day, hour, minute, second] = text.split(/[-T:Z]/).map(Number);
  const ms = Date.UTC(year, month - 1, day, hour, minute, second);
  return year >= 1970 && new Date(ms).toISOString().replace(".000Z", "Z") === text ? ms : NaN;
}

// U+0000 or a lone surrogate in a text: Postgres could not store it. Keys need no look, the form allows only its own.
export const badText = (entry: Entry): boolean => Object.values(entry).some((value) => typeof value === "string" && (value.includes("\u0000") || !value.isWellFormed()));

// What the form cannot say; the reason names path and rule, never content.
function rules(doc: Transcript, nowMs: number): string | undefined {
  const generated = instant(doc.generatedAt);
  if (Number.isNaN(generated)) return "$.generatedAt: calendar";
  if (generated > nowMs + AHEAD_MS) return "$.generatedAt: future";
  const stores = new Set(doc.stores.map((store) => store.id));
  if (stores.size !== doc.stores.length) return "$.stores: unique";
  if (doc.stores.some(badText)) return "$.stores: text";
  const ids = [...doc.items, ...doc.recentlyCompleted].map((entry) => entry.id);
  if (new Set(ids).size !== ids.length) return "$.items: unique";
  for (const [list, stamps] of LISTS) {
    for (const [index, entry] of doc[list].entries()) {
      const at = `$.${list}[${index}]`;
      if (entry.storeID !== undefined && !stores.has(entry.storeID)) return `${at}.storeID: store`;
      if (stamps.some((key) => Number.isNaN(instant(entry[key] as string)))) return `${at}: calendar`;
      if (badText(entry)) return `${at}: text`;
    }
  }
  return undefined;
}

// undefined for a transcript the contract allows at this clock, else a reason that never leaves the service.
export function checkTranscript(doc: unknown, nowMs: number): string | undefined {
  return form(doc) ?? rules(doc as Transcript, nowMs);
}

// Form first, then one statement: the first transcript is stored, a newer one replaces it, an older or equally old one changes nothing.
export async function putTranscript(pool: pg.Pool, account: string, doc: unknown, nowMs: number): Promise<"stored" | "stale" | "invalid"> {
  if (checkTranscript(doc, nowMs) !== undefined) return "invalid";
  const transcript = doc as Transcript;
  const result = await pool.query(
    `INSERT INTO transcripts (account_id, doc, generated_at) VALUES ($1, $2::jsonb, $3)
     ON CONFLICT (account_id) DO UPDATE SET doc = excluded.doc, generated_at = excluded.generated_at, received_at = now()
     WHERE transcripts.generated_at < excluded.generated_at
     RETURNING account_id`,
    [account, JSON.stringify(transcript), transcript.generatedAt],
  );
  return result.rowCount === 1 ? "stored" : "stale";
}

// One statement: the stored transcript of the account unchanged, or undefined.
export async function getTranscript(pool: pg.Pool, account: string): Promise<Transcript | undefined> {
  const result = await pool.query<{ doc: Transcript }>("SELECT doc FROM transcripts WHERE account_id = $1", [account]);
  return result.rows[0]?.doc;
}
