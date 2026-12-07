// Übernommen aus Healthy-Habits-Dienst server/test/migrate.test.ts @ d3888a1
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtemp, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import pg from "pg";
import * as migrations from "../src/migrate.ts";
// AC-5: db.ts fails the run without DATABASE_URL, it is never skipped.
import { freshPool } from "./db.ts";

const { migrate, MIGRATE_LOCK_ID } = migrations;

// Files are written in the given order, which is deliberately not the number order.
async function migrationDir(files: Array<[string, string]>): Promise<string> {
  const dir = await mkdtemp(join(tmpdir(), "le-migrations-"));
  for (const [name, sql] of files) {
    await writeFile(join(dir, name), sql);
  }
  return dir;
}

async function tableExists(pool: pg.Pool, name: string): Promise<boolean> {
  const result = await pool.query("SELECT to_regclass($1) AS oid", [name]);
  return result.rows[0].oid !== null;
}

async function remembered(pool: pg.Pool): Promise<string[]> {
  const result = await pool.query("SELECT name FROM schema_migrations ORDER BY name");
  return result.rows.map((row: { name: string }) => row.name);
}

const three: Array<[string, string]> = [
  ["003_uses_second.sql", "INSERT INTO second (id) VALUES (1);"],
  ["001_first.sql", "CREATE TABLE first (id int);"],
  ["002_second.sql", "CREATE TABLE second (id int);"],
];

test("AC-1: applies migrations in number order and returns their names in that order", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir(three);

  const applied = await migrate(pool, dir);

  assert.deepEqual(applied, ["001_first.sql", "002_second.sql", "003_uses_second.sql"]);
  const rows = await pool.query("SELECT id FROM second");
  assert.equal(rows.rowCount, 1);
});

test("AC-2: a second run applies nothing, a new file alone is applied", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir(three);
  await migrate(pool, dir);

  assert.deepEqual(await migrate(pool, dir), []);
  assert.deepEqual(await remembered(pool), ["001_first.sql", "002_second.sql", "003_uses_second.sql"]);
  assert.equal((await pool.query("SELECT id FROM second")).rowCount, 1);

  await writeFile(join(dir, "004_third.sql"), "CREATE TABLE third (id int);");
  assert.deepEqual(await migrate(pool, dir), ["004_third.sql"]);
  assert.equal((await remembered(pool)).length, 4);
});

test("AC-3: a broken migration rolls back completely and rethrows the Postgres error", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir([
    ["001_first.sql", "CREATE TABLE first (id int);"],
    ["002_broken.sql", "CREATE TABLE kept_out (id int);\nSELECT * FROM no_such_table;"],
  ]);

  await assert.rejects(migrate(pool, dir), (error: unknown) => {
    assert.ok(error instanceof Error);
    assert.equal((error as Error & { code?: string }).code, "42P01");
    assert.match(error.message, /no_such_table/);
    return true;
  });

  assert.equal(await tableExists(pool, "kept_out"), false);
  assert.equal(await tableExists(pool, "first"), true);
  assert.deepEqual(await remembered(pool), ["001_first.sql"]);
});

test("AC-4: a gap in the numbers is refused before anything is applied", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir([
    ["001_first.sql", "CREATE TABLE first (id int);"],
    ["003_third.sql", "CREATE TABLE third (id int);"],
  ]);

  await assert.rejects(migrate(pool, dir), /Lücke.*002/);

  assert.equal(await tableExists(pool, "first"), false);
  assert.equal(await tableExists(pool, "schema_migrations"), false);
});

test("AC-4: a duplicate number is refused before anything is applied", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir([
    ["001_first.sql", "CREATE TABLE first (id int);"],
    ["002_a.sql", "CREATE TABLE a (id int);"],
    ["002_b.sql", "CREATE TABLE b (id int);"],
  ]);

  await assert.rejects(migrate(pool, dir), /doppelt.*002/);

  assert.equal(await tableExists(pool, "first"), false);
  assert.equal(await tableExists(pool, "schema_migrations"), false);
});

test("AC-4: a misnamed .sql file is refused before anything is applied, README.md is ignored", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir([
    ["001_first.sql", "CREATE TABLE first (id int);"],
    ["01_x.sql", "CREATE TABLE x (id int);"],
    ["README.md", "not a migration"],
  ]);

  await assert.rejects(migrate(pool, dir), /falsch benannt.*01_x\.sql/);

  assert.equal(await tableExists(pool, "first"), false);
  assert.equal(await tableExists(pool, "schema_migrations"), false);
});

test("AC-4: a README.md beside the migrations does not disturb the run", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir([...three, ["README.md", "not a migration"]]);

  assert.deepEqual(await migrate(pool, dir), ["001_first.sql", "002_second.sql", "003_uses_second.sql"]);
});

test("AC-4: number 000 is refused as invalid, not as a duplicate", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir([
    ["000_a.sql", "CREATE TABLE a (id int);"],
    ["001_first.sql", "CREATE TABLE first (id int);"],
  ]);

  await assert.rejects(migrate(pool, dir), /000.*ungültig/);

  assert.equal(await tableExists(pool, "schema_migrations"), false);
});

