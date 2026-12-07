// Spec: docs/specs/services/claude-dienst-auftraege.md, AC-3, AC-4, AC-9, AC-12, AC-14. Die Warteschlange gegen echtes Postgres,
// mit der Uhr als Argument: Rückholung nach 10 Minuten und Verfall nach 7 Tagen ohne Warten.
import { test } from "node:test";
import assert from "node:assert/strict";
import type pg from "pg";
import { deleteAccount, findOrCreate } from "../src/accounts.ts";
import { claimOrder, CLAIM_TIMEOUT_MINUTES, EXPIRY_DAYS, orderState, putOrder, putResult } from "../src/orders.ts";
import { NOW } from "./abschrift.ts";
import { DAY, DEVICE, done, MINUTE, order, orderId, OTHER_DEVICE, rejected } from "./auftrag.ts";
import { migrated } from "./mcp-client.ts";

const SECOND = 1000;
const rows = async (pool: pg.Pool) => (await pool.query("SELECT id, account_id, claimed_by, result, reported_by FROM orders ORDER BY created_at, id")).rows;
async function world(t: Parameters<typeof migrated>[0]) {
  const pool = await migrated(t);
  return { pool, a: await findOrCreate(pool, "sub.a"), b: await findOrCreate(pool, "sub.b") };
}

test("Konstanten: 10 Minuten bis zur Rückholung, 7 Tage bis zum Verfall", () => {
  assert.equal(CLAIM_TIMEOUT_MINUTES, 10);
  assert.equal(EXPIRY_DAYS, 7);
});

test("AC-3: ein Auftrag geht unverändert an genau ein Gerät, der älteste zuerst", async (t) => {
  const { pool, a } = await world(t);
  assert.equal(await putOrder(pool, a, order(2), NOW), "stored");
  assert.equal(await putOrder(pool, a, order(1), NOW + SECOND), "stored");
  assert.deepEqual(await claimOrder(pool, a, DEVICE, NOW + 2 * SECOND), order(2));
  assert.deepEqual(await claimOrder(pool, a, DEVICE, NOW + 2 * SECOND), order(1));
  assert.equal(await claimOrder(pool, a, DEVICE, NOW + 2 * SECOND), undefined);
});

test("AC-3: ein formungültiger Auftrag wird nicht gespeichert", async (t) => {
  const { pool, a } = await world(t);
  assert.equal(await putOrder(pool, a, order(1, { version: 2 }), NOW), "invalid");
  assert.equal(await putOrder(pool, a, order(1, { extra: true }), NOW), "invalid");
  assert.deepEqual(await rows(pool), []);
});

test("AC-3: gleichzeitige Abrufe bekommen nie denselben Auftrag", async (t) => {
  const { pool, a } = await world(t);
  for (let n = 1; n <= 5; n++) await putOrder(pool, a, order(n), NOW + n);
  const claims = await Promise.all(Array.from({ length: 12 }, (_, n) =>
    claimOrder(pool, a, `cccccccc-0000-4000-8000-${String(n).padStart(12, "0")}`, NOW + MINUTE)));
  const got = claims.filter((doc) => doc !== undefined).map((doc) => doc!.id).sort();
  assert.deepEqual(got, [1, 2, 3, 4, 5].map(orderId));
});

test("AC-3: ohne Ergebnis geht der Auftrag nach 10 Minuten wieder hinaus, mit derselben Kennung, vorher nicht", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  const claimed = NOW + MINUTE;
  assert.deepEqual(await claimOrder(pool, a, DEVICE, claimed), order(1));
  assert.equal(await claimOrder(pool, a, OTHER_DEVICE, claimed + 10 * MINUTE - SECOND), undefined, "9 min 59 s");
  assert.deepEqual(await claimOrder(pool, a, OTHER_DEVICE, claimed + 10 * MINUTE), order(1), "10 min: dieselbe Kennung, anderes Gerät");
  assert.equal((await rows(pool))[0].claimed_by, OTHER_DEVICE);
  // Die Frist beginnt mit der neuen Abholung neu.
  assert.equal(await claimOrder(pool, a, DEVICE, claimed + 15 * MINUTE), undefined);
  assert.deepEqual(await claimOrder(pool, a, DEVICE, claimed + 20 * MINUTE), order(1));
});

test("AC-3: ein Auftrag mit Ergebnis geht nie wieder hinaus", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  await claimOrder(pool, a, DEVICE, NOW);
  assert.equal(await putResult(pool, a, DEVICE, done(1), NOW + MINUTE), "stored");
  assert.equal(await claimOrder(pool, a, OTHER_DEVICE, NOW + 60 * MINUTE), undefined);
  assert.equal(await claimOrder(pool, a, DEVICE, NOW + DAY), undefined);
});

test("AC-4: nur das haltende Gerät meldet; ein zweites Ergebnis ändert nichts", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  assert.equal(await putResult(pool, a, DEVICE, done(1), NOW), "refused", "nie abgeholt");
  await claimOrder(pool, a, DEVICE, NOW);
  assert.equal(await putResult(pool, a, OTHER_DEVICE, done(1), NOW), "refused", "anderes Gerät");
  assert.equal(await putResult(pool, a, DEVICE, done(2), NOW), "refused", "unbekannter Auftrag");
  assert.equal((await rows(pool))[0].result, null);
  assert.equal(await putResult(pool, a, DEVICE, done(1), NOW + SECOND), "stored");
  assert.equal(await putResult(pool, a, DEVICE, done(1), NOW + 2 * SECOND), "repeat", "dasselbe noch einmal");
  assert.equal(await putResult(pool, a, DEVICE, rejected(1), NOW + 3 * SECOND), "repeat", "anderer Inhalt");
  assert.equal(await putResult(pool, a, OTHER_DEVICE, rejected(1), NOW + 3 * SECOND), "refused", "anderes Gerät nach dem Ergebnis");
  const [row] = await rows(pool);
  assert.deepEqual(row.result, done(1), "das erste Ergebnis bleibt");
  assert.equal(row.reported_by, DEVICE);
});

