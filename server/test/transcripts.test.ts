// AC-1 bis AC-5, AC-7, AC-8 (Issue #283) am Prüfer und am Ablegen: checkTranscript, putTranscript, getTranscript gegen echtes Postgres.
import { test } from "node:test";
import assert from "node:assert/strict";
import { join } from "node:path";
import type pg from "pg";
import { findOrCreate } from "../src/accounts.ts";
import { migrate } from "../src/migrate.ts";
import { checkTranscript, getTranscript, putTranscript } from "../src/transcripts.ts";
import { completed, type Doc, due, empty, example, full, id, invalidNames, item, LISTS, many, NOW, stamp, store, storeId, validNames } from "./abschrift.ts";
import { freshPool } from "./db.ts";

const migrations = join(import.meta.dirname, "../migrations");
async function migrated(t: Parameters<typeof freshPool>[0]): Promise<pg.Pool> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return pool;
}
const ok = (doc: unknown, note = "") => assert.equal(checkTranscript(doc, NOW), undefined, note);
const bad = (doc: unknown, note = "") => assert.equal(typeof checkTranscript(doc, NOW), "string", `${note}: müsste abgewiesen werden`);
const row = async (pool: pg.Pool, account: string) =>
  (await pool.query("SELECT doc, generated_at, received_at FROM transcripts WHERE account_id = $1", [account])).rows;
const total = async (pool: pg.Pool) => (await pool.query("SELECT count(*)::int AS n FROM transcripts")).rows[0].n;

test("AC-1, AC-2: jedes gültige Vertragsbeispiel besteht den Prüfer, jedes ungültige nicht", () => {
  assert.deepEqual(validNames, ["transcript-leer.json", "transcript.json"]);
  assert.ok(invalidNames.length >= 9, "ungültige Beispiele fehlen");
  for (const name of validNames) ok(example("valid", name), name);
  for (const name of invalidNames) bad(example("invalid", name), name);
});

test("AC-3: ein unbekannter Schlüssel auf oberster Ebene oder in einem Listeneintrag wird abgewiesen", () => {
  bad({ ...full(), members: [] }, "oberste Ebene");
  for (const [list] of LISTS) {
    const doc = full();
    doc[list][0].price = 1.99;
    bad(doc, list);
  }
  for (const value of [null, [], "x", 1, true, undefined]) bad(value, String(JSON.stringify(value)));
  bad({ ...full(), version: 2 }, "Version 2");
  bad({ ...full(), version: "1" }, "Version als Text");
  for (const key of ["version", "generatedAt", "stores", "items", "recentlyCompleted", "dueSoon"]) {
    const doc = full();
    delete doc[key];
    bad(doc, `ohne ${key}`);
  }
  const withNull = full();
  withNull.items[0].note = null;
  bad(withNull, "null statt weglassen");
});

test("AC-7: Mengengrenzen der vier Listen: genau an der Grenze gültig, eins darüber abgewiesen", () => {
  ok(empty({ stores: many(100, (n) => store(n)) }), "100 Läden");
  bad(empty({ stores: many(101, (n) => store(n)) }), "101 Läden");
  ok(empty({ items: many(2000, (n) => item(n)) }), "2000 Artikel");
  bad(empty({ items: many(2001, (n) => item(n)) }), "2001 Artikel");
  ok(empty({ recentlyCompleted: many(500, (n) => completed(n)) }), "500 erledigte");
  bad(empty({ recentlyCompleted: many(501, (n) => completed(n)) }), "501 erledigte");
  ok(empty({ dueSoon: many(200, (n) => due(n)) }), "200 fällige");
  bad(empty({ dueSoon: many(201, (n) => due(n)) }), "201 fällige");
});

