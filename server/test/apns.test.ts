// D7 (#287, AC-3 bis AC-7, AC-9): Weckruf gegen echtes Postgres, Versand gegen Schein-Empfänger und einen lokalen HTTP/2-Server.
// Kein Netz, kein echter Schlüssel: das Schlüsselpaar entsteht in jedem Lauf neu (Muster: Loose Ends apns.test.ts @ df675ef).
import { test } from "node:test";
import assert from "node:assert/strict";
import { createPublicKey, generateKeyPairSync, randomBytes, randomUUID, verify } from "node:crypto";
import http2 from "node:http2";
import { join } from "node:path";
import type pg from "pg";
import { findOrCreate } from "../src/accounts.ts";
import { type ApnsRequest, apnsConfigFromEnv, createWaker, http2Send, MIN_GAP_MS } from "../src/apns.ts";
import { listDevices, putDevice } from "../src/devices.ts";
import { migrate } from "../src/migrate.ts";
import { freshPool } from "./db.ts";

const migrations = join(import.meta.dirname, "../migrations");
const T0 = 1_800_000_000_000;
const TOPIC = "com.johannesemmrich.Restock";
const ORIGINS = { sandbox: "https://sandbox.example.test", production: "https://production.example.test" };
const pair = generateKeyPairSync("ec", { namedCurve: "P-256" });
const pem = (pair.privateKey.export({ type: "pkcs8", format: "pem" }) as string).replace(/\n/g, "\\n");
const env = { APNS_TEAM_ID: "TEAM123456", APNS_KEY_ID: "KEY1234567", APNS_PRIVATE_KEY: pem, APNS_TOPIC: TOPIC };
const config = apnsConfigFromEnv(env)!;
const hex = () => randomBytes(32).toString("hex");

async function migrated(t: Parameters<typeof freshPool>[0]): Promise<pg.Pool> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return pool;
}

type Reply = { status: number; body?: string } | Error;
// Schein-Empfänger: hält jede Anfrage fest, antwortet nach Schlange oder Vorgabe; die Zeit steht, bis der Test sie bewegt.
function harness(pool: pg.Pool, replies: Reply[] = [], fallback: Reply = { status: 200, body: "" }) {
  const clock = { now: T0 };
  const calls: ApnsRequest[] = [];
  const lines: string[] = [];
  const timers: { fn: () => void | Promise<void>; delay: number; cancelled: boolean }[] = [];
  const state = { onSend: undefined as undefined | ((request: ApnsRequest) => void | Promise<void>) };
  const send = async (request: ApnsRequest) => {
    calls.push(request);
    await state.onSend?.(request);
    const reply = replies.shift() ?? fallback;
    if (reply instanceof Error) throw reply;
    return { status: reply.status, body: reply.body ?? "" };
  };
  const schedule = (fn: () => void | Promise<void>, delay: number) => {
    const timer = { fn, delay, cancelled: false };
    timers.push(timer);
    return { cancel: () => { timer.cancelled = true; } };
  };
  const make = (over: Record<string, unknown> = {}) =>
    createWaker({ config, pool, send, now: () => clock.now, log: (line: string) => lines.push(line), origins: ORIGINS, minGapMs: MIN_GAP_MS, schedule, ...over });
  return { clock, calls, lines, timers, state, make };
}
const jwtOf = (request: ApnsRequest) => String(request.headers.authorization).replace(/^bearer /i, "");
const decode = (part: string) => JSON.parse(Buffer.from(part, "base64url").toString("utf8"));

test("AC-7: apnsConfigFromEnv: keine Variable ergibt undefined, vollständig eine Konfiguration", () => {
  assert.equal(apnsConfigFromEnv({}), undefined);
  assert.equal(apnsConfigFromEnv({ APNS_TEAM_ID: " ", APNS_TOPIC: "" }), undefined);
  assert.equal(config.topic, TOPIC);
  assert.equal(config.teamId, "TEAM123456");
  assert.equal(config.keyId, "KEY1234567");
});

