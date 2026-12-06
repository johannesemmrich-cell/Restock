// AC-1 bis AC-4, AC-6, AC-9 bis AC-11 (Issue #283) über HTTP: POST /app/transcript am im Prozess gestarteten Dienst gegen echtes Postgres.
import { test } from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import { createServer } from "node:net";
import pg from "pg";
import { createSession, findOrCreate } from "../src/accounts.ts";
import { start } from "../src/main.ts";
import { type Doc, empty, example, full, invalidNames, item, LISTS, many, NOW, raw, stamp, store, validNames } from "./abschrift.ts";
import { databaseUrl, migrations, service, type T } from "./service.ts";

const JSON_TYPE = { "content-type": "application/json" };
const LIMIT = 262144;

async function dienst(t: T) {
  const running = await service(t, { now: () => NOW });
  await running.ready;
  const pool = new pg.Pool({ connectionString: databaseUrl, options: `-c search_path=${running.schema}` });
  t.after(() => pool.end());
  const account = async (sub: string) => {
    const id = await findOrCreate(pool, sub);
    return { id, token: await createSession(pool, id) };
  };
  return { ...running, pool, account, ...(await account("sub.henning")) };
}
const bytes = (body: string | Uint8Array | Doc): Uint8Array =>
  body instanceof Uint8Array ? body : new TextEncoder().encode(typeof body === "string" ? body : JSON.stringify(body));
// Der Körper geht immer als Bytes hinaus: so setzt fetch keinen Inhaltstyp von sich aus.
const send = (url: string, token: string | undefined, body: string | Uint8Array | Doc, headers: Record<string, string> = JSON_TYPE, method = "POST") =>
  fetch(`${url}/app/transcript`, {
    method, headers: { ...(token === undefined ? {} : { authorization: `Bearer ${token}` }), ...headers },
    body: method === "GET" || method === "HEAD" ? undefined : (bytes(body) as BodyInit),
  });
// Jede Antwort des Wegs: erwarteter Status, kein Körper, nie zwischenspeichern.
async function plain(answer: Response, status: number, note = ""): Promise<Response> {
  assert.equal(answer.status, status, note);
  assert.equal(await answer.text(), "", `${note}: Körper`);
  assert.equal(answer.headers.get("cache-control"), "no-store", `${note}: cache-control`);
  return answer;
}
const rows = async (pool: pg.Pool, account?: string) =>
  (await pool.query("SELECT account_id, doc, generated_at, received_at FROM transcripts WHERE $1::text IS NULL OR account_id = $1 ORDER BY account_id", [account ?? null])).rows;
const padded = (doc: Doc, size: number): Uint8Array => {
  const text = bytes(doc);
  assert.ok(text.length <= size, "Dokument ist größer als die Zielgröße");
  const out = new Uint8Array(size).fill(0x20);
  out.set(text);
  return out;
};

test("AC-1: jedes gültige Vertragsbeispiel wird mit 204 angenommen und unverändert gespeichert", async (t) => {
  const { url, pool, account } = await dienst(t);
  for (const name of validNames) {
    const { id, token } = await account(`sub.${name}`);
    await plain(await send(url, token, raw("valid", name)), 204, name);
    const stored = await rows(pool, id);
    assert.equal(stored.length, 1, name);
    assert.deepEqual(stored[0].doc, example("valid", name), name);
    assert.equal(stored[0].generated_at.toISOString(), "2026-12-06T09:00:00.000Z");
  }
  assert.equal((await rows(pool)).length, validNames.length);
});

test("AC-2: jedes ungültige Vertragsbeispiel ergibt 400 ohne Körper; nichts entsteht, Vorhandenes bleibt", async (t) => {
  const { url, pool, token, id } = await dienst(t);
  for (const name of invalidNames) await plain(await send(url, token, raw("invalid", name)), 400, name);
  assert.equal((await rows(pool)).length, 0, "es entsteht keine Zeile");

  // Älter als jedes Beispiel: ein ungültiges würde sie ersetzen, wenn es durchkäme.
  await plain(await send(url, token, empty({ generatedAt: "2026-12-01T00:00:00Z" })), 204);
  const before = await rows(pool, id);
  for (const name of invalidNames) await plain(await send(url, token, raw("invalid", name)), 400, name);
  assert.deepEqual(await rows(pool, id), before, "die vorhandene Abschrift bleibt unverändert");
});

