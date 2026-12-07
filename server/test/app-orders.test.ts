// Spec: docs/specs/services/claude-dienst-auftraege.md, AC-10, AC-11, AC-12, AC-17. POST /app/orders/claim und /app/orders/result
// über HTTP am im Prozess gestarteten Dienst gegen echtes Postgres; die Vertragsbeispiele für Ergebnisse sind die Testfälle.
import { test } from "node:test";
import assert from "node:assert/strict";
import pg from "pg";
import { createSession, findOrCreate } from "../src/accounts.ts";
import { start } from "../src/main.ts";
import { putOrder } from "../src/orders.ts";
import { NOW, raw, type Doc } from "./abschrift.ts";
import { DEVICE, done, load, MINUTE, names, order, orderId, OTHER_DEVICE, rejected } from "./auftrag.ts";
import { databaseUrl, migrations, service, type T } from "./service.ts";

const JSON_TYPE = { "content-type": "application/json" };
const LIMIT = 65536;
const CLAIM = "/app/orders/claim";
const RESULT = "/app/orders/result";

async function dienst(t: T) {
  const clock = { ms: NOW };
  const running = await service(t, { now: () => clock.ms });
  await running.ready;
  const pool = new pg.Pool({ connectionString: databaseUrl, options: `-c search_path=${running.schema}` });
  t.after(() => pool.end());
  const account = async (sub: string) => {
    const id = await findOrCreate(pool, sub);
    return { id, token: await createSession(pool, id) };
  };
  return { ...running, pool, clock, account, ...(await account("sub.henning")) };
}
type Call = { token?: string; device?: string | null; body?: string | Uint8Array | Doc; headers?: Record<string, string>; method?: string };
function send(url: string, path: string, { token, device = DEVICE, body, headers = body === undefined ? {} : JSON_TYPE, method = "POST" }: Call = {}) {
  const bytes = body === undefined ? undefined : body instanceof Uint8Array ? body : new TextEncoder().encode(typeof body === "string" ? body : JSON.stringify(body));
  return fetch(`${url}${path}`, {
    method, body: method === "GET" ? undefined : (bytes as BodyInit | undefined),
    headers: { ...(token === undefined ? {} : { authorization: `Bearer ${token}` }), ...(device === null ? {} : { "x-device": device }), ...headers },
  });
}
// Jede Antwort ohne Körper: erwarteter Status, kein Körper, nie zwischenspeichern.
async function plain(answer: Response, status: number, note = ""): Promise<Response> {
  assert.equal(answer.status, status, note);
  assert.equal(await answer.text(), "", `${note}: Körper`);
  assert.equal(answer.headers.get("cache-control"), "no-store", `${note}: cache-control`);
  return answer;
}
const results = async (pool: pg.Pool) => (await pool.query("SELECT id, result, reported_by FROM orders WHERE result IS NOT NULL ORDER BY id")).rows;
// Der Auftrag liegt bereit und ist von DEVICE abgeholt.
async function held(world: Awaited<ReturnType<typeof dienst>>, doc: Doc, device = DEVICE): Promise<void> {
  assert.equal(await putOrder(world.pool, world.id, doc, world.clock.ms), "stored");
  assert.equal((await send(world.url, CLAIM, { token: world.token, device })).status, 200);
}

test("AC-10: claim prüft Methode, Sitzung und X-Device in dieser Reihenfolge", async (t) => {
  const { url, token, pool, id } = await dienst(t);
  await putOrder(pool, id, order(1), NOW);
  assert.equal((await plain(await send(url, CLAIM, { method: "GET" }), 405, "GET ohne Sitzung")).headers.get("allow"), "POST");
  assert.equal((await plain(await send(url, CLAIM, { token, method: "PUT" }), 405, "PUT mit Sitzung")).headers.get("allow"), "POST");
  assert.equal((await plain(await send(url, CLAIM, { device: null }), 401, "ohne Sitzung, ohne Gerät")).headers.get("www-authenticate"), "Bearer");
  await plain(await send(url, CLAIM, { token: "unbekannt" }), 401, "unbekannte Sitzung");
  await plain(await send(url, CLAIM, { token, device: null }), 400, "ohne X-Device");
  for (const device of ["x", "aaaaaaaa-0000-4000-8000-00000000000", `${DEVICE}0`, "g".repeat(36)]) {
    await plain(await send(url, CLAIM, { token, device }), 400, `X-Device ${device}`);
  }
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM orders WHERE claimed_by IS NOT NULL")).rows[0].n, 0, "keine Ablehnung holt ab");
});

