// D7 (#287, AC-1, AC-4): Geräte-Token je (Konto, Gerät) und die atomare Weckruf-Vergabe gegen echtes Postgres.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { join } from "node:path";
import pg from "pg";
import { createSession, findOrCreate, SESSION_IDLE_DAYS } from "../src/accounts.ts";
import * as devices from "../src/devices.ts";
import { claimWake, dropToken, isDeviceId, listDevices, MAX_DEVICES, parseDevice, putDevice } from "../src/devices.ts";
import { migrate } from "../src/migrate.ts";
import { freshPool } from "./db.ts";
import { fillAccount, OWN_TABLES } from "./fixtures.ts";
import { service } from "./service.ts";

const migrations = join(import.meta.dirname, "../migrations");
const hex = (bytes = 32) => randomBytes(bytes).toString("hex");
const GAP = 15 * 60_000;
async function migrated(t: Parameters<typeof freshPool>[0]): Promise<pg.Pool> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return pool;
}

test("AC-1: parseDevice nimmt nur Hex gerader Länge 64…200 und bekannte Umgebungen", () => {
  assert.deepEqual(parseDevice({ token: "ab".repeat(32), environment: "sandbox" }), { token: "ab".repeat(32), environment: "sandbox" });
  assert.equal(parseDevice({ token: "AB".repeat(100), environment: "production" })?.environment, "production");
  const bad: unknown[] = [
    null, "x", [], {}, { token: "ab".repeat(32) }, { environment: "sandbox" },
    { token: "ab".repeat(31), environment: "sandbox" }, { token: "ab".repeat(101), environment: "sandbox" },
    { token: "ab".repeat(32) + "a", environment: "sandbox" }, { token: "zz".repeat(32), environment: "sandbox" },
    { token: 42, environment: "sandbox" }, { token: "ab".repeat(32), environment: "dev" }, { token: "ab".repeat(32), environment: 1 },
  ];
  for (const body of bad) assert.equal(parseDevice(body), null, JSON.stringify(body));
});

test("AC-1/AC-2: isDeviceId verlangt eine UUID", () => {
  assert.equal(isDeviceId(randomUUID()), true);
  for (const value of [null, "", "abc", "0b7d5e3c-1111-4000-8000-00000000000", `${randomUUID()}x`, 5]) assert.equal(isDeviceId(value), false, String(value));
});

test("AC-1: putDevice schreibt eine Zeile, ersetzt sie beim selben Gerät und behält last_woken_at", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const device = randomUUID();
  await putDevice(pool, account, device, { token: hex(), environment: "sandbox" });
  assert.equal((await listDevices(pool, account)).length, 1);
  assert.ok(await claimWake(pool, account, device, new Date(1_800_000_000_000), GAP));
  const second = hex();
  await putDevice(pool, account, device, { token: second, environment: "production" });
  const rows = await listDevices(pool, account);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].token, second);
  assert.equal(rows[0].environment, "production");
  assert.equal(rows[0].lastWokenAt?.getTime(), 1_800_000_000_000, "last_woken_at bleibt");
});

test("AC-1: ein Token gehört genau einem Gerät: Umzug zu anderem Konto oder Gerät, nie zwei Zeilen", async (t) => {
  const pool = await migrated(t);
  const a = await findOrCreate(pool, "sub.a");
  const b = await findOrCreate(pool, "sub.b");
  const token = hex();
  const dev1 = randomUUID();
  const dev2 = randomUUID();
  await putDevice(pool, a, dev1, { token, environment: "sandbox" });
  await putDevice(pool, b, dev2, { token, environment: "sandbox" });
  assert.equal((await listDevices(pool, a)).length, 0, "verlässt das alte Konto");
  assert.equal((await listDevices(pool, b)).length, 1);
  await putDevice(pool, b, dev1, { token, environment: "sandbox" });
  assert.deepEqual((await listDevices(pool, b)).map((row) => row.device), [dev1], "auch innerhalb des Kontos nur ein Gerät");
  assert.equal(Number((await pool.query("SELECT count(*) FROM device_tokens WHERE token = $1", [token])).rows[0].count), 1);
});

test("AC-1: über MAX_DEVICES Geräte je Konto weichen die ältesten, nie das gerade geschriebene", async (t) => {
  const pool = await migrated(t);
  assert.equal(MAX_DEVICES, 10);
  const account = await findOrCreate(pool, "sub.a");
  const other = await findOrCreate(pool, "sub.b");
  await putDevice(pool, other, randomUUID(), { token: hex(), environment: "sandbox" });
  const ids: string[] = [];
  for (let i = 0; i < 12; i++) {
    ids.push(randomUUID());
    await putDevice(pool, account, ids[i], { token: hex(), environment: "sandbox" });
    // Jedes Gerät bekommt einen eigenen, aufsteigenden Zeitstempel; das jeweils jüngste ist das gerade geschriebene.
    await pool.query("UPDATE device_tokens SET updated_at = now() + make_interval(secs => $2) WHERE account_id = $1 AND device = $3", [account, i, ids[i]]);
  }
  const kept = (await listDevices(pool, account)).map((row) => row.device).sort();
  assert.equal(kept.length, 10);
  assert.deepEqual(kept, ids.slice(2).sort(), "die zwei ältesten sind weg");
  assert.equal((await listDevices(pool, other)).length, 1, "anderes Konto unberührt");
});