test("AC-3, AC-8: unbekannte Schlüssel und verletzte Zusatzregeln ergeben über HTTP 400", async (t) => {
  const { url, pool, token } = await dienst(t);
  await plain(await send(url, token, { ...full(), members: ["Anna"] }), 400, "oberste Ebene");
  for (const [list] of LISTS) {
    const doc = full();
    doc[list][0].price = 1.99;
    await plain(await send(url, token, doc), 400, list);
  }
  await plain(await send(url, token, { ...full(), version: 2 }), 400, "Version 2");
  await plain(await send(url, token, empty({ items: [item(1), item(1)] })), 400, "doppelte Artikelkennung");
  await plain(await send(url, token, empty({ stores: [store(1), store(1)] })), 400, "doppelte Ladenkennung");
  await plain(await send(url, token, empty({ items: [item(1, { storeID: store(7).id })] })), 400, "storeID ohne Laden");
  await plain(await send(url, token, empty({ generatedAt: "2026-02-30T09:00:00Z" })), 400, "30. Februar");
  await plain(await send(url, token, empty({ generatedAt: stamp(NOW + 15 * 60_000 + 1000) })), 400, "mehr als 15 Minuten voraus");
  assert.equal((await rows(pool)).length, 0);
  await plain(await send(url, token, empty({ generatedAt: stamp(NOW + 15 * 60_000), stores: [store(1, { openCount: 5 })] })), 204, "genau 15 Minuten voraus, openCount ungeprüft");
  assert.equal((await rows(pool)).length, 1);
});

test("AC-4: älter oder gleich alt ergibt 204 und ändert nichts, neuer ersetzt; nie mehr als eine Zeile, auch gleichzeitig", async (t) => {
  const { url, pool, token, id } = await dienst(t);
  const first = empty({ stores: [store(1, { name: "Erster" })] });
  await plain(await send(url, token, first), 204);
  const before = await rows(pool, id);
  await plain(await send(url, token, empty({ stores: [store(1, { name: "Gleich alt" })] })), 204, "gleich alt");
  await plain(await send(url, token, empty({ generatedAt: "2026-12-06T08:00:00Z", stores: [store(1, { name: "Älter" })] })), 204, "älter");
  assert.deepEqual(await rows(pool, id), before, "Dokument und received_at bleiben");

  const newer = empty({ generatedAt: "2026-12-06T09:00:01Z", stores: [store(1, { name: "Neuer" })] });
  await plain(await send(url, token, newer), 204);
  assert.deepEqual((await rows(pool, id)).map((row) => row.doc), [newer]);

  const base = Date.parse("2026-12-06T10:00:00Z");
  const docs = many(12, (n) => empty({ generatedAt: stamp(base + n * 1000), stores: [store(n)] }));
  const answers = await Promise.all([...docs].reverse().map((doc) => send(url, token, doc)));
  for (const answer of answers) await plain(answer, 204, "gleichzeitig");
  assert.deepEqual((await rows(pool)).map((row) => row.doc), [docs[docs.length - 1]], "eine Zeile mit dem größten generatedAt");
});

test("AC-5: zwei Konten legen je ihre eigene Abschrift ab", async (t) => {
  const { url, pool, token, id, account } = await dienst(t);
  const other = await account("sub.andere");
  const mine = empty({ stores: [store(1, { name: "Meiner" })] });
  const theirs = empty({ stores: [store(2, { name: "Ihrer" })] });
  await plain(await send(url, token, mine), 204);
  await plain(await send(url, other.token, theirs), 204);
  assert.deepEqual((await rows(pool, id)).map((row) => row.doc), [mine]);
  assert.deepEqual((await rows(pool, other.id)).map((row) => row.doc), [theirs]);
});

test("AC-6: genau 262144 Byte werden angenommen, 262145 ergeben 413, mehr als 1 MiB 413 auch ohne Sitzung", async (t) => {
  const { url, pool, token } = await dienst(t);
  const doc = empty({ items: many(900, (n) => item(n, { name: `Artikel ${n} ${"x".repeat(60)}` })) });
  assert.ok(bytes(doc).length > 200_000, "das Dokument soll nahe an der Grenze liegen");
  await plain(await send(url, token, padded(doc, LIMIT)), 204, "genau an der Grenze");
  assert.equal((await rows(pool)).length, 1);
  assert.equal((await rows(pool))[0].doc.items.length, 900);

  const later = { ...doc, generatedAt: "2026-12-06T10:00:00Z" };
  await plain(await send(url, token, padded(later, LIMIT + 1)), 413, "ein Byte darüber");
  assert.equal((await rows(pool))[0].doc.generatedAt, "2026-12-06T09:00:00Z", "nichts ersetzt");
  // Die Größe zählt vor dem Inhalt: auch Unsinn über der Grenze ist 413, nicht 400.
  await plain(await send(url, token, new Uint8Array(LIMIT + 1).fill(0x78)), 413, "Unsinn über der Grenze");
  await plain(await send(url, token, new Uint8Array(LIMIT).fill(0x78)), 400, "Unsinn an der Grenze");

  const huge = new Uint8Array(1024 * 1024 + 1).fill(0x20);
  // F001: auch das 413 der Brücke trägt no-store, mit und ohne Sitzung.
  for (const who of [undefined, token]) await plain(await send(url, who, huge), 413, `über 1 MiB, Sitzung ${who === undefined ? "nein" : "ja"}`);
});