test("AC-10: claim liefert 204 ohne Auftrag und sonst genau einen Auftrag als Dokument ohne Umschlag", async (t) => {
  const { url, token, pool, id } = await dienst(t);
  await plain(await send(url, CLAIM, { token }), 204, "leer");
  const examples = names("valid", "order");
  for (const [index, name] of examples.entries()) assert.equal(await putOrder(pool, id, load("valid", name), NOW + index), "stored", name);
  for (const name of examples) {
    // Ein Körper der Anfrage wird nicht gelesen, auch kein falscher.
    const answer = await send(url, CLAIM, { token, device: DEVICE.toUpperCase(), body: "kein json", headers: { "content-type": "text/plain" } });
    assert.equal(answer.status, 200, name);
    assert.equal(answer.headers.get("cache-control"), "no-store");
    assert.match(answer.headers.get("content-type") ?? "", /^application\/json/);
    // Schlüssel sortiert wie im Vertrag: die Beispieldatei, ohne Leerraum.
    assert.equal(await answer.text(), JSON.stringify(JSON.parse(raw("valid", name))), name);
  }
  await plain(await send(url, CLAIM, { token }), 204, "alle vergeben");
});

test("AC-10: nach 10 Minuten ohne Ergebnis kommt derselbe Auftrag wieder, vorher nicht", async (t) => {
  const world = await dienst(t);
  const { url, token, clock } = world;
  await held(world, order(1));
  clock.ms = NOW + 10 * MINUTE - 1000;
  await plain(await send(url, CLAIM, { token, device: OTHER_DEVICE }), 204);
  clock.ms = NOW + 10 * MINUTE;
  const again = await send(url, CLAIM, { token, device: OTHER_DEVICE });
  assert.deepEqual(await again.json(), order(1));
});

test("AC-11: result prüft Methode, Sitzung, X-Device, Inhaltstyp, Größe und Form in dieser Reihenfolge", async (t) => {
  const world = await dienst(t);
  const { url, token, pool } = world;
  await held(world, order(1));
  const good = done(1);
  assert.equal((await plain(await send(url, RESULT, { method: "GET" }), 405)).headers.get("allow"), "POST");
  assert.equal((await plain(await send(url, RESULT, { body: "x", headers: { "content-type": "text/plain" }, device: null }), 401)).headers.get("www-authenticate"), "Bearer");
  await plain(await send(url, RESULT, { token, device: null, body: "x", headers: { "content-type": "text/plain" } }), 400, "ohne X-Device vor Inhaltstyp");
  await plain(await send(url, RESULT, { token, body: good, headers: { "content-type": "text/plain" } }), 415);
  await plain(await send(url, RESULT, { token, body: good, headers: {} }), 415, "ohne Inhaltstyp");
  await plain(await send(url, RESULT, { token, body: new Uint8Array(LIMIT + 1).fill(0x20) }), 413);
  for (const body of ["", "kein json", "[]", "null", `﻿${JSON.stringify(good)}`, new Uint8Array([0x7b, 0xff, 0x7d])]) {
    await plain(await send(url, RESULT, { token, body }), 400, `Körper ${String(body).slice(0, 12)}`);
  }
  assert.deepEqual(await results(pool), [], "keine Ablehnung speichert");
  // Genau an der Grenze: gültiges Ergebnis, mit Leerraum aufgefüllt.
  const padded = new Uint8Array(LIMIT).fill(0x20);
  padded.set(new TextEncoder().encode(JSON.stringify(good)));
  await plain(await send(url, RESULT, { token, body: padded, headers: { "content-type": "application/json; charset=utf-8" } }), 204, "65536 Byte");
  assert.deepEqual(await results(pool), [{ id: orderId(1), result: good, reported_by: DEVICE }]);
});

