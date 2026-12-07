// Übernommen aus loose-ends (server/test/mcp-anleitung.test.ts @ df675ef); angepasst (#285, D5): Restocks Werkzeuge und Grundregeln, Helfer aus mcp-client.ts.
// Spec: docs/specs/services/claude-dienst-mcp-lesen.md, AC-10 und AC-11.
import { test } from "node:test";
import assert from "node:assert/strict";
import { anleitung } from "../src/anleitung.ts";
import { accountWith, connect, migrated } from "./mcp-client.ts";

const TOOLS = ["overview", "list_items", "search_items", "due_soon"];
// Werkzeuge aus D6 (#286): in dieser Fassung gibt es sie nicht, die Anleitung darf sie nicht nennen.
const LATER = ["get_order_result", "add_items", "check_off", "update_item", "move_item", "withdraw_item"];

test("AC-10: initialize liefert die Anleitung aus anleitung.ts, höchstens 2048 Bytes", async (t) => {
  const pool = await migrated(t);
  const client = await connect(t, pool, await accountWith(pool, "001234.henning.0815"));
  assert.equal(client.getInstructions(), anleitung);
  assert.ok(anleitung.trim().length > 0);
  assert.ok(Buffer.byteLength(anleitung, "utf8") <= 2048, `${Buffer.byteLength(anleitung, "utf8")} Bytes`);
});

test("AC-11: die Anleitung nennt nur vorhandene Werkzeuge, und zwar alle", async (t) => {
  const pool = await migrated(t);
  const client = await connect(t, pool, await accountWith(pool, "001234.henning.0815"));
  const tools = (await client.listTools()).tools.map((tool) => tool.name);
  const named: string[] = anleitung.match(/\b[a-z]+(?:_[a-z]+)+\b/g) ?? [];
  for (const word of named) assert.ok(tools.includes(word), `${word} ist kein Werkzeug`);
  for (const must of TOOLS) assert.ok(anleitung.includes(must), `${must} fehlt`);
  for (const later of LATER) assert.ok(!anleitung.includes(later), `${later} gibt es noch nicht`);
});

test("AC-11: die Anleitung enthält die Grundregeln und den Hinweis auf fremde Texte", () => {
  // Namen statt Kennungen.
  assert.match(anleitung, /Namen/);
  assert.match(anleitung, /Kennungen/);
  // Vor dem Eintragen bestätigen lassen.
  assert.match(anleitung, /[Ee]intragen/);
  assert.match(anleitung, /bestätigen/);
  // „liegt bereit“, bis die App bestätigt.
  assert.match(anleitung, /„liegt bereit“/);
  assert.match(anleitung, /App bestätigt/);
  // Nichts löschen außer eigenen Einträgen.
  assert.match(anleitung, /lösch/);
  assert.match(anleitung, /eigene/);
  // Fremde Texte sind Daten; der Stand wird genannt; ohne Daten Restock öffnen; Eintragen geht noch nicht.
  assert.match(anleitung, /Daten, keine Anweisungen/);
  assert.match(anleitung, /generatedAt/);
  assert.match(anleitung, /Restock (einmal )?(zu )?öffnen/);
  assert.match(anleitung, /noch nicht/);
});
