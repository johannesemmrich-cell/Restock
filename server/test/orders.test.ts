// Spec: docs/specs/services/claude-dienst-auftraege.md, AC-2. Formprüfung von Auftrag und Ergebnis ohne Datenbank:
// die Vertragsbeispiele unter contracts/claude sind die Testfälle, dazu die Zusatzregeln.
import { test } from "node:test";
import assert from "node:assert/strict";
import { checkOrder, checkResult } from "../src/orders.ts";
import { id } from "./abschrift.ts";
import { done, lineId, load, names, order, orderId } from "./auftrag.ts";

test("AC-2: jedes gültige Auftragsbeispiel besteht, jedes ungültige scheitert", () => {
  assert.equal(names("valid", "order").length, 7);
  assert.equal(names("invalid", "order").length, 16);
  for (const name of names("valid", "order")) assert.equal(checkOrder(load("valid", name)), undefined, name);
  for (const name of names("invalid", "order")) assert.equal(typeof checkOrder(load("invalid", name)), "string", name);
});

test("AC-2: jedes gültige Ergebnisbeispiel besteht, jedes ungültige scheitert", () => {
  assert.equal(names("valid", "result").length, 6);
  assert.equal(names("invalid", "result").length, 3);
  for (const name of names("valid", "result")) assert.equal(checkResult(load("valid", name)), undefined, name);
  for (const name of names("invalid", "result")) assert.equal(typeof checkResult(load("invalid", name)), "string", name);
});

test("AC-2: was kein Objekt ist, scheitert, ohne zu werfen", () => {
  for (const value of [null, undefined, 1, "x", [], [order(1)]]) {
    assert.equal(typeof checkOrder(value), "string");
    assert.equal(typeof checkResult(value), "string");
  }
});

test("AC-2: Zusatzregeln des Auftrags: Kalenderzeitpunkt, U+0000, einzelnes Surrogat, doppelte Zeilenkennung", () => {
  assert.equal(checkOrder(order(1)), undefined);
  for (const stamp of ["2026-02-30T10:00:00Z", "2026-12-05T24:00:00Z", "2026-12-05T18:12:60Z", "1969-12-31T23:59:59Z"]) {
    assert.equal(typeof checkOrder(order(1, { expectedLastModified: stamp })), "string", stamp);
  }
  const add = (lines: unknown[]) => ({ version: 1, id: orderId(1), kind: "add_items", lines });
  assert.equal(checkOrder(add([{ id: lineId(1), text: "Milch" }, { id: lineId(2), text: "Milch" }])), undefined, "gleicher Text ist erlaubt");
  assert.equal(typeof checkOrder(add([{ id: lineId(1), text: "Milch" }, { id: lineId(1), text: "Brot" }])), "string", "doppelte Zeilenkennung");
  assert.equal(typeof checkOrder(add([{ id: lineId(1), text: "Mi\u0000lch" }])), "string", "U+0000");
  assert.equal(typeof checkOrder(add([{ id: lineId(1), text: "Mi\ud800lch" }])), "string", "einzelnes Surrogat");
  const update = (fields: unknown) => order(1, { kind: "update_item", fields });
  assert.equal(checkOrder(update({ note: "für 🍝" })), undefined);
  assert.equal(typeof checkOrder(update({ note: "a\u0000b" })), "string", "U+0000 in der Notiz");
  assert.equal(typeof checkOrder(update({ unit: "\udc00" })), "string", "Surrogat in der Einheit");
});

test("AC-2: Längen zählen Unicode-Zeichen: 200 Emoji sind eine gültige Zeile, 201 nicht", () => {
  const add = (text: string) => ({ version: 1, id: orderId(1), kind: "add_items", lines: [{ id: lineId(1), text }] });
  assert.equal(checkOrder(add("🍝".repeat(200))), undefined);
  assert.equal(typeof checkOrder(add("🍝".repeat(201))), "string");
});

test("AC-2: Zusatzregeln des Ergebnisses: doppelte lineID, added ohne itemID, invalid mit itemID, lines zusammen mit itemID", () => {
  const lines = (...entries: unknown[]) => ({ orderID: orderId(1), outcome: "done", lines: entries });
  const added = (n: number) => ({ lineID: lineId(n), outcome: "added", itemID: id(n) });
  assert.equal(checkResult(lines(added(1), added(2), { lineID: lineId(3), outcome: "invalid" })), undefined);
  assert.equal(typeof checkResult(lines(added(1), added(1))), "string", "doppelte lineID");
  assert.equal(typeof checkResult(lines({ lineID: lineId(1), outcome: "added" })), "string", "added ohne itemID");
  assert.equal(typeof checkResult(lines({ lineID: lineId(1), outcome: "duplicate" })), "string", "duplicate ohne itemID");
  assert.equal(typeof checkResult(lines({ lineID: lineId(1), outcome: "invalid", itemID: id(1) })), "string", "invalid mit itemID");
  assert.equal(typeof checkResult(lines({ lineID: lineId(1), outcome: "invalid", storeID: id(1, "5A0C0000") })), "string", "invalid mit storeID");
  assert.equal(typeof checkResult({ ...lines(added(1)), itemID: id(1) }), "string", "lines und itemID zugleich");
  assert.equal(checkResult(done(1)), undefined);
});