test("AC-5: dropToken löscht genau die Zeile mit diesem Token in dieser Umgebung", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const [d1, d2] = [randomUUID(), randomUUID()];
  const [t1, t2] = [hex(), hex()];
  await putDevice(pool, account, d1, { token: t1, environment: "sandbox" });
  await putDevice(pool, account, d2, { token: t2, environment: "sandbox" });
  await dropToken(pool, t1, "production");
  assert.equal((await listDevices(pool, account)).length, 2, "falsche Umgebung löscht nichts");
  await dropToken(pool, t1, "sandbox");
  assert.deepEqual((await listDevices(pool, account)).map((row) => row.device), [d2]);
});

test("AC-4: claimWake vergibt je Gerät höchstens einmal je Fenster, auch bei gleichzeitigen Aufrufen", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const device = randomUUID();
  const token = hex();
  await putDevice(pool, account, device, { token, environment: "sandbox" });
  const t0 = new Date(1_800_000_000_000);
  const results = await Promise.all(Array.from({ length: 10 }, () => claimWake(pool, account, device, t0, GAP)));
  assert.equal(results.filter((row) => row !== null).length, 1, "genau einer bekommt die Zeile");
  assert.deepEqual(results.find((row) => row !== null), { token, environment: "sandbox" });
  assert.equal(await claimWake(pool, account, device, new Date(t0.getTime() + GAP - 1), GAP), null, "1 ms vor Fensterende");
  assert.ok(await claimWake(pool, account, device, new Date(t0.getTime() + GAP), GAP), "genau am Fensterende");
  assert.equal(await claimWake(pool, account, randomUUID(), t0, GAP), null, "unbekanntes Gerät");
});

// #389: der Aufräumlauf. Gealtert wird durch Zurückdatieren der Zeilen, die Zeit ist die Uhr der Datenbank.
async function oldDevice(pool: pg.Pool, account: string, age: string): Promise<string> {
  const device = randomUUID();
  await putDevice(pool, account, device, { token: hex(), environment: "production" });
  await pool.query("UPDATE device_tokens SET updated_at = now() - $3::interval WHERE account_id = $1 AND device = $2", [account, device, age]);
  return device;
}
const ageSessions = (pool: pg.Pool, account: string, age: string) =>
  pool.query("UPDATE sessions SET last_used_at = now() - $2::interval WHERE account_id = $1", [account, age]);
const devicesOf = async (pool: pg.Pool, account: string) => (await listDevices(pool, account)).map((row) => row.device).sort();

test("#389-T1: ohne gültige Sitzung geht die Gerätezeile, nach Ablauf der letzten wie ganz ohne Sitzung", async (t) => {
  const pool = await migrated(t);
  const [expired, none] = [await findOrCreate(pool, "sub.a"), await findOrCreate(pool, "sub.b")];
  await createSession(pool, expired);
  await ageSessions(pool, expired, `${SESSION_IDLE_DAYS} days 1 minute`);
  await oldDevice(pool, expired, "61 minutes");
  await oldDevice(pool, none, "61 minutes");
  assert.equal(await devices.dropStaleDevices(pool), 2, "liefert die Anzahl");
  assert.deepEqual(await devicesOf(pool, expired), []);
  assert.deepEqual(await devicesOf(pool, none), []);
});

test("#389-T2: eine gültige Sitzung hält die Gerätezeile, auch neben abgelaufenen", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  for (let i = 0; i < 2; i++) await createSession(pool, account);
  await ageSessions(pool, account, "200 days");
  await createSession(pool, account);
  await pool.query("UPDATE sessions SET last_used_at = now() - make_interval(days => $1) + interval '1 minute' WHERE last_used_at > now() - interval '1 day'", [SESSION_IDLE_DAYS]);
  const device = await oldDevice(pool, account, "3 days");
  // Ein fremdes Konto ohne Sitzung: dessen Zeile geht, die eigene bleibt.
  await oldDevice(pool, await findOrCreate(pool, "sub.b"), "3 days");
  assert.equal(await devices.dropStaleDevices(pool), 1);
  assert.deepEqual(await devicesOf(pool, account), [device]);
});