test("AC-7: halbe oder kaputte Konfiguration wirft einen Fehler, der nur den Variablennamen nennt", () => {
  const cases: [Record<string, string>, RegExp][] = [
    [{ APNS_TEAM_ID: "TEAM123456" }, /^APNS_/],
    [{ ...env, APNS_TOPIC: "" }, /^APNS_TOPIC$/],
    [{ ...env, APNS_PRIVATE_KEY: "GEHEIMER-APNS-TEXT" }, /^APNS_PRIVATE_KEY$/],
    [{ ...env, APNS_PRIVATE_KEY: (generateKeyPairSync("rsa", { modulusLength: 2048 }).privateKey.export({ type: "pkcs8", format: "pem" }) as string).replace(/\n/g, "\\n") }, /^APNS_PRIVATE_KEY$/],
    [{ ...env, APNS_PRIVATE_KEY: (generateKeyPairSync("ec", { namedCurve: "P-384" }).privateKey.export({ type: "pkcs8", format: "pem" }) as string).replace(/\n/g, "\\n") }, /^APNS_PRIVATE_KEY$/],
  ];
  for (const [settings, name] of cases) {
    assert.throws(() => apnsConfigFromEnv(settings), (error: Error) => {
      assert.match(error.message, name);
      for (const secret of ["GEHEIMER", "TEAM123456", "KEY1234567", "BEGIN"]) assert.ok(!String(error.stack).includes(secret), `Fehler nennt ${secret}`);
      return true;
    });
  }
});

test("AC-3: wake sendet an jedes Gerät des Kontos genau eine stille Mitteilung, an kein Gerät eines anderen Kontos", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const other = await findOrCreate(pool, "sub.b");
  const [tokenA, tokenB, tokenC] = [hex(), hex(), hex()];
  await putDevice(pool, account, randomUUID(), { token: tokenA, environment: "sandbox" });
  await putDevice(pool, account, randomUUID(), { token: tokenB, environment: "production" });
  await putDevice(pool, other, randomUUID(), { token: tokenC, environment: "sandbox" });
  const h = harness(pool);
  await h.make().wake(account);
  assert.equal(h.calls.length, 2);
  const byToken = new Map(h.calls.map((call) => [call.path, call]));
  assert.deepEqual([...byToken.keys()].sort(), [`/3/device/${tokenA}`, `/3/device/${tokenB}`].sort());
  assert.equal(byToken.get(`/3/device/${tokenA}`)!.origin, ORIGINS.sandbox);
  assert.equal(byToken.get(`/3/device/${tokenB}`)!.origin, ORIGINS.production);
  for (const call of h.calls) {
    assert.deepEqual(JSON.parse(call.body), { aps: { "content-available": 1 }, restock: { v: 1 } });
    assert.equal(call.headers["apns-topic"], TOPIC);
    assert.equal(call.headers["apns-push-type"], "background");
    assert.equal(call.headers["apns-priority"], "5");
    const [head, claims, signature] = jwtOf(call).split(".");
    assert.deepEqual(decode(head), { alg: "ES256", kid: "KEY1234567" });
    assert.equal(decode(claims).iss, "TEAM123456");
    assert.equal(decode(claims).iat, Math.floor(T0 / 1000));
    assert.ok(verify("sha256", Buffer.from(`${head}.${claims}`), { key: createPublicKey(pair.publicKey), dsaEncoding: "ieee-p1363" }, Buffer.from(signature, "base64url")), "Signatur gültig");
  }
});