test("AC-9: ohne gültige Sitzung 401 mit WWW-Authenticate bei jeder Methode", async (t) => {
  const { url, pool, token, schema, admin } = await dienst(t);
  const flipped = (token[0] === "A" ? "B" : "A") + token.slice(1);
  for (const method of ["POST", "GET", "PUT", "DELETE", "PATCH"]) {
    for (const bad of [undefined, "unbekannt", flipped]) {
      const answer = await plain(await send(url, bad, full(), JSON_TYPE, method), 401, `${method} ${bad}`);
      assert.equal(answer.headers.get("www-authenticate"), "Bearer");
    }
    // Die Sitzung zählt vor Inhaltstyp und Inhalt.
    await plain(await send(url, undefined, "kein json", { "content-type": "text/plain" }, method), 401, `${method} ohne Sitzung, falscher Typ`);
  }
  const noScheme = await fetch(`${url}/app/transcript`, { method: "POST", headers: { ...JSON_TYPE, authorization: token }, body: bytes(full()) as BodyInit });
  await plain(noScheme, 401, "ohne Bearer");
  await admin.query(`UPDATE ${schema}.sessions SET last_used_at = now() - interval '91 days'`);
  const expired = await plain(await send(url, token, full()), 401, "abgelaufene Sitzung");
  assert.equal(expired.headers.get("www-authenticate"), "Bearer");
  assert.equal((await rows(pool)).length, 0, "nichts gespeichert");
});

test("AC-9: mit Sitzung: nicht POST ergibt 405 mit Allow, ein falscher Inhaltstyp 415, in dieser Reihenfolge", async (t) => {
  const { url, pool, token } = await dienst(t);
  for (const method of ["GET", "PUT", "DELETE", "PATCH"]) {
    for (const headers of [JSON_TYPE, { "content-type": "text/plain" }]) {
      const answer = await plain(await send(url, token, full(), headers, method), 405, method);
      assert.equal(answer.headers.get("allow"), "POST");
    }
  }
  const wrong: Record<string, string>[] = [
    {},
    { "content-type": "text/plain" },
    { "content-type": "text/json" },
    { "content-type": "application/jsonx" },
    { "content-type": "application/json; charset=latin1" },
    { "content-type": "application/json; charset=utf-16" },
    { "content-type": "application/json; boundary=x" },
    { "content-type": "application/json; charset=utf-8; boundary=x" },
    { "content-type": "application/x-www-form-urlencoded" },
    { "content-type": "multipart/form-data; boundary=x" },
  ];
  for (const headers of wrong) await plain(await send(url, token, full(), headers), 415, JSON.stringify(headers));
  // Der Inhaltstyp zählt vor Größe und Inhalt.
  await plain(await send(url, token, new Uint8Array(LIMIT + 1).fill(0x20), { "content-type": "text/plain" }), 415, "zu groß und falscher Typ");
  await plain(await send(url, token, "kein json", { "content-type": "text/plain" }), 415, "kein JSON und falscher Typ");
  assert.equal((await rows(pool)).length, 0);

  const accepted = ["application/json", "application/json; charset=utf-8", "application/json;charset=UTF-8", "Application/JSON; Charset=UTF-8"];
  for (const [index, type] of accepted.entries()) {
    await plain(await send(url, token, empty({ generatedAt: stamp(NOW - 60_000 + index * 1000) }), { "content-type": type }), 204, type);
  }
  assert.equal((await rows(pool)).length, 1);
});

// Über node:http, weil fetch weder TRACE noch einen kaputten Host oder eine Anfragezeile in absoluter Form sendet.
type RawAnswer = { status: number; headers: http.IncomingHttpHeaders; body: string };
const rawRequest = (url: string, method: string, headers: Record<string, string> = {}, path = "/app/transcript"): Promise<RawAnswer> =>
  new Promise((done, fail) => {
    const target = new URL(url);
    const request = http.request({ host: target.hostname, port: target.port, method, path, headers, setHost: !("host" in headers) }, (answer) => {
      let body = "";
      answer.setEncoding("utf8");
      answer.on("data", (chunk) => { body += chunk; });
      answer.on("end", () => done({ status: answer.statusCode ?? 0, headers: answer.headers, body }));
    });
    request.once("error", fail);
    request.end();
  });