test("#389-T3: bei aktivem Konto geht nur das Gerät, das sich über 90 Tage nicht gemeldet hat", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await createSession(pool, account);
  const active = await oldDevice(pool, account, "1 day");
  const barely = await oldDevice(pool, account, `${SESSION_IDLE_DAYS} days -1 minute`);
  const silent = await oldDevice(pool, account, `${SESSION_IDLE_DAYS} days 1 minute`);
  // Ein eben gesendeter Weckruf ist kein Lebenszeichen des Geräts.
  assert.ok(await claimWake(pool, account, silent, new Date(), GAP));
  assert.equal(await devices.dropStaleDevices(pool), 1);
  assert.deepEqual(await devicesOf(pool, account), [active, barely].sort());
});

test("#389-T4: eine Zeile unter einer Stunde bleibt auch ohne gültige Sitzung", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const fresh = await oldDevice(pool, account, "59 minutes");
  assert.equal(await devices.dropStaleDevices(pool), 0);
  assert.deepEqual(await devicesOf(pool, account), [fresh]);
});

test("#389-T4: meldet sich das Gerät neu, während der Lauf auf seine Zeile wartet, bleibt sie", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  const device = await oldDevice(pool, account, "100 days");
  // Wie viele Verbindungen gerade auf eine Sperre an device_tokens dieses Schemas warten.
  const waiting = async (count: number) => {
    const deadline = Date.now() + 10_000;
    for (;;) {
      const { rows } = await pool.query(`SELECT count(DISTINCT a.pid)::int AS n FROM pg_stat_activity a JOIN pg_locks l ON l.pid = a.pid
        WHERE a.wait_event_type = 'Lock' AND l.relation = 'device_tokens'::regclass`);
      if (rows[0].n === count) return;
      assert.ok(Date.now() < deadline, `es warten ${rows[0].n} statt ${count}`);
      await new Promise((done) => setTimeout(done, 20));
    }
  };
  const holder = await pool.connect();
  let register: Promise<void> | undefined;
  let sweep: Promise<number> | undefined;
  try {
    await holder.query("BEGIN");
    await holder.query("SELECT 1 FROM device_tokens WHERE device = $1 FOR UPDATE", [device]);
    // Erst reiht sich die Neumeldung ein, dann der Lauf; die neue Sitzung entsteht nach dessen Schnappschuss.
    register = putDevice(pool, account, device, { token: hex(), environment: "production" });
    await waiting(1);
    sweep = devices.dropStaleDevices(pool);
    await waiting(2);
    await createSession(pool, account);
  } finally {
    await holder.query("ROLLBACK");
    holder.release();
    await Promise.allSettled([register, sweep]);
  }
  await register;
  assert.equal(await sweep, 0);
  assert.deepEqual(await devicesOf(pool, account), [device]);
});

test("#389-T5: der Lauf ändert nur device_tokens, ein zweiter entfernt nichts", async (t) => {
  const pool = await migrated(t);
  const account = await findOrCreate(pool, "sub.a");
  await fillAccount(pool, account);
  await ageSessions(pool, account, "91 days");
  await pool.query("UPDATE device_tokens SET updated_at = now() - interval '2 hours'");
  const others = OWN_TABLES.filter((table) => table !== "device_tokens");
  const snapshot = async () => Object.fromEntries(await Promise.all(others.map(async (table) =>
    [table, (await pool.query(`SELECT to_jsonb(x)::text AS row FROM ${table} x ORDER BY 1`)).rows.map((entry) => entry.row)])));
  const before = await snapshot();
  for (const table of ["accounts", "sessions", "oauth_records", "transcripts", "orders"]) assert.ok(before[table].length > 0, `${table} ist gefüllt`);
  assert.equal(await devices.dropStaleDevices(pool), 1);
  assert.deepEqual(await snapshot(), before);
  assert.deepEqual(await devicesOf(pool, account), []);
  assert.equal(await devices.dropStaleDevices(pool), 0);
});

test("#389-T6: ein entferntes Gerät steht nach der nächsten Meldung über POST /app/device wieder da", async (t) => {
  const running = await service(t);
  await running.ready;
  const pool = new pg.Pool({ connectionString: running.databaseUrl });
  t.after(() => pool.end());
  const account = await findOrCreate(pool, "sub.henning");
  const session = await createSession(pool, account);
  const device = await oldDevice(pool, account, "91 days");
  assert.equal(await devices.dropStaleDevices(pool), 1);
  assert.deepEqual(await devicesOf(pool, account), []);
  const answer = await fetch(`${running.url}/app/device`, {
    method: "POST", body: JSON.stringify({ token: hex(), environment: "production" }),
    headers: { authorization: `Bearer ${session}`, "x-device": device, "content-type": "application/json" },
  });
  assert.equal(answer.status, 204);
  assert.deepEqual(await devicesOf(pool, account), [device]);
  assert.equal(await devices.dropStaleDevices(pool), 0, "die neue Meldung zählt als Lebenszeichen");
});
