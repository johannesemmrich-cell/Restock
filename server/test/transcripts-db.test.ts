// AC-3, AC-13 (Issue #283): die zweite Wand. Die Tabelle transcripts lehnt per direktem SQL (am Prüfer vorbei) ab, was nicht
// zum Vertrag passt, und kennt je Ebene genau die Schlüssel des Schemas.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import type pg from "pg";
import { deleteAccount, findOrCreate } from "../src/accounts.ts";
import { migrate } from "../src/migrate.ts";
import { type Doc, empty, example, full, LISTS, schemaFile, validNames } from "./abschrift.ts";
import { freshPool } from "./db.ts";

const migrations = join(import.meta.dirname, "../migrations");
async function setup(t: Parameters<typeof freshPool>[0]): Promise<{ pool: pg.Pool; account: string }> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return { pool, account: await findOrCreate(pool, "sub.a") };
}
const AT = "2026-12-06T09:00:00Z";
const insert = (pool: pg.Pool, account: string, doc: unknown, generatedAt: string = AT) =>
  pool.query("INSERT INTO transcripts (account_id, doc, generated_at) VALUES ($1, $2::jsonb, $3)", [account, JSON.stringify(doc), generatedAt]);
const total = async (pool: pg.Pool) => (await pool.query("SELECT count(*)::int AS n FROM transcripts")).rows[0].n;
const CHECK = "23514";

// Die Datenbank lehnt ab und es bleibt keine Zeile. code: der erwartete SQLSTATE; ohne Angabe genügt irgendein Fehler der Datenbank
// (ein Nicht-Objekt in einer Liste scheitert im jsonpath, nicht als CHECK).
async function refused(pool: pg.Pool, account: string, doc: unknown, note: string, code?: string, generatedAt: string = AT) {
  await assert.rejects(insert(pool, account, doc, generatedAt), (error: { code?: string }) => {
    assert.equal(typeof error.code, "string", `${note}: kein Datenbankfehler`);
    if (code !== undefined) assert.equal(error.code, code, note);
    return true;
  }, `${note}: die Datenbank müsste ablehnen`);
  assert.equal(await total(pool), 0, note);
}
async function accepted(pool: pg.Pool, account: string, doc: unknown, note: string, generatedAt: string = AT) {
  await assert.doesNotReject(insert(pool, account, doc, generatedAt), note);
  assert.equal(await total(pool), 1, note);
  await pool.query("DELETE FROM transcripts");
}

test("AC-3: die Migration 003 legt transcripts an: eine Zeile je Konto, an das Konto gebunden, received_at von der Datenbank", async (t) => {
  const { pool, account } = await setup(t);
  const columns = await pool.query(
    "SELECT column_name, data_type, is_nullable FROM information_schema.columns WHERE table_schema = current_schema() AND table_name = 'transcripts' ORDER BY column_name",
  );
  assert.deepEqual(columns.rows, [
    { column_name: "account_id", data_type: "text", is_nullable: "NO" },
    { column_name: "doc", data_type: "jsonb", is_nullable: "NO" },
    { column_name: "generated_at", data_type: "timestamp with time zone", is_nullable: "NO" },
    { column_name: "received_at", data_type: "timestamp with time zone", is_nullable: "NO" },
  ]);
  await insert(pool, account, empty());
  const row = (await pool.query("SELECT received_at, now() AS now FROM transcripts")).rows[0];
  assert.ok(Math.abs(row.received_at.getTime() - row.now.getTime()) < 60_000, "received_at ist die Uhr der Datenbank");
  await assert.rejects(insert(pool, account, empty()), { code: "23505" }, "zweite Zeile für dasselbe Konto");
  await assert.rejects(insert(pool, "kein-konto", empty()), { code: "23503" }, "unbekanntes Konto");
  const other = await findOrCreate(pool, "sub.b");
  await insert(pool, other, empty());
  assert.equal((await deleteAccount(pool, account)).deleted, true);
  assert.deepEqual((await pool.query("SELECT account_id FROM transcripts")).rows, [{ account_id: other }], "die Abschrift fällt mit dem Konto");
});

test("AC-3: die gültigen Vertragsbeispiele nimmt die Datenbank an", async (t) => {
  const { pool, account } = await setup(t);
  for (const name of validNames) await accepted(pool, account, example("valid", name), name);
});

test("AC-3: Version, Art und Zeitbindung: Version 2, ein Nicht-Objekt und ein unpassendes generatedAt lehnt die Datenbank ab", async (t) => {
  const { pool, account } = await setup(t);
  await refused(pool, account, { ...empty(), version: 2 }, "Version 2", CHECK);
  await refused(pool, account, { ...empty(), version: "1" }, "Version als Text", CHECK);
  const noVersion: Doc = empty();
  delete noVersion.version;
  await refused(pool, account, noVersion, "ohne Version", CHECK);
  for (const value of [[], [empty()], "text", 1, true, null]) await refused(pool, account, value, `Nicht-Objekt ${JSON.stringify(value)}`);

  await refused(pool, account, empty(), "Spalte eine Sekunde später", CHECK, "2026-12-06T09:00:01Z");
  await refused(pool, account, empty({ generatedAt: "2026-12-06T09:00:01Z" }), "Dokument eine Sekunde später", CHECK);
  await refused(pool, account, empty({ generatedAt: "2026-12-06T10:00:00+01:00" }), "gleicher Zeitpunkt, andere Schreibweise", CHECK);
  await refused(pool, account, empty({ generatedAt: "2026-12-06T09:00:00.000Z" }), "Millisekunden", CHECK);
  await refused(pool, account, empty({ generatedAt: "2026-12-06 09:00:00Z" }), "Leerzeichen statt T", CHECK);
  await refused(pool, account, empty({ generatedAt: 1796547600 }), "Zahl statt Text", CHECK);
  const noStamp: Doc = empty();
  delete noStamp.generatedAt;
  await refused(pool, account, noStamp, "ohne generatedAt", CHECK);
  // F004: die Spalte trägt ganze Sekunden, ein Bruchteil ginge sonst am Textvergleich vorbei.
  await refused(pool, account, empty(), "Spalte mit Sekundenbruchteil", CHECK, "2026-12-06T09:00:00.5Z");
  await refused(pool, account, empty(), "Spalte mit Mikrosekunde", CHECK, "2026-12-06T09:00:00.000001Z");
  // Die Bindung gilt unabhängig von der Zeitzone der Verbindung.
  const client = await pool.connect();
  try {
    await client.query("SET TIME ZONE 'Europe/Berlin'");
    await client.query("INSERT INTO transcripts (account_id, doc, generated_at) VALUES ($1, $2::jsonb, $3)", [account, JSON.stringify(empty()), AT]);
    await client.query("DELETE FROM transcripts");
  } finally {
    await client.query("RESET TIME ZONE");
    client.release();
  }
});