const rawPlain = (answer: RawAnswer, status: number, note: string): RawAnswer => {
  assert.equal(answer.status, status, note);
  assert.equal(answer.body, "", `${note}: Körper`);
  assert.equal(answer.headers["cache-control"], "no-store", `${note}: cache-control`);
  return answer;
};

test("AC-9 (F002): TRACE ergibt 501 aus der Brücke, eine unbrauchbare Anfrage 400, je mit no-store", async (t) => {
  const { url, pool, token } = await dienst(t);
  const session = { authorization: `Bearer ${token}` };
  // Nur TRACE erreicht die Brücke: TRACK und kleingeschriebene Methoden weist schon der HTTP-Parser von Node ab, CONNECT läuft
  // nicht über den Anfrage-Weg des Servers.
  rawPlain(await rawRequest(url, "TRACE"), 501, "TRACE ohne Sitzung");
  rawPlain(await rawRequest(url, "TRACE", session), 501, "TRACE mit Sitzung");
  // Für alle Wege gleich, auch für einen unbekannten.
  rawPlain(await rawRequest(url, "TRACE", {}, "/app/ping"), 501, "TRACE /app/ping");
  rawPlain(await rawRequest(url, "TRACE", {}, "/gibt-es-nicht"), 501, "TRACE unbekannter Weg");
  for (const headers of [{ host: "[" }, { host: "[", ...session }, { host: "a b" }]) {
    rawPlain(await rawRequest(url, "POST", { ...JSON_TYPE, ...headers }), 400, `Host ${headers.host}`);
    rawPlain(await rawRequest(url, "GET", headers), 400, `GET, Host ${headers.host}`);
  }
  rawPlain(await rawRequest(url, "GET", session, "http://anderswo.example/app/transcript"), 400, "Anfragezeile in absoluter Form");
  assert.equal((await rows(pool)).length, 0);
});

test("AC-9 (F002): HEAD und OPTIONS: ohne Sitzung 401, mit Sitzung 405 mit Allow", async (t) => {
  const { url, token } = await dienst(t);
  for (const method of ["HEAD", "OPTIONS"]) {
    const without = rawPlain(await rawRequest(url, method), 401, `${method} ohne Sitzung`);
    assert.equal(without.headers["www-authenticate"], "Bearer");
    const withSession = rawPlain(await rawRequest(url, method, { authorization: `Bearer ${token}` }), 405, `${method} mit Sitzung`);
    assert.equal(withSession.headers.allow, "POST");
  }
});

test("AC-9: vor der Migration antwortet /app/transcript 503", async () => {
  const probe = createServer();
  await new Promise<void>((done) => probe.listen(0, "127.0.0.1", done));
  const port = (probe.address() as { port: number }).port;
  await new Promise((done) => probe.close(done));
  const running = await start({
    databaseUrl: `postgres://postgres@127.0.0.1:${port}/postgres`, port: 0, migrationsDir: migrations, auth: { allowedSubs: new Set(["sub.henning"]) },
    retryMs: 50, maxAttempts: 20, now: () => NOW,
  });
  // close im finally: ein fehlgeschlagener Vergleich darf den Dienst nicht offen lassen (der Lauf endete sonst nie).
  const refused = assert.rejects(running.ready);
  try {
    await plain(await send(running.url, "irgendein-token", full()), 503);
  } finally {
    await refused;
    await running.close();
  }
});