test("AC-7: Textlängen in Unicode-Zeichen: Name 200/201, Notiz 500/501, Einheit 20/21, Kategorie 100/101, Emoji 16/17", () => {
  const withItem = (over: Doc) => empty({ items: [item(1, over)] });
  const withStore = (over: Doc) => empty({ stores: [store(1, over)] });
  for (const sign of ["a", "😀"]) {
    ok(withItem({ name: sign.repeat(200) }), `Name 200 × ${sign}`);
    bad(withItem({ name: sign.repeat(201) }), `Name 201 × ${sign}`);
    ok(withStore({ name: sign.repeat(200) }), `Ladenname 200 × ${sign}`);
    bad(withStore({ name: sign.repeat(201) }), `Ladenname 201 × ${sign}`);
    ok(empty({ recentlyCompleted: [completed(1, { name: sign.repeat(200) })] }));
    bad(empty({ recentlyCompleted: [completed(1, { name: sign.repeat(201) })] }));
    ok(empty({ dueSoon: [due(1, { name: sign.repeat(200) })] }));
    bad(empty({ dueSoon: [due(1, { name: sign.repeat(201) })] }));
    ok(withItem({ note: sign.repeat(500) }), `Notiz 500 × ${sign}`);
    bad(withItem({ note: sign.repeat(501) }), `Notiz 501 × ${sign}`);
    ok(withItem({ unit: sign.repeat(20) }), `Einheit 20 × ${sign}`);
    bad(withItem({ unit: sign.repeat(21) }), `Einheit 21 × ${sign}`);
    ok(withItem({ category: sign.repeat(100) }), `Kategorie 100 × ${sign}`);
    bad(withItem({ category: sign.repeat(101) }), `Kategorie 101 × ${sign}`);
    ok(withStore({ emoji: sign.repeat(16) }), `Emoji 16 × ${sign}`);
    bad(withStore({ emoji: sign.repeat(17) }), `Emoji 17 × ${sign}`);
  }
  bad(withItem({ name: "" }), "leerer Name");
  bad(withItem({ note: "" }), "leere Notiz");
  ok(withItem({ unit: "", category: "" }), "leere Einheit und Kategorie");
  ok(withStore({ emoji: "" }), "leeres Emoji");
});

test("AC-7: Menge über 0 bis 9999, openCount nur ganze Zahl ab 0", () => {
  const quantity = (value: unknown) => empty({ items: [item(1, { quantity: value })] });
  ok(quantity(9999));
  ok(quantity(0.5));
  bad(quantity(0), "Menge 0");
  bad(quantity(9999.0001), "Menge 9999,0001");
  bad(quantity(-1));
  bad(quantity("1"));
  const openCount = (value: unknown) => empty({ stores: [store(1, { openCount: value })] });
  ok(openCount(0));
  ok(openCount(12));
  bad(openCount(-1));
  bad(openCount(1.5));
  bad(openCount("1"));
});

test("AC-8: doppelte Laden- oder Artikelkennungen werden abgewiesen, auch zwischen items und recentlyCompleted", () => {
  bad(empty({ stores: [store(1), store(1, { name: "Zwilling" })] }), "Laden doppelt");
  bad(empty({ items: [item(1), item(1, { name: "Zwilling" })] }), "Artikel doppelt");
  bad(empty({ recentlyCompleted: [completed(1), completed(1)] }), "erledigter Artikel doppelt");
  bad(empty({ items: [item(1)], recentlyCompleted: [completed(2, { id: id(1) })] }), "offen und erledigt mit derselben Kennung");
  ok(empty({ stores: [store(1), store(2)], items: [item(1), item(2)], recentlyCompleted: [completed(1), completed(2)] }), "alles eindeutig");
  // Gleiche Namen sind erlaubt, eine Kennung darf Laden und Artikel zugleich bezeichnen (verschiedene Arten).
  ok(empty({ stores: [store(1, { id: id(1) })], items: [item(1, { name: "Milch" }), item(2, { name: "Milch" })] }));
});

test("AC-8: eine storeID ohne Laden in der Abschrift wird abgewiesen", () => {
  const stores = [store(1)];
  ok(empty({ stores, items: [item(1, { storeID: storeId(1) })], recentlyCompleted: [completed(1, { storeID: storeId(1) })], dueSoon: [due(1, { storeID: storeId(1) })] }));
  bad(empty({ stores, items: [item(1, { storeID: storeId(2) })] }), "Artikel");
  bad(empty({ stores, recentlyCompleted: [completed(1, { storeID: storeId(2) })] }), "erledigter Artikel");
  bad(empty({ stores, dueSoon: [due(1, { storeID: storeId(2) })] }), "fälliger Nachkauf");
  bad(empty({ items: [item(1, { storeID: storeId(1) })] }), "gar kein Laden");
});

