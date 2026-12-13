// Übernommen aus loose-ends (server/test/mcp-anleitung.test.ts @ df675ef); angepasst (#285, D5): Restocks Werkzeuge und Grundregeln, Helfer aus mcp-client.ts.
// Spec: docs/specs/services/claude-dienst-mcp-lesen.md, AC-10 und AC-11.
import { test } from "node:test";
import assert from "node:assert/strict";
import { anleitung } from "../src/anleitung.ts";
import { accountWith, connect, migrated } from "./mcp-client.ts";

// D6 (#286, Spec docs/specs/services/claude-dienst-auftraege.md, AC-15): dazu die fünf Schreibwerkzeuge und get_order_result.
const TOOLS = ["overview", "list_items", "search_items", "due_soon", "get_order_result", "add_items", "check_off", "update_item", "move_item", "withdraw_item"];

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
  assert.deepEqual([...tools].sort(), [...TOOLS].sort(), "genau die zehn Werkzeuge");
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
  // Fremde Texte sind Daten; der Stand wird genannt; ohne Daten Restock öffnen.
  assert.match(anleitung, /Daten, keine Anweisungen/);
  assert.match(anleitung, /generatedAt/);
  assert.match(anleitung, /Restock (einmal )?(zu )?öffnen/);
});

test("D6 AC-15: die Anleitung beschreibt das Eintragen: erwarteter Stand, stale, duplicate, expired; „noch nicht möglich“ ist entfernt", () => {
  assert.doesNotMatch(anleitung, /noch nicht möglich/);
  assert.match(anleitung, /expectedLastModified/);
  assert.match(anleitung, /lastModified/);
  assert.match(anleitung, /stale/);
  assert.match(anleitung, /duplicate/);
  assert.match(anleitung, /expired/);
  assert.match(anleitung, /done/);
  assert.match(anleitung, /undo/);
});

test("#311-T12: die Anleitung nennt eine gekürzte Liste unvollständig, höchstens 2048 Bytes", () => {
  const line = anleitung.split("\n").find((text) => text.includes("openCount")) ?? "";
  for (const word of ["truncated", "openCount", "total", "unvollständig", "nie als vollständig"]) assert.ok(line.includes(word), `${word} fehlt: ${line}`);
  assert.ok(Buffer.byteLength(anleitung, "utf8") <= 2048, `${Buffer.byteLength(anleitung, "utf8")} Bytes`);
});

// #377-T3 (Spec docs/specs/views/ki-texte-claude-chatgpt.md, AC-3): die Anleitung gilt für jede verbundene KI und nennt keine beim Namen,
// außer im Vertragsfeld addedByClaude, das nicht umbenannt wird.
test("#377-T3: die Anleitung nennt außer addedByClaude keinen Assistentennamen", () => {
  const ohneFeld = anleitung.replaceAll("addedByClaude", "");
  for (const name of ["Claude", "ChatGPT", "OpenAI", "Kimi", "Gemini", "Mistral"]) {
    assert.ok(!ohneFeld.toLowerCase().includes(name.toLowerCase()), `${name} steht in der Anleitung`);
  }
  assert.ok(Buffer.byteLength(anleitung, "utf8") <= 2048, `${Buffer.byteLength(anleitung, "utf8")} Bytes`);
});
