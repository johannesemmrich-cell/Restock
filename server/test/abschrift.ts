// Hilfe für die Tests der Abschrift (Issue #283): Vertragsbeispiele aus contracts/claude und kleine Bausteine für eigene Dokumente.
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

export type Doc = Record<string, any>;

export const contracts = join(import.meta.dirname, "../../contracts/claude");
export const schemaFile = join(contracts, "schema/transcript-v1.schema.json");
// Die Uhr des Dienstes in den Tests: drei Stunden nach dem generatedAt der Vertragsbeispiele.
export const NOW = Date.parse("2026-12-06T12:00:00Z");

const names = (dir: string) => readdirSync(join(contracts, dir)).filter((name) => /^transcript.*\.json$/.test(name)).sort();
export const validNames = names("valid");
export const invalidNames = names("invalid");
export const raw = (dir: "valid" | "invalid", name: string): string => readFileSync(join(contracts, dir, name), "utf8");
export const example = (dir: "valid" | "invalid", name: string): Doc => JSON.parse(raw(dir, name));
// Das volle Beispiel: jede Liste gefüllt, jeder wahlfreie Schlüssel kommt vor.
export const full = (): Doc => example("valid", "transcript.json");

// Zeitpunkt in der Schreibweise des Vertrags (ganze Sekunden, UTC).
export const stamp = (ms: number): string => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
export const id = (n: number, prefix = "1E7E0000"): string => `${prefix}-0000-4000-8000-${n.toString(16).toUpperCase().padStart(12, "0")}`;
export const storeId = (n: number): string => id(n, "5A0C0000");

export const store = (n: number, over: Doc = {}): Doc => ({ id: storeId(n), name: `Laden ${n}`, emoji: "🛒", shared: false, openCount: 0, ...over });
export const item = (n: number, over: Doc = {}): Doc => ({
  id: id(n), name: `Artikel ${n}`, quantity: 1, unit: "", category: "Sonstiges", urgent: false,
  lastModified: "2026-12-06T08:00:00Z", addedByClaude: false, ...over,
});
export const completed = (n: number, over: Doc = {}): Doc => ({
  id: id(n, "C0DE0000"), name: `Erledigt ${n}`, completedAt: "2026-12-05T08:00:00Z", lastModified: "2026-12-05T08:00:00Z", ...over,
});
export const due = (n: number, over: Doc = {}): Doc => ({ name: `Fällig ${n}`, dueSince: "2026-12-04T00:00:00Z", ...over });
export const empty = (over: Doc = {}): Doc => ({
  version: 1, generatedAt: "2026-12-06T09:00:00Z", stores: [], items: [], recentlyCompleted: [], dueSoon: [], ...over,
});
export const many = <X>(count: number, make: (n: number) => X): X[] => Array.from({ length: count }, (_, index) => make(index + 1));

// Die vier Listen mit dem Namen ihrer Eintragsart im Schema.
export const LISTS = [["stores", "store"], ["items", "item"], ["recentlyCompleted", "completedItem"], ["dueSoon", "dueItem"]] as const;
