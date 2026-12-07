// Spec: docs/specs/services/claude-dienst-auftraege.md, AC-5 bis AC-9, AC-12, AC-13, AC-17. Die Schreibwerkzeuge und
// get_order_result über einen echten MCP-Client im Prozess gegen echtes Postgres; die Vertragsbeispiele sind die Testfälle.
import { test } from "node:test";
import assert from "node:assert/strict";
import type pg from "pg";
import type { Waker } from "../src/apns.ts";
import { claimOrder, putResult } from "../src/orders.ts";
import { id, NOW, storeId, type Doc } from "./abschrift.ts";
import { DAY, DEVICE, load, MINUTE, names, STAMP } from "./auftrag.ts";
import { accountWith, call, connectAs, json, migrated, noData, refused, type T } from "./mcp-client.ts";

const HENNING = "001234.henning.0815";
const ANNA = "001234.anna.0815";
const READ = ["due_soon", "get_order_result", "list_items", "overview", "search_items"];
const WRITE = ["add_items", "check_off", "move_item", "update_item", "withdraw_item"];
const INVALID = "Eingabe ungültig. Kennungen und lastModified unverändert aus list_items oder search_items übernehmen.";
const UNKNOWN = "Auftrag nicht gefunden.";
const UNAVAILABLE = "Der Dienst ist gerade nicht erreichbar. Bitte später noch einmal versuchen.";
const UUID = /^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$/;
const ITEM = { itemID: id(1), expectedLastModified: STAMP };

const orders = async (pool: pg.Pool) => (await pool.query("SELECT id, account_id, doc, kind, created_at FROM orders ORDER BY created_at, id")).rows;
async function world(t: T, waker?: Waker) {
  const pool = await migrated(t);
  const clock = { ms: NOW };
  const woken: string[] = [];
  const counting: Waker = { wake: async (account) => void woken.push(account) };
  const henning = await accountWith(pool, HENNING);
  const client = await connectAs(t, pool, { account: henning }, () => clock.ms, undefined, waker ?? counting);
  return { pool, clock, woken, henning, client };
}
// Die Argumente, mit denen Claude den Auftrag eines Vertragsbeispiels auslöst.
function argsFor(doc: Doc): [string, Doc] {
  const { itemID, expectedLastModified } = doc;
  if (doc.kind === "add_items") return ["add_items", { lines: doc.lines.map((line: Doc) => line.text), ...(doc.storeID === undefined ? {} : { storeID: doc.storeID }) }];
  if (doc.kind === "check_off") return ["check_off", { itemID, expectedLastModified }];
  if (doc.kind === "uncheck") return ["check_off", { itemID, expectedLastModified, undo: true }];
  if (doc.kind === "update_item") return ["update_item", { itemID, expectedLastModified, fields: doc.fields }];
  if (doc.kind === "move_item") return ["move_item", { itemID, expectedLastModified, storeID: doc.storeID }];
  return ["withdraw_item", { itemID, expectedLastModified }];
}

test("AC-5: die Werkzeugliste nennt genau zehn Werkzeuge; fünf schreiben, keines ist zerstörend", async (t) => {
  const { client } = await world(t);
  const tools = (await client.listTools()).tools;
  assert.deepEqual(tools.map((tool) => tool.name).sort(), [...READ, ...WRITE].sort());
  for (const tool of tools) {
    const write = WRITE.includes(tool.name);
    assert.equal(tool.annotations?.readOnlyHint, !write, `${tool.name}: readOnlyHint`);
    if (write) assert.equal(tool.annotations?.destructiveHint, false, `${tool.name}: destructiveHint`);
    assert.ok((tool.description ?? "").length > 20, `${tool.name} ohne Beschreibung`);
  }
});