// The sleep keeps the first migration open long enough that parallel runs overlap on it.
const slowThree: Array<[string, string]> = [
  ["001_first.sql", "SELECT pg_sleep(0.3);\nCREATE TABLE first (id int);"],
  ["002_second.sql", "CREATE TABLE second (id int);"],
  ["003_uses_second.sql", "INSERT INTO second (id) VALUES (1);"],
];

async function parallelRuns(t: Parameters<typeof freshPool>[0], runs: number): Promise<void> {
  const pool = await freshPool(t);
  const dir = await migrationDir(slowThree);

  const results = await Promise.allSettled(Array.from({ length: runs }, () => migrate(pool, dir)));

  const rejected = results.filter((result) => result.status === "rejected");
  assert.deepEqual(rejected, [], "every parallel run succeeds");
  const lists = results.map((result) => (result as PromiseFulfilledResult<string[]>).value);
  const all = lists.flat();
  assert.deepEqual([...all].sort(), ["001_first.sql", "002_second.sql", "003_uses_second.sql"]);
  assert.equal(new Set(all).size, all.length, "no migration is applied by two runs");
  assert.deepEqual(await remembered(pool), ["001_first.sql", "002_second.sql", "003_uses_second.sql"]);
  assert.equal((await pool.query("SELECT id FROM second")).rowCount, 1);
}

test("AC-2: two runs at once apply every migration exactly once (S3)", async (t) => {
  await parallelRuns(t, 2);
});

test("AC-2: three runs at once apply every migration exactly once (S3)", async (t) => {
  await parallelRuns(t, 3);
});

async function within<T>(ms: number, work: Promise<T>): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error(`nicht binnen ${ms} ms fertig`)), ms);
  });
  try {
    return await Promise.race([work, timeout]);
  } finally {
    clearTimeout(timer);
  }
}

// Advisory locks are reentrant per session: a pooled connection that still held the lock would report it free.
// So the probe opens its own new connection. Other test files migrate at the same time and may hold the lock
// for a moment, so the probe queues for it (#286: with more database tests a try-lock never got its turn, the waiting
// migrations were always first). A lock that was left behind never comes free: the probe then runs into the timeout.
async function lockIsFree(): Promise<boolean> {
  const client = new pg.Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  try {
    await client.query("SET lock_timeout = '20s'");
    await client.query("SELECT pg_advisory_lock($1)", [MIGRATE_LOCK_ID]);
    await client.query("SELECT pg_advisory_unlock($1)", [MIGRATE_LOCK_ID]);
    return true;
  } catch {
    return false;
  } finally {
    await client.end();
  }
}

test("AC-3: after a failed run the lock is free and a repaired run finishes (S3)", async (t) => {
  const pool = await freshPool(t);
  const dir = await migrationDir([
    ["001_first.sql", "CREATE TABLE first (id int);"],
    ["002_broken.sql", "SELECT * FROM no_such_table;"],
  ]);
  await assert.rejects(migrate(pool, dir), /no_such_table/);

  assert.equal(typeof MIGRATE_LOCK_ID, "number");
  assert.equal(await lockIsFree(), true);
  await writeFile(join(dir, "002_broken.sql"), "CREATE TABLE second (id int);");
  assert.deepEqual(await within(5000, migrate(pool, dir)), ["002_broken.sql"]);
  assert.deepEqual(await remembered(pool), ["001_first.sql", "002_broken.sql"]);
});

test("AC-3: a failed ROLLBACK keeps the original error, discards the connection and skips the unlock (S3)", async () => {
  const dir = await migrationDir([["001_first.sql", "BROKEN"]]);
  const original = new Error("migration kaputt");
  const sent: string[] = [];
  const released: unknown[] = [];
  const client = {
    query: async (sql: string) => {
      sent.push(sql);
      if (sql === "BROKEN") throw original;
      if (sql === "ROLLBACK") throw new Error("rollback kaputt");
      return { rows: [] };
    },
    release: (arg?: unknown) => {
      released.push(arg);
    },
  };
  const fake = { connect: async () => client } as unknown as pg.Pool;

  await assert.rejects(migrate(fake, dir), (error: unknown) => error === original);
  assert.equal(released.length, 1);
  assert.ok(released[0]);
  assert.ok(sent.includes("ROLLBACK"));
  assert.equal(sent.some((sql) => sql.includes("pg_advisory_unlock")), false);
});

test("AC-4: a gap is refused without ever connecting to the database (S3)", async () => {
  const dir = await migrationDir([
    ["001_first.sql", "CREATE TABLE first (id int);"],
    ["003_third.sql", "CREATE TABLE third (id int);"],
  ]);
  let touched = 0;
  const counting = {
    connect: async () => {
      touched++;
      throw new Error("connect darf nicht aufgerufen werden");
    },
    query: async () => {
      touched++;
      throw new Error("query darf nicht aufgerufen werden");
    },
  } as unknown as pg.Pool;

  await assert.rejects(migrate(counting, dir), /Lücke.*002/);
  assert.equal(touched, 0);
});

test("AC-5: without DATABASE_URL the test run fails and names the variable", () => {
  const env = { ...process.env };
  delete env.DATABASE_URL;
  // Inherited from node --test, it would make the child report to us and exit 0.
  delete env.NODE_TEST_CONTEXT;
  const child = spawnSync(process.execPath, ["--test", import.meta.filename], { env, encoding: "utf8" });

  assert.notEqual(child.status, 0);
  assert.match(child.stdout + child.stderr, /DATABASE_URL/);
});
