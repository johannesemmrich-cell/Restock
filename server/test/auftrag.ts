// Hilfe für die Tests der Aufträge (Issue #286, D6): Vertragsbeispiele für Auftrag und Ergebnis, Bausteine für eigene Dokumente.
import { readdirSync } from "node:fs";
import { join } from "node:path";
import { contracts, example, id, type Doc } from "./abschrift.ts";

export const names = (dir: "valid" | "invalid", kind: "order" | "result"): string[] =>
  readdirSync(join(contracts, dir)).filter((name) => name.startsWith(`${kind}-`) && name.endsWith(".json")).sort();
export const load = (dir: "valid" | "invalid", name: string): Doc => example(dir, name);

export const orderId = (n: number): string => id(n, "0D0E0000");
export const lineId = (n: number): string => id(n, "11AE0000");
export const STAMP = "2026-12-05T18:12:40Z";
// Zwei Installationen, klein geschrieben wie der Dienst sie speichert.
export const DEVICE = "aaaaaaaa-0000-4000-8000-000000000001";
export const OTHER_DEVICE = "bbbbbbbb-0000-4000-8000-000000000002";

export const MINUTE = 60_000;
export const DAY = 24 * 60 * MINUTE;

// Ein kleiner formgültiger Auftrag; die Art ist für die Warteschlange gleichgültig.
export const order = (n: number, over: Doc = {}): Doc => ({
  version: 1, id: orderId(n), kind: "check_off", itemID: id(1), expectedLastModified: STAMP, ...over,
});
export const done = (n: number, over: Doc = {}): Doc => ({ orderID: orderId(n), outcome: "done", itemID: id(1), ...over });
export const rejected = (n: number, reason = "stale"): Doc => ({ orderID: orderId(n), outcome: "rejected", reason, itemID: id(1) });