test("AC-6: jedes Schreibwerkzeug speichert genau den Auftrag seines Vertragsbeispiels und antwortet mit Kennung und pending", async (t) => {
  const { pool, client, henning, woken, clock } = await world(t);
  const examples = names("valid", "order");
  assert.deepEqual([...new Set(examples.map((name) => load("valid", name).kind))].sort(),
    ["add_items", "check_off", "move_item", "uncheck", "update_item", "withdraw_item"], "die Beispiele decken alle sechs Arten ab");
  for (const [index, name] of examples.entries()) {
    const expected = load("valid", name);
    const [tool, args] = argsFor(expected);
    clock.ms = NOW + index * 1000;
    const answer = await json(client, tool, args);
    const stored = (await orders(pool))[index];
    assert.equal(stored.account_id, henning, name);
    assert.equal(stored.created_at.getTime(), clock.ms, `${name}: created_at ist die Uhr des Dienstes`);
    assert.match(stored.id, UUID, name);
    assert.deepEqual(Object.keys(answer).sort(), expected.kind === "add_items" ? ["lines", "orderID", "state"] : ["orderID", "state"], name);
    assert.equal(answer.orderID, stored.id);
    assert.equal(answer.state, "pending");
    // Bis auf die vom Dienst vergebenen Kennungen gleicht das gespeicherte Dokument dem Beispiel.
    const doc: Doc = { ...stored.doc, id: expected.id };
    if (expected.kind === "add_items") {
      const ids = stored.doc.lines.map((line: Doc) => line.id);
      for (const lineID of ids) assert.match(lineID, UUID);
      assert.equal(new Set([...ids, stored.id]).size, ids.length + 1, "jede Kennung ist eigen");
      assert.deepEqual(answer.lines, stored.doc.lines.map((line: Doc) => ({ lineID: line.id, text: line.text })), "Zeilen in der Reihenfolge der Eingabe");
      doc.lines = stored.doc.lines.map((line: Doc, n: number) => ({ ...line, id: expected.lines[n].id }));
    }
    assert.deepEqual(doc, expected, name);
  }
  assert.equal((await orders(pool)).length, examples.length);
  assert.deepEqual(woken, examples.map(() => henning), "AC-13: je Auftrag ein Weckruf für das Konto des Tokens");
});

test("AC-6: Kennungen in Kleinbuchstaben werden angenommen und groß gespeichert", async (t) => {
  const { pool, client } = await world(t);
  await json(client, "move_item", { itemID: id(1).toLowerCase(), expectedLastModified: STAMP, storeID: storeId(2).toLowerCase() });
  await json(client, "add_items", { lines: ["Milch"], storeID: storeId(1).toLowerCase() });
  // Beide Aufträge tragen dieselbe Uhrzeit: nach der Art suchen, nicht nach der Reihenfolge.
  const rows = await orders(pool);
  const move = rows.find((row) => row.kind === "move_item");
  const add = rows.find((row) => row.kind === "add_items");
  assert.equal(move.doc.itemID, id(1));
  assert.equal(move.doc.storeID, storeId(2));
  assert.equal(add.doc.storeID, storeId(1));
});

test("AC-7: was die Form des Vertrags verletzt, ergibt den festen Satz und speichert nichts", async (t) => {
  const { pool, client, woken } = await world(t);
  const cases: [string, Doc][] = [
    ["add_items", { lines: [] }],
    ["add_items", { lines: Array.from({ length: 51 }, (_, n) => `Artikel ${n}`) }],
    ["add_items", { lines: ["Milch", "   "] }],
    ["add_items", { lines: ["x".repeat(201)] }],
    ["add_items", { lines: ["Mi\u0000lch"] }],
    ["add_items", { lines: ["Milch"], storeID: "kein-laden" }],
    ["check_off", { ...ITEM, itemID: "1" }],
    ["check_off", { ...ITEM, itemID: `${id(1)}0` }],
    ["check_off", { ...ITEM, expectedLastModified: "2026-12-05T18:12:40.000Z" }],
    ["check_off", { ...ITEM, expectedLastModified: "2026-02-30T18:12:40Z", undo: true }],
    ["update_item", { ...ITEM, fields: {} }],
    ["update_item", { ...ITEM, fields: { quantity: 0 } }],
    ["update_item", { ...ITEM, fields: { quantity: 10000 } }],
    ["update_item", { ...ITEM, fields: { unit: "x".repeat(21) } }],
    ["update_item", { ...ITEM, fields: { note: "x".repeat(501) } }],
    ["move_item", { ...ITEM, storeID: "Lidl" }],
    // Vier Ligaturen ﬀ würden mit toUpperCase zu acht F: keine UUID, auch wenn sie danach so aussähe.
    ["move_item", { ...ITEM, storeID: `${"\ufb00".repeat(4)}-0000-4000-8000-000000000001` }],
    ["check_off", { ...ITEM, itemID: `${"\ufb00".repeat(4)}-0000-4000-8000-000000000001` }],
    ["add_items", { lines: ["Milch"], storeID: `${"\ufb00".repeat(4)}-0000-4000-8000-000000000001` }],
    ["withdraw_item", { ...ITEM, expectedLastModified: "gestern" }],
  ];
  for (const [tool, args] of cases) await refused(client, tool, args, INVALID);
  assert.deepEqual(await orders(pool), [], "keine Ablehnung speichert");
  assert.deepEqual(woken, [], "keine Ablehnung weckt");
  // Die Grenzen selbst sind erlaubt: 50 Zeilen, 200 Emoji, Menge 9999, 20 und 500 Zeichen.
  await json(client, "add_items", { lines: Array.from({ length: 50 }, (_, n) => `Artikel ${n}`) });
  await json(client, "add_items", { lines: ["🍝".repeat(200)] });
  await json(client, "update_item", { ...ITEM, fields: { quantity: 9999, unit: "x".repeat(20), note: "x".repeat(500) } });
  await json(client, "update_item", { ...ITEM, fields: { note: "" } });
  assert.equal((await orders(pool)).length, 4);
});