test("AC-4: ein formungültiges Ergebnis wird nicht gespeichert", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  await claimOrder(pool, a, DEVICE, NOW);
  assert.equal(await putResult(pool, a, DEVICE, { orderID: orderId(1), outcome: "rejected" }, NOW), "invalid");
  assert.equal(await putResult(pool, a, DEVICE, { ...done(1), text: "Milch" }, NOW), "invalid");
  assert.equal((await rows(pool))[0].result, null);
});

test("AC-4: nach der Rückholung meldet das zweite Gerät, das erste wird abgewiesen", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  await claimOrder(pool, a, DEVICE, NOW);
  await claimOrder(pool, a, OTHER_DEVICE, NOW + 10 * MINUTE);
  assert.equal(await putResult(pool, a, DEVICE, done(1), NOW + 11 * MINUTE), "refused");
  assert.equal(await putResult(pool, a, OTHER_DEVICE, rejected(1), NOW + 11 * MINUTE), "stored");
  assert.deepEqual((await rows(pool))[0].result, rejected(1));
});

test("AC-4: die Gerätekennung gilt ohne Groß-/Kleinschreibung", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  assert.deepEqual(await claimOrder(pool, a, DEVICE.toUpperCase(), NOW), order(1));
  assert.equal((await rows(pool))[0].claimed_by, DEVICE);
  assert.equal(await putResult(pool, a, DEVICE.toUpperCase(), done(1), NOW), "stored");
});

test("AC-9: bis 7 Tage abholbar und pending, ab 7 Tagen expired und nie mehr abholbar", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  await putOrder(pool, a, order(2), NOW);
  assert.deepEqual(await orderState(pool, a, orderId(1), NOW), { state: "pending", kind: "check_off" });
  assert.deepEqual(await orderState(pool, a, orderId(1), NOW + 7 * DAY - SECOND), { state: "pending", kind: "check_off" });
  assert.deepEqual(await claimOrder(pool, a, DEVICE, NOW + 7 * DAY - 60 * MINUTE), order(1), "6 Tage 23 Stunden: noch abholbar");
  assert.deepEqual(await orderState(pool, a, orderId(2), NOW + 7 * DAY), { state: "expired", kind: "check_off" });
  assert.equal(await claimOrder(pool, a, DEVICE, NOW + 7 * DAY), undefined, "7 Tage: nicht mehr abholbar");
  assert.equal(await claimOrder(pool, a, OTHER_DEVICE, NOW + 30 * DAY), undefined, "auch die Rückholung endet");
});

test("AC-9: ein Ergebnis hat Vorrang vor dem Verfall, auch wenn es nach 7 Tagen eintrifft", async (t) => {
  const { pool, a } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  await putOrder(pool, a, order(2), NOW);
  await claimOrder(pool, a, DEVICE, NOW);
  await putResult(pool, a, DEVICE, done(1), NOW + MINUTE);
  assert.deepEqual(await orderState(pool, a, orderId(1), NOW + 30 * DAY), { state: "result", kind: "check_off", result: done(1) });
  // Kurz vor Ablauf abgeholt, kurz danach gemeldet.
  assert.deepEqual(await claimOrder(pool, a, DEVICE, NOW + 7 * DAY - MINUTE), order(2));
  assert.deepEqual(await orderState(pool, a, orderId(2), NOW + 7 * DAY), { state: "expired", kind: "check_off" });
  assert.equal(await putResult(pool, a, DEVICE, rejected(2, "missing"), NOW + 7 * DAY + MINUTE), "stored");
  assert.deepEqual(await orderState(pool, a, orderId(2), NOW + 8 * DAY), { state: "result", kind: "check_off", result: rejected(2, "missing") });
});

test("AC-12: zwei Konten sehen, holen und melden nur die eigenen Aufträge", async (t) => {
  const { pool, a, b } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  assert.equal(await claimOrder(pool, b, DEVICE, NOW), undefined, "B holt A's Auftrag nicht");
  assert.deepEqual(await orderState(pool, b, orderId(1), NOW), { state: "unknown" });
  assert.deepEqual(await claimOrder(pool, a, DEVICE, NOW), order(1));
  assert.equal(await putResult(pool, b, DEVICE, done(1), NOW), "refused", "B meldet nicht für A, auch mit derselben Gerätekennung");
  assert.equal((await rows(pool))[0].result, null);
  assert.deepEqual(await orderState(pool, a, orderId(1), NOW), { state: "pending", kind: "check_off" });
  for (const text of ["", "abc", "1", orderId(1).toLowerCase().slice(1), "' OR 1=1 --"]) {
    assert.deepEqual(await orderState(pool, a, text, NOW), { state: "unknown" }, text);
  }
  assert.deepEqual(await orderState(pool, a, orderId(9), NOW), { state: "unknown" });
});

test("AC-14: Konto löschen entfernt die Aufträge des Kontos samt Ergebnis, die des anderen bleiben", async (t) => {
  const { pool, a, b } = await world(t);
  await putOrder(pool, a, order(1), NOW);
  await putOrder(pool, a, order(2), NOW);
  await claimOrder(pool, a, DEVICE, NOW);
  await putResult(pool, a, DEVICE, done(1), NOW);
  await putOrder(pool, b, order(3), NOW);
  assert.equal((await deleteAccount(pool, a)).deleted, true);
  assert.deepEqual((await rows(pool)).map((row) => [row.id, row.account_id]), [[orderId(3), b]]);
});