test("AC-11: jedes gültige Ergebnisbeispiel wird zu seinem abgeholten Auftrag angenommen, jedes ungültige ergibt 400", async (t) => {
  const world = await dienst(t);
  const { url, token, pool } = world;
  // Jeder Auftrag, den ein Beispiel nennt, liegt abgeholt bereit: nur die Form des Ergebnisses entscheidet.
  const ids = new Set<string>();
  for (const dir of ["valid", "invalid"] as const) {
    for (const name of names(dir, "result")) {
      const id = load(dir, name).orderID;
      if (typeof id === "string" && /^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$/.test(id)) ids.add(id);
    }
  }
  for (const id of ids) await held(world, order(1, { id }));
  for (const name of names("invalid", "result")) await plain(await send(url, RESULT, { token, body: raw("invalid", name) }), 400, name);
  assert.deepEqual(await results(pool), [], "kein ungültiges Beispiel speichert");
  const stored = new Map<string, Doc>();
  for (const name of names("valid", "result")) {
    const doc = load("valid", name);
    await plain(await send(url, RESULT, { token, body: raw("valid", name) }), 204, name);
    // Mehrere Beispiele nennen denselben Auftrag: das erste Ergebnis bleibt.
    if (!stored.has(doc.orderID)) stored.set(doc.orderID, doc);
  }
  assert.deepEqual(new Map((await results(pool)).map((row) => [row.id, row.result])), stored);
});

test("AC-11: die Wiederholung ergibt 204 ohne Wirkung, ein fremdes Gerät und ein unbekannter Auftrag 409", async (t) => {
  const world = await dienst(t);
  const { url, token, pool } = world;
  await held(world, order(1));
  await plain(await send(url, RESULT, { token, device: OTHER_DEVICE, body: done(1) }), 409, "anderes Gerät");
  await plain(await send(url, RESULT, { token, body: done(7) }), 409, "unbekannter Auftrag");
  await plain(await send(url, RESULT, { token, body: done(1) }), 204);
  await plain(await send(url, RESULT, { token, device: DEVICE.toUpperCase(), body: rejected(1) }), 204, "Wiederholung mit anderem Inhalt");
  await plain(await send(url, RESULT, { token, device: OTHER_DEVICE, body: rejected(1) }), 409, "anderes Gerät nach dem Ergebnis");
  assert.deepEqual(await results(pool), [{ id: orderId(1), result: done(1), reported_by: DEVICE }]);
  await plain(await send(url, CLAIM, { token }), 204, "ein beantworteter Auftrag kommt nicht wieder");
});

test("AC-12: ein zweites Konto holt den Auftrag nicht und meldet kein Ergebnis dazu", async (t) => {
  const world = await dienst(t);
  const { url, pool, account } = world;
  const anna = await account("sub.anna");
  assert.equal(await putOrder(pool, world.id, order(1), NOW), "stored");
  await plain(await send(url, CLAIM, { token: anna.token }), 204, "Anna holt Hennings Auftrag nicht");
  assert.equal((await send(url, CLAIM, { token: world.token })).status, 200);
  await plain(await send(url, RESULT, { token: anna.token, body: done(1) }), 409, "Anna meldet nicht für Henning, auch mit derselben Gerätekennung");
  assert.deepEqual(await results(pool), []);
});

test("AC-10/AC-11: vor der Migration antworten beide Wege 503 mit no-store", async (t) => {
  // Ein Port, an dem keine Datenbank hört: migrate wartet, der Dienst ist nicht bereit.
  const running = await start({
    databaseUrl: "postgres://postgres@127.0.0.1:9/postgres", port: 0, migrationsDir: migrations, retryMs: 20, maxAttempts: 100000,
    auth: { allowedSubs: new Set(["sub.henning"]) },
  });
  t.after(() => running.close());
  await plain(await send(running.url, CLAIM, { token: "x" }), 503, "claim");
  await plain(await send(running.url, RESULT, { token: "x", body: done(1) }), 503, "result");
  await plain(await send(running.url, CLAIM, { method: "GET" }), 503, "503 kommt vor der Methode");
});

test("AC-17: ein Datenbankfehler ergibt 500 ohne Körper und eine feste Logzeile ohne Inhalt", async (t) => {
  const world = await dienst(t);
  const { url, token, pool } = world;
  await held(world, order(1, { kind: "update_item", fields: { note: "geheime Notiz" } }));
  const lines: string[] = [];
  t.mock.method(console, "error", (line: string) => void lines.push(String(line)));
  await pool.query("ALTER TABLE orders RENAME TO orders_weg");
  await plain(await send(url, CLAIM, { token }), 500, "claim");
  await plain(await send(url, RESULT, { token, body: done(1) }), 500, "result");
  assert.equal(lines.length, 2);
  for (const line of lines) {
    assert.match(line, /^\d{4}-\d{2}-\d{2}T[\d:.]+Z orders failed$/);
    assert.ok(!line.includes("geheim") && !line.includes(orderId(1)) && !line.includes("orders_weg"));
  }
});