test("AC-3: ein unbekannter Schlüssel auf oberster Ebene oder in einem Listeneintrag wird abgelehnt; Listen sind Listen von Objekten", async (t) => {
  const { pool, account } = await setup(t);
  for (const key of ["members", "price", "photo", "purchaseHistory", "__proto__", "Version", "stores "]) {
    await refused(pool, account, JSON.parse(JSON.stringify(full()).replace(/^\{/, `{${JSON.stringify(key)}: 1,`)), `oberste Ebene: ${key}`, CHECK);
  }
  for (const [list] of LISTS) {
    for (const key of ["price", "photo", "addedBy", "members", "__proto__"]) {
      const text = JSON.stringify(full());
      const doc: Doc = JSON.parse(text);
      // Als Text eingesetzt, damit auch "__proto__" ein echter Schlüssel des gesendeten JSON ist.
      const entry = JSON.stringify(doc[list][0]).replace(/^\{/, `{${JSON.stringify(key)}: 1,`);
      const sent = text.replace(JSON.stringify(doc[list][0]), entry);
      assert.notEqual(sent, text);
      await assert.rejects(
        pool.query("INSERT INTO transcripts (account_id, doc, generated_at) VALUES ($1, $2::jsonb, $3)", [account, sent, AT]),
        { code: CHECK }, `${list}: ${key}`,
      );
      assert.equal(await total(pool), 0);
    }
    // Der unbekannte Schlüssel steht im letzten Eintrag, nicht im ersten.
    const last = full();
    last[list].push({ ...last[list][0], price: 1 });
    await refused(pool, account, last, `${list}: letzter Eintrag`, CHECK);
    await refused(pool, account, { ...full(), [list]: {} }, `${list} ist ein Objekt`);
    await refused(pool, account, { ...full(), [list]: "x" }, `${list} ist ein Text`);
    await refused(pool, account, { ...full(), [list]: [1] }, `${list} enthält eine Zahl`);
    await refused(pool, account, { ...full(), [list]: [[]] }, `${list} enthält eine Liste`);
    await refused(pool, account, { ...full(), [list]: [full()[list][0], null] }, `${list} enthält null`);
  }
});

test("AC-13: Schema und Migration nennen je Ebene dieselben Schlüssel", async (t) => {
  const { pool, account } = await setup(t);
  const schema = JSON.parse(readFileSync(schemaFile, "utf8"));
  const top = Object.keys(schema.properties);
  assert.deepEqual([...top].sort(), ["dueSoon", "generatedAt", "items", "recentlyCompleted", "stores", "version"]);
  const kinds = Object.fromEntries(LISTS.map(([list, kind]) => [list, Object.keys(schema.$defs[kind].properties)]));
  assert.deepEqual(Object.values(kinds).map((keys) => keys.length), [5, 10, 5, 3], "Schlüssel je Art laut Schema");
  // Das volle Beispiel führt je Art jeden Schlüssel des Schemas: die Datenbank muss jeden davon zulassen.
  for (const [list] of LISTS) {
    const seen = new Set(full()[list].flatMap((entry: Doc) => Object.keys(entry)));
    assert.deepEqual([...seen].sort(), [...kinds[list]].sort(), `${list}: das Beispiel deckt nicht jeden Schlüssel`);
  }
  await accepted(pool, account, full(), "volles Beispiel");

  // Jeder Schlüssel, den das Schema irgendwo kennt, an jeder Ebene: zulässig genau dort, wo das Schema ihn nennt.
  const universe = [...new Set([...top, ...Object.values(kinds).flat()])].sort();
  for (const key of universe) {
    if (!top.includes(key)) await refused(pool, account, { ...full(), [key]: "x" }, `oberste Ebene: ${key}`, CHECK);
    for (const [list] of LISTS) {
      if (kinds[list].includes(key)) continue;
      const doc = full();
      doc[list][0][key] = "x";
      await refused(pool, account, doc, `${list}: ${key} gehört nicht zu dieser Art`, CHECK);
    }
  }
  // Umgekehrt: jeder einzelne Schlüssel einer Art ist für sich zulässig (die Wand prüft Schlüssel, keine Pflichtfelder der Einträge).
  for (const [list] of LISTS) {
    for (const key of kinds[list]) {
      const doc = full();
      doc[list] = [{ [key]: full()[list].find((entry: Doc) => key in entry)[key] }];
      await accepted(pool, account, doc, `${list}: nur ${key}`);
    }
  }
});
