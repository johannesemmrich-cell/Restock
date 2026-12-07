// Neu für Restock (#284, D4, AC-19), ohne Vorlage: hält die Prüfliste der Claude-Anmeldung (docs/claude-anmeldung-pruefliste.md, übernommen
// aus dem Healthy-Habits-Dienst, DOCS/claude-anmeldung-pruefliste.md @ d3888a1) an den Tests dieses Repos fest.
import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";

const testDir = import.meta.dirname;
const LIST = join(testDir, "../../docs/claude-anmeldung-pruefliste.md");
const OPS = "Betrieb (B2)";

// Fehlt die Datei, scheitert jeder Test mit dieser Meldung, nicht mit einem Lesefehler.
function list(): string {
  assert.ok(existsSync(LIST), "docs/claude-anmeldung-pruefliste.md fehlt");
  return readFileSync(LIST, "utf8");
}

// Die nummerierten Tabellenzeilen: Nummer und die letzte Zelle („Hier gesichert“).
function numbered(text: string): { nr: number; secured: string }[] {
  const rows: { nr: number; secured: string }[] = [];
  for (const line of text.split("\n")) {
    const cells = line.split("|").slice(1, -1).map((cell) => cell.trim());
    if (cells.length >= 3 && /^\d+$/.test(cells[0])) rows.push({ nr: Number(cells[0]), secured: cells.at(-1)! });
  }
  return rows;
}

// Verweise der Form `datei.test.ts` › „Testname“ (weitere Namen derselben Datei mit › „…“). Ein Name ohne Datei davor ist ein Fehler.
type Reference = { file: string; names: string[] };
function references(text: string, where: string): Reference[] {
  const found: Reference[] = [];
  for (const match of text.matchAll(/`([\w.-]+\.test\.ts)`|›\s*„([^“]+)“/g)) {
    if (match[1] !== undefined) found.push({ file: match[1], names: [] });
    else {
      assert.ok(found.length > 0, `${where}: Testname „${match[2]}“ ohne Testdatei davor`);
      found.at(-1)!.names.push(match[2]);
    }
  }
  return found;
}

test("pruefliste: 30 nummerierte zeilen, jede mit test, betriebsschritt oder vermerk", () => {
  const rows = numbered(list());
  assert.deepEqual(rows.map((row) => row.nr), Array.from({ length: 30 }, (_, i) => i + 1), "Nummern 1 bis 30, je einmal und in Reihenfolge");
  for (const { nr, secured } of rows) {
    const tests = references(secured, `Nr. ${nr}`);
    assert.ok(tests.length > 0 || secured.includes(OPS), `Nr. ${nr}: weder ein Test noch „${OPS}“`);
    assert.ok(!/B2c/.test(secured), `Nr. ${nr}: nennt B2c der Vorlage statt ${OPS}`);
  }
  // Nr. 30 (Zeitfenster „erstes Konto“) gibt es hier nicht: Vermerk nach E6 und die Gegentests.
  const last = rows[29].secured;
  assert.match(last, /Entfällt/, "Nr. 30 ohne Vermerk „Entfällt“");
  assert.match(last, /E6/, "Nr. 30 ohne Verweis auf E6");
  assert.ok(references(last, "Nr. 30").some((reference) => reference.names.length > 0), "Nr. 30 nennt keinen Gegentest");
});

test("pruefliste: jede genannte testdatei existiert und jeder genannte testname kommt dort vor", () => {
  const text = list();
  let names = 0;
  for (const [index, line] of text.split("\n").entries()) {
    for (const { file, names: wanted } of references(line, `Zeile ${index + 1}`)) {
      const path = join(testDir, file);
      assert.ok(existsSync(path), `Zeile ${index + 1}: server/test/${file} gibt es nicht`);
      const source = readFileSync(path, "utf8");
      for (const name of wanted) {
        assert.ok(source.includes(`test(${JSON.stringify(name)}`), `Zeile ${index + 1}: ${file} hat keinen Test „${name}“`);
        names++;
      }
    }
  }
  assert.ok(names >= 30, `nur ${names} Testnamen genannt: die Liste verweist kaum auf Tests`);
});

test("pruefliste: nennt keine werkzeuge und wege der vorlage", () => {
  const text = list();
  assert.doesNotMatch(text, /delivery_status|\/app\/deliveries|\/app\/transcript/, "Rest aus der Vorlage");
  assert.match(text, /#296/, "kein Verweis auf B2 (#296)");
});