test("AC-4: höchstens eine Mitteilung je Gerät und Fenster, auch gleichzeitig; genau ein späterer Weckruf, danach Versand", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const h = harness(pool);
  const waker = h.make();
  await Promise.all(Array.from({ length: 5 }, () => waker.wake(account)));
  assert.equal(h.calls.length, 1, "gleichzeitig: genau eine");
  assert.equal(h.timers.filter((timer) => !timer.cancelled).length, 1, "genau ein späterer Weckruf, nicht einer je Aufruf");
  h.clock.now = T0 + 60_000;
  await waker.wake(account);
  assert.equal(h.calls.length, 1);
  assert.equal(h.timers.filter((timer) => !timer.cancelled).length, 1, "weiterhin nur einer");
  const timer = h.timers.find((entry) => !entry.cancelled)!;
  assert.ok(timer.delay > 0 && timer.delay <= MIN_GAP_MS, `Verzögerung im Fenster: ${timer.delay}`);
  h.clock.now = T0 + MIN_GAP_MS;
  await timer.fn();
  assert.equal(h.calls.length, 2, "der spätere Weckruf sendet");
});

test("AC-4: nach Neustart (neue Instanz, gleiche Datenbank) gilt die Grenze weiter", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const h = harness(pool);
  await h.make().wake(account);
  await h.make().wake(account);
  assert.equal(h.calls.length, 1);
  h.clock.now = T0 + MIN_GAP_MS + 1;
  await h.make().wake(account);
  assert.equal(h.calls.length, 2, "nach dem Fenster geht es wieder");
});

test("AC-4: ein später geplanter Weckruf für ein inzwischen gelöschtes Gerät entfällt still", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const h = harness(pool);
  const waker = h.make();
  await waker.wake(account);
  await waker.wake(account);
  await pool.query("DELETE FROM device_tokens WHERE account_id = $1", [account]);
  h.clock.now = T0 + MIN_GAP_MS;
  await h.timers.find((timer) => !timer.cancelled)!.fn();
  assert.equal(h.calls.length, 1);
});

test("AC-5: 410 Unregistered, 400 BadDeviceToken und 400 DeviceTokenNotForTopic löschen genau diese Zeile", async (t) => {
  const answers: Reply[] = [
    { status: 410, body: JSON.stringify({ reason: "Unregistered" }) },
    { status: 400, body: JSON.stringify({ reason: "BadDeviceToken" }) },
    { status: 400, body: JSON.stringify({ reason: "DeviceTokenNotForTopic" }) },
  ];
  for (const answer of answers) {
    const pool = await migrated(t);
    const account = await findOrCreate(pool, "sub.a");
    const [gone, stays] = [randomUUID(), randomUUID()];
    const goneToken = hex();
    await putDevice(pool, account, gone, { token: goneToken, environment: "sandbox" });
    await putDevice(pool, account, stays, { token: hex(), environment: "sandbox" });
    const h = harness(pool);
    const { status, body = "" } = answer as { status: number; body?: string };
    const waker = h.make({
      send: async (request: ApnsRequest) => {
        h.calls.push(request);
        return request.path.endsWith(goneToken) ? { status, body } : { status: 200, body: "" };
      },
    });
    await waker.wake(account);
    assert.deepEqual((await listDevices(pool, account)).map((row) => row.device), [stays], JSON.stringify(answer));
  }
});

test("AC-5: eine inzwischen neu registrierte Zeile mit anderem Token bleibt stehen", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const device = randomUUID();
  await putDevice(pool, account, device, { token: hex(), environment: "sandbox" });
  const fresh = hex();
  const h = harness(pool, [{ status: 410, body: JSON.stringify({ reason: "Unregistered" }) }]);
  h.state.onSend = async () => { await putDevice(pool, account, device, { token: fresh, environment: "sandbox" }); };
  await h.make().wake(account);
  const rows = await listDevices(pool, account);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].token, fresh);
});

test("AC-5: bei 5xx, 429, anderem 4xx, Verbindungsfehler und Zeitüberschreitung bleibt die Zeile, wake wirft nie", async (t) => {
  const failures: Reply[] = [
    { status: 500, body: "{}" }, { status: 503, body: "{}" }, { status: 429, body: JSON.stringify({ reason: "TooManyRequests" }) },
    { status: 400, body: JSON.stringify({ reason: "PayloadEmpty" }) }, { status: 403, body: JSON.stringify({ reason: "InvalidProviderToken" }) },
    { status: 410, body: "kein json" }, { status: 400, body: "" }, new Error("ECONNRESET"), new Error("Zeitüberschreitung"),
  ];
  for (const failure of failures) {
    const pool = await migrated(t);
    const account = await findOrCreate(pool, "sub.a");
    await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
    const h = harness(pool, [failure]);
    await assert.doesNotReject(h.make().wake(account));
    assert.equal((await listDevices(pool, account)).length, 1, JSON.stringify(failure instanceof Error ? failure.message : failure));
  }
});