test("AC-8: jeder Zeitpunkt ist ein echter Kalenderzeitpunkt", () => {
  const spots: [string, (value: string) => Doc][] = [
    ["generatedAt", (value) => empty({ generatedAt: value })],
    ["lastModified", (value) => empty({ items: [item(1, { lastModified: value })] })],
    ["lastModified (erledigt)", (value) => empty({ recentlyCompleted: [completed(1, { lastModified: value })] })],
    ["completedAt", (value) => empty({ recentlyCompleted: [completed(1, { completedAt: value })] })],
    ["dueSince", (value) => empty({ dueSoon: [due(1, { dueSince: value })] })],
  ];
  const impossible = [
    "2026-02-30T00:00:00Z", "2026-02-29T00:00:00Z", "2026-04-31T10:00:00Z", "2026-13-01T00:00:00Z", "2026-00-10T00:00:00Z",
    "2026-01-00T00:00:00Z", "2026-01-32T00:00:00Z", "2026-01-01T24:00:00Z", "2026-01-01T00:60:00Z", "2026-01-01T00:00:60Z",
    "1969-12-31T23:59:59Z", "0000-01-01T00:00:00Z",
  ];
  const possible = ["2024-02-29T12:00:00Z", "2026-02-28T23:59:59Z", "1970-01-01T00:00:00Z", "2026-12-06T00:00:00Z"];
  for (const [name, make] of spots) {
    for (const value of impossible) bad(make(value), `${name} ${value}`);
    for (const value of possible) ok(make(value), `${name} ${value}`);
  }
});

test("AC-8: generatedAt darf höchstens 15 Minuten nach der Dienstuhr liegen; nichts wird nachgerechnet", () => {
  const minutes = (n: number) => n * 60_000;
  ok(empty({ generatedAt: stamp(NOW) }), "jetzt");
  ok(empty({ generatedAt: stamp(NOW + minutes(15)) }), "genau 15 Minuten voraus");
  bad(empty({ generatedAt: stamp(NOW + minutes(15) + 1000) }), "15 Minuten und eine Sekunde voraus");
  bad(empty({ generatedAt: stamp(NOW + minutes(24 * 60)) }), "einen Tag voraus");
  ok(empty({ generatedAt: "2020-01-01T00:00:00Z" }), "weit zurück ist gültig");
  // Die Uhr ist ein Argument: dieselbe Abschrift ist später gültig.
  const later = empty({ generatedAt: stamp(NOW + minutes(60)) });
  assert.equal(typeof checkTranscript(later, NOW), "string");
  assert.equal(checkTranscript(later, NOW + minutes(45)), undefined);
  // Nicht geprüft: openCount, lastModified nach generatedAt, erledigt vor mehr als 7 Tagen, in der Zukunft liegende andere Zeitpunkte.
  ok(empty({ stores: [store(1, { openCount: 99 })] }), "falsches openCount");
  ok(empty({ items: [item(1, { lastModified: "2030-01-01T00:00:00Z" })] }), "lastModified nach generatedAt");
  ok(empty({ recentlyCompleted: [completed(1, { completedAt: "2026-01-01T00:00:00Z" })] }), "älter als 7 Tage");
});

test("AC-7: der Grund von checkTranscript nennt nie Inhalte der Abschrift", () => {
  const cases = [
    empty({ items: [item(1, { name: "GEHEIM".repeat(40) })] }),
    empty({ items: [item(1, { name: "GEHEIM" }), item(1, { name: "GEHEIM" })] }),
    empty({ items: [item(1, { name: "GEHEIM", storeID: storeId(9) })] }),
    empty({ items: [item(1, { name: "GEHEIM", GEHEIMFELD: 1 })] }),
  ];
  for (const doc of cases) {
    const reason = checkTranscript(doc, NOW);
    assert.equal(typeof reason, "string");
    assert.ok(!reason!.includes("GEHEIM"), reason!);
  }
});

test("AC-1, AC-4: putTranscript legt ab (stored), getTranscript gibt das Dokument unverändert zurück", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  assert.equal(await getTranscript(pool, account), undefined, "noch keine Abschrift");
  const doc = full();
  assert.equal(await putTranscript(pool, account, doc, NOW), "stored");
  assert.deepEqual(await getTranscript(pool, account), full());
  const rows = await row(pool, account);
  assert.equal(rows.length, 1);
  assert.deepEqual(rows[0].doc, full());
  assert.equal(rows[0].generated_at.toISOString(), "2026-12-06T09:00:00.000Z");
  assert.equal(await getTranscript(pool, "kein-konto"), undefined);
});