test("AC-7: ein unbekanntes Argument oder ein falscher Typ wird abgewiesen, ohne zu speichern", async (t) => {
  const { pool, client, henning, woken } = await world(t);
  const cases: [string, Doc][] = [
    ["add_items", { lines: ["Milch"], account: henning }],
    ["add_items", { lines: "Milch" }],
    ["add_items", { lines: [1, 2] }],
    ["add_items", {}],
    ["check_off", { ...ITEM, undo: "ja" }],
    ["check_off", { itemID: id(1) }],
    ["update_item", { ...ITEM, fields: { name: "Hafermilch" } }],
    ["update_item", { ...ITEM, fields: { price: 1.99 } }],
    ["update_item", { ...ITEM, fields: { quantity: "2" } }],
    ["update_item", { ...ITEM, quantity: 2 }],
    ["move_item", { ...ITEM }],
    ["withdraw_item", { ...ITEM, storeID: storeId(1) }],
    ["get_order_result", {}],
    ["get_order_result", { orderID: 1 }],
  ];
  for (const [tool, args] of cases) await noData(client, tool, args);
  assert.deepEqual(await orders(pool), []);
  assert.deepEqual(woken, []);
});

test("AC-7: ohne Konto im Token speichert kein Werkzeug", async (t) => {
  const pool = await migrated(t);
  for (const extra of [undefined, {}, { account: "" }, { account: 7 }]) {
    const client = await connectAs(t, pool, extra);
    for (const name of names("valid", "order")) {
      const answer = await call(client, ...argsFor(load("valid", name)));
      assert.equal(answer.isError, true);
    }
    assert.equal((await call(client, "get_order_result", { orderID: id(1) })).isError, true);
  }
  assert.deepEqual(await orders(pool), []);
});

test("AC-8: get_order_result zeigt pending, dann done mit den Zeilen; der Text des Auftrags steht nie in der Antwort", async (t) => {
  const { pool, client, henning } = await world(t);
  const { orderID } = await json(client, "add_items", { lines: ["500 g Hackfleisch", "Milch"] });
  assert.deepEqual(await json(client, "get_order_result", { orderID }), { orderID, kind: "add_items", state: "pending" });
  assert.deepEqual(await json(client, "get_order_result", { orderID: orderID.toLowerCase() }), { orderID, kind: "add_items", state: "pending" }, "Kleinschreibung");
  await claimOrder(pool, henning, DEVICE, NOW);
  assert.equal((await json(client, "get_order_result", { orderID })).state, "pending", "auch während ein Gerät ihn hält");
  const result: Doc = { ...load("valid", "result-add_items.json"), orderID };
  assert.equal(await putResult(pool, henning, DEVICE, result, NOW), "stored");
  const answer = await call(client, "get_order_result", { orderID });
  assert.deepEqual(JSON.parse(answer.text), { orderID, kind: "add_items", state: "done", lines: result.lines });
  assert.ok(!answer.text.includes("Hackfleisch") && !answer.text.includes("Milch"), "der Text des Auftrags geht nie zurück");
});

test("AC-8: rejected nennt Grund und Artikel; done eines einzelnen Artikels nennt ihn", async (t) => {
  const { pool, client, henning } = await world(t);
  for (const name of ["result-stale.json", "result-missing.json", "result-invalid.json", "result-check_off.json"]) {
    const { orderID } = await json(client, "check_off", ITEM);
    await claimOrder(pool, henning, DEVICE, NOW);
    const result: Doc = { ...load("valid", name), orderID };
    assert.equal(await putResult(pool, henning, DEVICE, result, NOW), "stored", name);
    const { outcome, ...rest } = result;
    assert.deepEqual(await json(client, "get_order_result", { orderID }), { ...rest, kind: "check_off", state: outcome }, name);
  }
});