test("AC-5: wake wirft auch bei kaputter Datenbank oder wirfelndem Log nicht", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const h = harness(pool, [{ status: 500, body: "{}" }]);
  await assert.doesNotReject(h.make({ log: () => { throw new Error("log kaputt"); } }).wake(account));
  const broken = { query: async () => { throw new Error("db weg"); }, connect: async () => { throw new Error("db weg"); } } as unknown as pg.Pool;
  await assert.doesNotReject(harness(broken).make({ pool: broken }).wake(account));
});

test("AC-6: 403 ExpiredProviderToken erneuert das JWT einmal und wiederholt einmal (nur bei altem JWT)", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const expired = { status: 403, body: JSON.stringify({ reason: "ExpiredProviderToken" }) };
  // Altes JWT (Uhr läuft nach dem ersten Senden über 20 Minuten): erneuern, einmal wiederholen.
  const old = harness(pool, [expired, { status: 200 }]);
  old.state.onSend = () => { if (old.calls.length === 1) old.clock.now += 21 * 60_000; };
  await old.make().wake(account);
  assert.equal(old.calls.length, 2);
  assert.notEqual(jwtOf(old.calls[0]), jwtOf(old.calls[1]), "neues JWT");
  assert.equal(decode(jwtOf(old.calls[1]).split(".")[1]).iat, Math.floor((T0 + 21 * 60_000) / 1000));
  // Zweimal abgelehnt: kein dritter Versuch.
  const pool2 = await migrated(t);
  const account2 = await findOrCreate(pool2, "sub.a");
  await putDevice(pool2, account2, randomUUID(), { token: hex(), environment: "sandbox" });
  const twice = harness(pool2, [expired, expired]);
  twice.state.onSend = () => { if (twice.calls.length === 1) twice.clock.now += 21 * 60_000; };
  await twice.make().wake(account2);
  assert.equal(twice.calls.length, 2);
  // Junges JWT: nicht erneuern, nicht wiederholen.
  const pool3 = await migrated(t);
  const account3 = await findOrCreate(pool3, "sub.a");
  await putDevice(pool3, account3, randomUUID(), { token: hex(), environment: "sandbox" });
  const young = harness(pool3, [expired]);
  await young.make().wake(account3);
  assert.equal(young.calls.length, 1);
});

test("AC-6: das JWT wird bis zu 50 Minuten wiederverwendet", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  for (let i = 0; i < 2; i++) await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const h = harness(pool);
  const waker = h.make();
  await waker.wake(account);
  assert.equal(jwtOf(h.calls[0]), jwtOf(h.calls[1]), "beide Geräte, ein JWT");
  await pool.query("UPDATE device_tokens SET last_woken_at = NULL");
  h.clock.now = T0 + 49 * 60_000;
  await waker.wake(account);
  assert.equal(jwtOf(h.calls[2]), jwtOf(h.calls[0]), "nach 49 Minuten dasselbe");
  await pool.query("UPDATE device_tokens SET last_woken_at = NULL");
  h.clock.now = T0 + 51 * 60_000;
  await waker.wake(account);
  assert.notEqual(jwtOf(h.calls[4]), jwtOf(h.calls[0]), "nach 51 Minuten ein neues");
});

test("AC-7: ohne Konfiguration ist der Waker ein No-op: nichts gesendet, nichts gelesen, kein Fehler", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const h = harness(pool);
  await h.make({ config: undefined }).wake(account);
  assert.equal(h.calls.length, 0);
  assert.equal(h.timers.length, 0);
  assert.equal((await listDevices(pool, account))[0].lastWokenAt, null, "Fenster nicht verbraucht");
});