test("AC-10: kaputte Körper ergeben 400, nie 500", async (t) => {
  const { url, pool, token } = await dienst(t);
  const text = JSON.stringify(full());
  const withBytes = (...extra: number[]) => new Uint8Array([...extra, ...bytes(text)]);
  const cases: [string, string | Uint8Array][] = [
    ["leer", ""],
    ["kein JSON", "{"],
    ["kein JSON, Text", "Abschrift"],
    ["zwei Dokumente", `${text}${text}`],
    ["null", "null"],
    ["Liste", "[]"],
    ["Liste mit Dokument", `[${text}]`],
    ["Zahl", "1"],
    ["Text", '"x"'],
    ["Wahrheitswert", "true"],
    ["BOM", withBytes(0xef, 0xbb, 0xbf)],
    ["ungültiges UTF-8 am Anfang", withBytes(0xff)],
    ["ungültiges UTF-8 im Namen", bytes(text).map((byte, index) => (index === Buffer.from(text).indexOf("Milch") ? 0xff : byte))],
    ["überlange Kodierung", new Uint8Array([...bytes(text.replace("Milch", "Mi")), 0xc0, 0xaf])],
    ["Surrogat als UTF-8-Bytes", new Uint8Array([...bytes('{"version":1,"x":"'), 0xed, 0xa0, 0x80, ...bytes('"}')])],
    ["U+0000 im Namen", text.replace("Milch", "Mi\\u0000lch")],
    ["U+0000 in der Notiz", text.replace("für Lasagne", "\\u0000")],
    ["U+0000 im Schlüssel", text.replace('"dueSoon"', '"due\\u0000Soon"')],
    ["einzelnes hohes Surrogat", text.replace("Milch", "Mi\\ud83dlch")],
    ["einzelnes tiefes Surrogat", text.replace("Milch", "Mi\\ude00lch")],
    ["Surrogate vertauscht", text.replace("Milch", "\\ude00\\ud83d")],
    ["einzelnes Surrogat im Emoji", text.replace("🛒", "\\ud83d")],
    ["__proto__ auf oberster Ebene", text.replace(/^\{/, '{"__proto__": {"version": 1},')],
    ["__proto__ im Artikel", text.replace('{"addedByClaude":false,"category":"Kühlregal"', '{"__proto__": {}, "addedByClaude":false,"category":"Kühlregal"')],
    ["constructor im Laden", text.replace('{"emoji":"🛒"', '{"constructor": 1, "emoji":"🛒"')],
    ["doppelter Schlüssel mit ungültigem zweiten Wert", text.replace(/^\{/, '{"version": 1,').replace(/"version":1\}$/, '"version":2}')],
  ];
  for (const [name, body] of cases) {
    const sent = bytes(body);
    if (typeof body === "string" && !["leer", "kein JSON", "kein JSON, Text"].includes(name)) assert.notEqual(body, text, `${name}: der Fall hat das Dokument nicht verändert`);
    assert.ok(sent.length < LIMIT);
    await plain(await send(url, token, sent), 400, name);
  }
  assert.equal((await rows(pool)).length, 0, "nichts gespeichert");
  // Ein gepaartes Surrogat (ein Emoji als \u-Folge) ist gültig.
  await plain(await send(url, token, text.replace("Milch", "Mi\\ud83d\\ude00lch")), 204, "gepaarte Surrogate");
  assert.equal((await rows(pool))[0].doc.items[0].name, "Mi😀lch");
});

test("AC-11: das Löschen des Kontos nimmt die Abschrift mit, die des anderen Kontos bleibt", async (t) => {
  const { url, pool, token, id, account } = await dienst(t);
  const other = await account("sub.bleibt");
  await plain(await send(url, token, full()), 204);
  await plain(await send(url, other.token, empty()), 204);
  const before = await rows(pool, other.id);

  const gone = await fetch(`${url}/auth/delete`, { method: "POST", headers: { authorization: `Bearer ${token}` } });
  assert.equal(gone.status, 204);
  assert.deepEqual(await rows(pool, id), []);
  assert.deepEqual(await rows(pool, other.id), before);
  await plain(await send(url, token, full()), 401, "die Sitzung des gelöschten Kontos");
  assert.deepEqual(await rows(pool, id), []);
});

test("AC-11: Löschen gleichzeitig mit dem Senden: nie 500, es bleibt keine Zeile", async (t) => {
  const { url, pool, account } = await dienst(t);
  const base = Date.parse("2026-12-06T09:00:00Z");
  for (let round = 0; round < 12; round++) {
    const { id, token } = await account(`sub.runde-${round}`);
    if (round % 2 === 0) await plain(await send(url, token, empty({ generatedAt: stamp(base) })), 204);
    const sends = many(6, (n) => send(url, token, empty({ generatedAt: stamp(base + n * 1000), items: many(40, (m) => item(m)) })));
    const remove = fetch(`${url}/auth/delete`, { method: "POST", headers: { authorization: `Bearer ${token}` } });
    const answers = await Promise.all([...sends.slice(0, 3), remove, ...sends.slice(3)]);
    for (const answer of answers) {
      await answer.text();
      assert.ok(answer.status === 204 || answer.status === 401, `Runde ${round}: Status ${answer.status}`);
    }
    assert.equal((await remove).status, 204, "das Löschen gelingt");
    assert.deepEqual(await rows(pool, id), [], `Runde ${round}: es bleibt keine Zeile`);
    assert.equal((await pool.query("SELECT count(*)::int AS n FROM accounts WHERE id = $1", [id])).rows[0].n, 0);
  }
});