test("AC-8: eine unbekannte Kennung und ein Text, der keine UUID ist, ergeben denselben festen Satz", async (t) => {
  const { client } = await world(t);
  for (const orderID of [id(9, "0D0E0000"), "abc", "", "' OR 1=1 --", "x".repeat(36)]) {
    await refused(client, "get_order_result", { orderID }, UNKNOWN);
  }
});

test("AC-9: nach 7 Tagen ohne Ergebnis meldet get_order_result expired, vorher pending; ein Ergebnis bleibt", async (t) => {
  const { pool, client, henning, clock } = await world(t);
  const first = (await json(client, "check_off", ITEM)).orderID;
  await claimOrder(pool, henning, DEVICE, NOW);
  const second = (await json(client, "withdraw_item", ITEM)).orderID;
  await putResult(pool, henning, DEVICE, { orderID: first, outcome: "done", itemID: id(1) }, NOW + MINUTE);
  clock.ms = NOW + 7 * DAY - 1000;
  assert.equal((await json(client, "get_order_result", { orderID: second })).state, "pending");
  clock.ms = NOW + 7 * DAY;
  assert.deepEqual(await json(client, "get_order_result", { orderID: second }), { orderID: second, kind: "withdraw_item", state: "expired" });
  assert.equal((await json(client, "get_order_result", { orderID: first })).state, "done");
  assert.equal(await claimOrder(pool, henning, DEVICE, clock.ms), undefined, "ein verfallener Auftrag wird nicht mehr ausgegeben");
});

test("AC-12: ein zweites Konto sieht den Auftrag nicht, und kein Aufruf legt eine Zeile für das andere Konto an", async (t) => {
  const { pool, client, henning } = await world(t);
  const anna = await accountWith(pool, ANNA);
  const annaClient = await connectAs(t, pool, { account: anna });
  const { orderID } = await json(client, "add_items", { lines: ["Milch"] });
  await refused(annaClient, "get_order_result", { orderID }, UNKNOWN);
  assert.equal(await claimOrder(pool, anna, DEVICE, NOW), undefined);
  await json(annaClient, "check_off", ITEM);
  const rows = await orders(pool);
  assert.deepEqual(rows.map((row) => [row.account_id, row.kind]).sort(), [[anna, "check_off"], [henning, "add_items"]].sort());
  await refused(client, "get_order_result", { orderID: rows.find((row) => row.account_id === anna).id }, UNKNOWN);
});

test("AC-13: ein Waker, der scheitert oder hängt, ändert weder Antwort noch Auftrag", async (t) => {
  const failing = await world(t, { wake: async () => { throw new Error("apns down"); } });
  const { orderID } = await json(failing.client, "check_off", ITEM);
  assert.equal((await orders(failing.pool))[0].id, orderID);
  const throwing = await world(t, { wake: () => { throw new Error("sync"); } });
  assert.equal((await json(throwing.client, "check_off", ITEM)).state, "pending");
  const hanging = await world(t, { wake: () => new Promise<void>(() => {}) });
  assert.equal((await json(hanging.client, "check_off", ITEM)).state, "pending");
  assert.equal((await orders(hanging.pool)).length, 1);
});

test("AC-17: ein Datenbankfehler ergibt den festen Satz und eine feste Logzeile ohne Inhalt", async (t) => {
  const pool = await migrated(t);
  const henning = await accountWith(pool, HENNING);
  const events: string[] = [];
  const woken: string[] = [];
  const client = await connectAs(t, pool, { account: henning }, () => NOW, (event) => void events.push(event), { wake: async (a) => void woken.push(a) });
  await pool.query("ALTER TABLE orders RENAME TO orders_weg");
  await refused(client, "add_items", { lines: ["geheime Zeile"] }, UNAVAILABLE);
  await refused(client, "get_order_result", { orderID: id(1, "0D0E0000") }, UNAVAILABLE);
  assert.deepEqual(events, ["mcp tool failed", "mcp tool failed"]);
  assert.deepEqual(woken, [], "ohne gespeicherten Auftrag kein Weckruf");
});
