// T2, T11 (AC-2): Konten und Sitzungen; aus dem Healthy-Habits-Dienst (server/test/accounts.test.ts @ d3888a1) gekürzt auf accounts/sessions
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readdir } from "node:fs/promises";
import { join } from "node:path";
import type pg from "pg";
import { createSession, findOrCreate, resolveSession, SESSION_IDLE_DAYS } from "../src/accounts.ts";
import { migrate } from "../src/migrate.ts";
import { freshPool } from "./db.ts";

const migrations = join(import.meta.dirname, "../migrations");
async function migrated(t: Parameters<typeof freshPool>[0]): Promise<pg.Pool> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return pool;
}
const tokenHash = (token: string) => createHash("sha256").update(token).digest();

test("T2/AC-2: die Migrationen laufen einmal, sind lückenlos ab 001 und legen accounts und sessions an", async (t) => {
  const pool = await freshPool(t);
  const expected = (await readdir(migrations)).filter((name) => /\.sql$/i.test(name)).sort();
  assert.ok(expected.length >= 1);
  assert.equal(expected[0], "001_accounts.sql");
  expected.forEach((name, index) => assert.equal(name.slice(0, 3), String(index + 1).padStart(3, "0"), name));

  assert.deepEqual(await migrate(pool, migrations), expected);
  assert.deepEqual(await migrate(pool, migrations), []);
  for (const table of ["accounts", "sessions"]) {
    assert.notEqual((await pool.query("SELECT to_regclass($1) AS oid", [table])).rows[0].oid, null, table);
  }
});

test("AC-2: findOrCreate gibt ein Konto je apple_sub, auch bei gleichzeitigem Aufruf", async (t) => {
  const pool = await migrated(t);
  const [a, b] = await Promise.all([findOrCreate(pool, "sub.henning"), findOrCreate(pool, "sub.henning")]);
  assert.equal(a, b);
  assert.equal(await findOrCreate(pool, "sub.henning"), a);
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM accounts")).rows[0].n, 1);
  assert.notEqual(await findOrCreate(pool, "sub.andere"), a);
});

test("T11/AC-2: createSession gibt 43-Zeichen-Token aus und speichert nur deren SHA-256", async (t) => {
  const pool = await migrated(t);
  const id = await findOrCreate(pool, "sub.henning");
  const first = await createSession(pool, id);
  const second = await createSession(pool, id);
  assert.match(first, /^[A-Za-z0-9_-]{43}$/);
  assert.notEqual(first, second);
  for (const token of [first, second]) {
    const row = await pool.query("SELECT account_id FROM sessions WHERE token_hash = $1", [tokenHash(token)]);
    assert.equal(row.rows[0]?.account_id, id);
  }
  const rows = await pool.query("SELECT s::text AS line FROM sessions s");
  for (const { line } of rows.rows) assert.ok(!line.includes(first) && !line.includes(second), "Klartext in sessions");
});

test("AC-2: createSession für ein unbekanntes Konto scheitert am Fremdschlüssel", async (t) => {
  const pool = await migrated(t);
  await assert.rejects(createSession(pool, "kein-konto"), (error: Error & { code?: string }) => {
    assert.ok(["23503", "22P02"].includes(error.code ?? ""), error.message);
    return true;
  });
});

test("AC-2: resolveSession findet eine gültige Sitzung und frischt sie auf, alles andere ist null", async (t) => {
  const pool = await migrated(t);
  const id = await findOrCreate(pool, "sub.henning");
  const token = await createSession(pool, id);
  await pool.query("UPDATE sessions SET last_used_at = now() - interval '10 days'");

  assert.equal(await resolveSession(pool, token), id);
  const used = await pool.query("SELECT last_used_at > now() - interval '1 minute' AS later FROM sessions WHERE token_hash = $1", [tokenHash(token)]);
  assert.equal(used.rows[0].later, true);
  const flipped = (token[0] === "A" ? "B" : "A") + token.slice(1);
  for (const bad of ["unbekannt", "", flipped, undefined, 42] as unknown[]) {
    assert.equal(await resolveSession(pool, bad as string), null, String(bad));
  }
});

test("AC-2: Sitzungsablauf nach SESSION_IDLE_DAYS, Grenze genau, abgelaufene wird nicht belebt", async (t) => {
  const pool = await migrated(t);
  assert.equal(SESSION_IDLE_DAYS, 90);
  const id = await findOrCreate(pool, "sub.henning");
  const cases: [string, boolean][] = [
    ["interval '89 days'", true],
    ["interval '90 days' - interval '1 minute'", true],
    ["interval '90 days'", false],
    ["interval '91 days'", false],
  ];
  for (const [age, valid] of cases) {
    const token = await createSession(pool, id);
    await pool.query(`UPDATE sessions SET last_used_at = now() - (${age}) WHERE token_hash = $1`, [tokenHash(token)]);
    assert.equal(await resolveSession(pool, token), valid ? id : null, age);
  }
  const old = await createSession(pool, id);
  await pool.query("UPDATE sessions SET last_used_at = now() - interval '91 days' WHERE token_hash = $1", [tokenHash(old)]);
  const before = (await pool.query("SELECT last_used_at::text AS at FROM sessions WHERE token_hash = $1", [tokenHash(old)])).rows[0].at;
  assert.equal(await resolveSession(pool, old), null);
  assert.equal((await pool.query("SELECT last_used_at::text AS at FROM sessions WHERE token_hash = $1", [tokenHash(old)])).rows[0].at, before);
});

test("AC-12: die Kontofunktionen schreiben nichts in die Konsole, ein Fehler nennt weder Token noch apple_sub", async (t) => {
  const pool = await migrated(t);
  const written: string[] = [];
  const saved = { log: console.log, error: console.error, warn: console.warn, write: process.stdout.write };
  const capture = (...args: unknown[]) => { written.push(args.map(String).join(" ")); return true; };
  console.log = console.error = console.warn = capture;
  process.stdout.write = capture as typeof process.stdout.write;
  let failure: Error | undefined;
  let token = "";
  try {
    const id = await findOrCreate(pool, "sub.geheim");
    token = await createSession(pool, id);
    await resolveSession(pool, token);
    await createSession(pool, "kein-konto").catch((error: Error) => { failure = error; });
  } finally {
    Object.assign(console, { log: saved.log, error: saved.error, warn: saved.warn });
    process.stdout.write = saved.write;
  }
  assert.deepEqual(written, []);
  assert.ok(failure, "createSession für ein unbekanntes Konto muss scheitern");
  assert.ok(!failure.message.includes(token) && !failure.message.includes("sub.geheim"), failure.message);
});
