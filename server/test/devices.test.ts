// D7 (#287, AC-1, AC-4): Geräte-Token je (Konto, Gerät) und die atomare Weckruf-Vergabe gegen echtes Postgres.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { join } from "node:path";
import type pg from "pg";
import { findOrCreate } from "../src/accounts.ts";
import { claimWake, dropToken, isDeviceId, listDevices, MAX_DEVICES, parseDevice, putDevice } from "../src/devices.ts";
import { migrate } from "../src/migrate.ts";
import { freshPool } from "./db.ts";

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