test("AC-9: Logzeilen nennen weder Token noch Konto, Gerät, Schlüssel oder Nutzlast", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const device = randomUUID();
  const token = hex();
  await putDevice(pool, account, device, { token, environment: "sandbox" });
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "production" });
  const h = harness(pool, [{ status: 410, body: JSON.stringify({ reason: "Unregistered", apnsId: "x" }) }, new Error(`Verbindung zu ${token} verloren`)]);
  const waker = h.make();
  await waker.wake(account);
  await waker.wake(account);
  const text = h.lines.join("\n");
  assert.ok(text.length > 0, "es wird protokolliert");
  for (const secret of [token, account, device, "restock", "content-available", "BEGIN", pem.slice(40, 80), "KEY1234567", "TEAM123456", "bearer"]) {
    assert.ok(!text.toLowerCase().includes(secret.toLowerCase()), `Log nennt ${secret.slice(0, 12)}`);
  }
  const jwts = h.calls.map(jwtOf);
  for (const value of jwts) assert.ok(!text.includes(value), "Log nennt ein JWT");
});

// Lokaler HTTP/2-Server ohne TLS (h2c) für den echten Versandweg.
async function h2Server(t: Parameters<typeof freshPool>[0], handler: (headers: http2.IncomingHttpHeaders, body: string, respond: (status: number, body?: string) => void) => void) {
  const seen: { headers: http2.IncomingHttpHeaders; body: string }[] = [];
  const server = http2.createServer();
  server.on("stream", (stream, headers) => {
    let body = "";
    stream.setEncoding("utf8");
    stream.on("data", (chunk) => { body += chunk; });
    stream.on("end", () => {
      seen.push({ headers, body });
      handler(headers, body, (status, text = "") => { stream.respond({ ":status": status }); stream.end(text); });
    });
  });
  await new Promise<void>((done) => server.listen(0, "127.0.0.1", done));
  t.after(async () => { server.closeAllConnections?.(); await new Promise((done) => server.close(done)); });
  return { origin: `http://127.0.0.1:${(server.address() as { port: number }).port}`, seen };
}

test("AC-3/AC-5: http2Send spricht HTTP/2 mit Pfad, Köpfen und Nutzlast und liefert Status und Text", async (t) => {
  const server = await h2Server(t, (_headers, _body, respond) => respond(410, JSON.stringify({ reason: "Unregistered" })));
  const reply = await http2Send({ origin: server.origin, path: "/3/device/abcd", headers: { "apns-topic": TOPIC, authorization: "bearer x" }, body: "{\"a\":1}" }, 2000);
  assert.equal(reply.status, 410);
  assert.deepEqual(JSON.parse(reply.body), { reason: "Unregistered" });
  assert.equal(server.seen[0].headers[":path"], "/3/device/abcd");
  assert.equal(server.seen[0].headers[":method"], "POST");
  assert.equal(server.seen[0].headers["apns-topic"], TOPIC);
  assert.equal(server.seen[0].body, "{\"a\":1}");
});

test("AC-5: http2Send bricht nach der Zeitgrenze ab und wirft; Waker behält die Zeile", async (t) => {
  const server = await h2Server(t, () => {});
  await assert.rejects(http2Send({ origin: server.origin, path: "/3/device/abcd", headers: {}, body: "{}" }, 150));
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await putDevice(pool, account, randomUUID(), { token: hex(), environment: "sandbox" });
  const waker = createWaker({
    config, pool, now: () => T0, log: () => {}, origins: { sandbox: server.origin, production: server.origin }, minGapMs: MIN_GAP_MS,
    schedule: () => ({ cancel: () => {} }), timeoutMs: 150,
  });
  await assert.doesNotReject(waker.wake(account));
  assert.equal((await listDevices(pool, account)).length, 1);
  await assert.rejects(http2Send({ origin: "http://127.0.0.1:1", path: "/x", headers: {}, body: "{}" }, 500), "Verbindungsfehler wirft");
});