test("AC-4: älter oder gleich alt ändert nichts (stale, auch received_at nicht), neuer ersetzt", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const first = empty({ generatedAt: "2026-12-06T09:00:00Z", stores: [store(1, { name: "Erster" })] });
  assert.equal(await putTranscript(pool, account, first, NOW), "stored");
  const [before] = await row(pool, account);

  const same = empty({ generatedAt: "2026-12-06T09:00:00Z", stores: [store(1, { name: "Gleich alt" })] });
  const older = empty({ generatedAt: "2026-12-06T08:59:59Z", stores: [store(1, { name: "Älter" })] });
  assert.equal(await putTranscript(pool, account, same, NOW), "stale");
  assert.equal(await putTranscript(pool, account, older, NOW), "stale");
  const [after] = await row(pool, account);
  assert.deepEqual(after.doc, first);
  assert.equal(after.received_at.getTime(), before.received_at.getTime(), "received_at bleibt");

  const newer = empty({ generatedAt: "2026-12-06T09:00:01Z", stores: [store(1, { name: "Neuer" })] });
  assert.equal(await putTranscript(pool, account, newer, NOW), "stored");
  assert.deepEqual(await getTranscript(pool, account), newer);
  assert.equal(await total(pool), 1, "nie mehr als eine Zeile je Konto");
});

test("AC-2: ein ungültiges Dokument ist invalid, es entsteht keine Zeile und die vorhandene bleibt", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  for (const name of invalidNames) assert.equal(await putTranscript(pool, account, example("invalid", name), NOW), "invalid", name);
  assert.equal(await putTranscript(pool, account, empty({ generatedAt: stamp(NOW + 16 * 60_000) }), NOW), "invalid", "zu weit voraus");
  assert.equal(await total(pool), 0);

  assert.equal(await putTranscript(pool, account, full(), NOW), "stored");
  const [before] = await row(pool, account);
  const broken = { ...empty({ generatedAt: "2026-12-06T11:00:00Z" }), price: 1 };
  assert.equal(await putTranscript(pool, account, broken, NOW), "invalid");
  const [after] = await row(pool, account);
  assert.deepEqual(after, before);
});

test("AC-5: zwei Konten sehen je nur die eigene Abschrift", async (t) => {
  const pool = await migrated(t);
  const a = await findOrCreate(pool, "sub.a");
  const b = await findOrCreate(pool, "sub.b");
  const docA = empty({ stores: [store(1, { name: "Laden von A" })] });
  const docB = empty({ generatedAt: "2026-12-06T10:00:00Z", stores: [store(2, { name: "Laden von B" })] });
  assert.equal(await putTranscript(pool, a, docA, NOW), "stored");
  assert.equal(await putTranscript(pool, b, docB, NOW), "stored");
  assert.deepEqual(await getTranscript(pool, a), docA);
  assert.deepEqual(await getTranscript(pool, b), docB);
  assert.equal(await total(pool), 2);
});

test("AC-4: gleichzeitige Aufrufe hinterlassen eine Zeile mit dem größten generatedAt", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const base = Date.parse("2026-12-06T09:00:00Z");
  for (let round = 0; round < 5; round++) {
    const docs = many(12, (n) => empty({ generatedAt: stamp(base + (round * 100 + n) * 1000), stores: [store(n)] }));
    const shuffled = [...docs].sort(() => Math.random() - 0.5);
    const results = await Promise.all(shuffled.map((doc) => putTranscript(pool, account, doc, NOW)));
    assert.ok(results.every((result) => result === "stored" || result === "stale"), results.join(","));
    assert.ok(results.includes("stored"));
    assert.deepEqual(await getTranscript(pool, account), docs[docs.length - 1], `Runde ${round}`);
    assert.equal(await total(pool), 1);
  }
});

test("AC-1: gespeichert wird das geprüfte Dokument, Sonderzeichen und Emoji bleiben erhalten", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const doc = empty({
    stores: [store(1, { name: "Bäckerei „Müller“ & Söhne", emoji: "🥐" })],
    items: [item(1, { name: "Crème fraîche 😋", note: "Zeile 1\nZeile 2\t\"zitiert\" \\ ' ; --", storeID: storeId(1), quantity: 0.25 })],
  });
  assert.equal(await putTranscript(pool, account, doc, NOW), "stored");
  assert.deepEqual(await getTranscript(pool, account), doc);
});
