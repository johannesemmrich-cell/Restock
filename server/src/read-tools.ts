// Muster aus dem Healthy-Habits-Dienst (server/src/read-tools.ts @ d3888a1: reine Funktionen, Suche ohne Groß-/Kleinschreibung und Akzente); neu geschrieben nach dem Restock-Vertrag (#285, D5).
// Pure functions of the read tools: mcp.ts fetches the transcript and hands it over. An object is the answer, a string a refusal.
import type { Transcript } from "./transcripts.ts";

type Entry = Record<string, unknown>;
type Doc = Record<string, unknown>;
export type ListArgs = { store?: string; storeID?: string; withoutStore?: boolean; includeCompleted?: boolean };

export const MAX_ROWS = 200;
const HOUR = 3_600_000;
// Fixed sentences: no refusal and no message ever carries a value from the transcript or from the arguments.
const MISSING: Doc = { transcript: "missing", message: "Noch keine Daten: Restock muss einmal auf dem iPhone geöffnet werden, damit die App ihren Stand sendet." };
const ONE_CHOICE = "Nur eine Auswahl: store, storeID oder withoutStore.";
const NOT_FOUND = "Laden nicht gefunden. Namen und Kennungen liefert overview.";
const AMBIGUOUS = "Mehrere Läden mit diesem Namen. Bitte storeID aus overview verwenden.";
const NO_QUERY = "Suchwort fehlt.";

// ß does not decompose into base and accent, hence its own step.
const plain = (text: string): string => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replaceAll("ß", "ss");

// generatedAt unchanged, the service's clock in whole seconds, the age in whole hours and never below 0.
function head(transcript: Transcript, nowMs: number): Doc {
  const ageHours = Math.max(0, Math.floor((nowMs - Date.parse(transcript.generatedAt)) / HOUR));
  return { generatedAt: transcript.generatedAt, now: `${new Date(nowMs).toISOString().slice(0, 19)}Z`, ageHours };
}

// A row is the transcript's entry (the stored form allows only the contract's keys) plus the store's name when it has a storeID.
function rower(transcript: Transcript): (entry: Entry) => Entry {
  const names = new Map(transcript.stores.map((store) => [store.id, store.name]));
  return (entry) => (entry.storeID === undefined ? entry : { ...entry, store: names.get(entry.storeID) });
}

// Total, the first MAX_ROWS rows in the transcript's order and whether rows were cut.
function cut(entries: Entry[], row: (entry: Entry) => Entry): { rows: Entry[]; total: number; truncated: boolean } {
  return { rows: entries.slice(0, MAX_ROWS).map(row), total: entries.length, truncated: entries.length > MAX_ROWS };
}

// What the app left out to stay within the size limit (#311): a store's openCount counts all its open items, sent or not.
// An openCount below the items sent never subtracts.
function missing(transcript: Transcript): { of: (store: Entry) => number; total: number } {
  const sent = new Map<unknown, number>();
  for (const item of transcript.items) sent.set(item.storeID, (sent.get(item.storeID) ?? 0) + 1);
  const of = (store: Entry): number => Math.max(0, Number(store.openCount) - (sent.get(store.id) ?? 0));
  return { of, total: transcript.stores.reduce((sum, store) => sum + of(store), 0) };
}

export function overviewDoc(transcript: Transcript | undefined, nowMs: number): Doc | string {
  if (transcript === undefined) return MISSING;
  const row = rower(transcript);
  const left = missing(transcript).total;
  const urgent = cut(transcript.items.filter((item) => item.urgent === true), row);
  return {
    ...head(transcript, nowMs), stores: transcript.stores, openTotal: transcript.items.length + left,
    withoutStore: transcript.items.filter((item) => item.storeID === undefined).length,
    urgent: urgent.rows, urgentTotal: urgent.total, dueSoon: cut(transcript.dueSoon, row).rows,
    recentlyCompletedTotal: transcript.recentlyCompleted.length, truncated: left > 0,
  };
}

// The one store the arguments name: by id without case, by name without case, accents and outer spaces.
function pickStore(transcript: Transcript, args: ListArgs): Entry | string {
  const id = args.storeID?.toLowerCase();
  const name = args.store === undefined ? undefined : plain(args.store).trim();
  const found = transcript.stores.filter((store) => (id !== undefined
    ? String(store.id).toLowerCase() === id : plain(String(store.name)).trim() === name));
  if (found.length === 0) return NOT_FOUND;
  return found.length > 1 ? AMBIGUOUS : found[0];
}

export function listItemsDoc(transcript: Transcript | undefined, args: ListArgs, nowMs: number): Doc | string {
  if (transcript === undefined) return MISSING;
  // withoutStore: false is no choice.
  const without = args.withoutStore === true;
  if ([args.store !== undefined, args.storeID !== undefined, without].filter(Boolean).length > 1) return ONE_CHOICE;
  const store = args.store === undefined && args.storeID === undefined ? undefined : pickStore(transcript, args);
  if (typeof store === "string") return store;
  const chosen = (entry: Entry): boolean => (store !== undefined ? entry.storeID === store.id : !without || entry.storeID === undefined);
  const row = rower(transcript);
  const items = cut(transcript.items.filter(chosen), row);
  // Without a store the missing number is unknown: total stays, and truncated says incomplete as soon as anything is missing.
  const left = missing(transcript);
  const open = store !== undefined ? left.of(store) : left.total;
  const completed = cut(transcript.recentlyCompleted.filter(chosen), row);
  return {
    ...head(transcript, nowMs), scope: store !== undefined ? "store" : without ? "withoutStore" : "all",
    ...(store === undefined ? {} : { store }), items: items.rows,
    total: items.total + (without ? 0 : open), truncated: items.truncated || open > 0,
    ...(args.includeCompleted === true ? { completed: completed.rows, completedTotal: completed.total, completedTruncated: completed.truncated || left.total > 0 } : {}),
  };
}

// Every word must occur in the name, in any order; only the name is searched, over open and recently completed items.
export function searchItemsDoc(transcript: Transcript | undefined, query: string, nowMs: number): Doc | string {
  if (transcript === undefined) return MISSING;
  const words = plain(query).split(/\s+/).filter((word) => word !== "");
  if (words.length === 0) return NO_QUERY;
  const hit = (entry: Entry): boolean => { const name = plain(String(entry.name)); return words.every((word) => name.includes(word)); };
  const row = rower(transcript);
  const items = cut(transcript.items.filter(hit), row);
  const incomplete = missing(transcript).total > 0;
  const completed = cut(transcript.recentlyCompleted.filter(hit), row);
  return {
    ...head(transcript, nowMs), items: items.rows, total: items.total, truncated: items.truncated || incomplete,
    completed: completed.rows, completedTotal: completed.total, completedTruncated: completed.truncated || incomplete,
  };
}

// The service does not judge what is overdue: dueSince and now are both in the answer.
export function dueSoonDoc(transcript: Transcript | undefined, nowMs: number): Doc | string {
  if (transcript === undefined) return MISSING;
  const dueSoon = cut(transcript.dueSoon, rower(transcript));
  return { ...head(transcript, nowMs), dueSoon: dueSoon.rows, total: dueSoon.total, truncated: missing(transcript).total > 0 };
}
