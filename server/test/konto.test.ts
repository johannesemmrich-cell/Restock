// AC-5, AC-6, AC-7 (Issue #282): Tür, Abmelden, Löschen gegen echtes Postgres; die Vorlage steht in server/test/accounts.test.ts @ d3888a1 (Healthy Habits)
import { test } from "node:test";
import assert from "node:assert/strict";
import { join } from "node:path";
import type pg from "pg";
import * as accounts from "../src/accounts.ts";
import { admit, createSession, deleteAccount, endSession, findOrCreate, resolveSession } from "../src/accounts.ts";
import { encryptToken, storeRefreshToken } from "../src/apple-vault.ts";
import { migrate } from "../src/migrate.ts";
import { start } from "../src/main.ts";
import { freshPool } from "./db.ts";
import { fillAccount, fillGrantId, noRows, OWN_TABLES, ownRows } from "./fixtures.ts";

const migrations = join(import.meta.dirname, "../migrations");
async function migrated(t: Parameters<typeof freshPool>[0]): Promise<pg.Pool> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return pool;
}
const count = async (pool: pg.Pool, table: string) => Number((await pool.query(`SELECT count(*) FROM ${table}`)).rows[0].count);

test("AC-7: die Migration 002 legt apple_tokens an, Schlüssel (Konto, Client), Fremdschlüssel auf accounts", async (t) => {
  const pool = await migrated(t);
  assert.notEqual((await pool.query("SELECT to_regclass('apple_tokens') AS oid")).rows[0].oid, null);
  const id = await findOrCreate(pool, "sub.a");
  const blob = encryptToken(Buffer.alloc(32, 1), id, "T");
  assert.equal(await storeRefreshToken(pool, id, blob, "client.a"), true);
  assert.equal(await storeRefreshToken(pool, id, blob, "client.b"), true);
  assert.equal(await storeRefreshToken(pool, id, blob, "client.a"), true, "dasselbe Paar ersetzt");
  assert.equal(await count(pool, "apple_tokens"), 2);
  assert.equal(await storeRefreshToken(pool, "kein-konto", blob, "client.a"), false);
});

test("AC-5: die Tür lässt nur Kennungen von der Liste ein, auch bei bestehendem Konto, und schreibt sonst nichts", async (t) => {
  const pool = await migrated(t);
  const list = new Set(["sub-a", "sub-b"]);
  assert.equal(await admit(pool, "sub-x", list), null);
  assert.equal(await count(pool, "accounts"), 0, "nichts geschrieben");
  const a = await admit(pool, "sub-a", list);
  assert.ok(typeof a === "string" && a !== "");
  assert.equal(await admit(pool, "sub-a", list), a, "dasselbe Konto");
  const same = await Promise.all(Array.from({ length: 8 }, () => admit(pool, "sub-b", list)));
  assert.equal(new Set(same).size, 1, "gleichzeitig: ein Konto");
  assert.equal(await count(pool, "accounts"), 2);
  assert.equal(await admit(pool, "sub-a", new Set(["sub-b"])), null, "bestehendes Konto, Kennung nicht mehr auf der Liste");
});

// Issue #299: die offene Tür mit Tagesgrenze neuer Konten; Muster aus henemm/loose-ends (server/test/accounts.test.ts @ bf1fccf).
const open = (perDay: number) => ({ open: true as const, perDay });
const age = (pool: pg.Pool, hours: number, where = "true") =>
  pool.query(`UPDATE accounts SET created_at = now() - make_interval(hours => $1) WHERE ${where}`, [hours]);

test("#299 T1/AC-2, AC-3: offene Tür lässt jede Kennung ein, bis die Grenze erreicht ist; danach null und nichts geschrieben", async (t) => {
  const pool = await migrated(t);
  const ids = [];
  for (const sub of ["sub-1", "sub-2", "sub-3"]) ids.push(await accounts.admit(pool, sub, open(3)));
  for (const id of ids) assert.equal(typeof id, "string");
  assert.equal(new Set(ids).size, 3);
  const before = (await pool.query("SELECT * FROM accounts ORDER BY id")).rows;
  assert.equal(await accounts.admit(pool, "sub-4", open(3)), null);
  assert.deepEqual((await pool.query("SELECT * FROM accounts ORDER BY id")).rows, before, "Abweisung hat geschrieben");
});

test("#299 T2/AC-4: ein Bestandskonto kommt auch über der Grenze hinein", async (t) => {
  const pool = await migrated(t);
  const first = await accounts.admit(pool, "sub-1", open(2));
  await accounts.admit(pool, "sub-2", open(2));
  assert.equal(await accounts.admit(pool, "sub-3", open(2)), null);
  assert.equal(await accounts.admit(pool, "sub-1", open(2)), first);
  assert.equal(await accounts.admit(pool, "sub-1", open(1)), first, "auch weit über der Grenze");
  assert.equal(await count(pool, "accounts"), 2);
});

test("#299 T3/AC-2: gezählt wird gleitend über 24 Stunden, gelöschte Konten zählen nicht", async (t) => {
  const pool = await migrated(t);
  await findOrCreate(pool, "sub-alt-1");
  const gone = await findOrCreate(pool, "sub-alt-2");
  await age(pool, 23);
  assert.equal(await accounts.admit(pool, "sub-neu-1", open(2)), null, "23 Stunden alte Konten zählen");
  await age(pool, 25);
  assert.equal(typeof (await accounts.admit(pool, "sub-neu-1", open(2))), "string", "25 Stunden alte Konten zählen nicht");
  await age(pool, 23, "apple_sub LIKE 'sub-alt-%'");
  assert.equal(await accounts.admit(pool, "sub-neu-2", open(3)), null);
  assert.equal((await deleteAccount(pool, gone)).deleted, true);
  assert.equal(typeof (await accounts.admit(pool, "sub-neu-2", open(3))), "string", "ein gelöschtes Konto macht seinen Platz frei");
});

test("#299 T4/AC-4: gleichzeitig entstehen genau so viele Konten wie erlaubt, dieselbe Kennung ergibt ein Konto", async (t) => {
  const pool = await migrated(t);
  (pool as unknown as { options: { max: number } }).options.max = 16;
  const results = await Promise.all(Array.from({ length: 12 }, (_, i) => accounts.admit(pool, `sub-${i}`, open(5))));
  assert.equal(results.filter((id) => typeof id === "string").length, 5, JSON.stringify(results));
  assert.equal(results.filter((id) => id === null).length, 7);
  assert.equal(await count(pool, "accounts"), 5);

  const fresh = await migrated(t);
  (fresh as unknown as { options: { max: number } }).options.max = 16;
  const same = await Promise.all(Array.from({ length: 8 }, () => accounts.admit(fresh, "sub-gleich", open(5))));
  assert.equal(new Set(same).size, 1);
  assert.equal(typeof same[0], "string");
  assert.equal(await count(fresh, "accounts"), 1);
});

test("#299 T5/AC-3: nach Ablehnungen ist keine Verbindung und keine Transaktion offen", async (t) => {
  const pool = await migrated(t);
  assert.equal(typeof (await accounts.admit(pool, "sub-1", open(1))), "string");
  for (let i = 0; i < 3; i++) assert.equal(await accounts.admit(pool, `sub-neu-${i}`, open(1)), null);
  assert.equal(pool.waitingCount, 0);
  assert.equal(pool.idleCount, pool.totalCount, "jede Verbindung zurück im Pool");
  // Je Verbindung: außerhalb einer Transaktion ist now() der Beginn genau dieser Anweisung.
  const clients = await Promise.all(Array.from({ length: pool.totalCount }, () => pool.connect()));
  try {
    for (const client of clients) {
      assert.equal((await client.query("SELECT now() = statement_timestamp() AS outside")).rows[0].outside, true, "offene Transaktion");
    }
  } finally {
    for (const client of clients) client.release();
  }
});

test("#299 T6/AC-5: doorFromEnv verlangt eine Liste oder „*“ und nennt nie einen Wert", () => {
  const read = (subs?: string, perDay?: string) => accounts.doorFromEnv({
    ...(subs === undefined ? {} : { ALLOWED_APPLE_SUBS: subs }), ...(perDay === undefined ? {} : { NEW_ACCOUNTS_PER_DAY: perDay }),
  });
  const refuses = (variable: string, subs?: string, perDay?: string) => {
    const label = `${subs} / ${perDay}`;
    assert.throws(() => read(subs, perDay), (error: Error) => {
      assert.equal(error.message, variable, label);
      // Der Stack trägt keine Rahmen: also auch kein Bruchstück eines Werts.
      assert.equal(error.stack, `Error: ${variable}`, label);
      return true;
    }, label);
  };
  assert.deepEqual(read("a, b ,c"), new Set(["a", "b", "c"]));
  assert.deepEqual(read("nur-eine"), new Set(["nur-eine"]));
  assert.deepEqual(read("nur-eine", " "), new Set(["nur-eine"]));
  assert.deepEqual(read("*"), open(20));
  assert.deepEqual(read(" * "), open(20));
  assert.deepEqual(read("*", ""), open(20));
  assert.deepEqual(read("*", "1"), open(1));
  assert.deepEqual(read("*", "10000"), open(10000));
  for (const subs of [undefined, "", "   ", "a,,b", "a,", ",a", "*,a", "a,*", "**,", " , "]) refuses("ALLOWED_APPLE_SUBS", subs);
  for (const perDay of ["0", "-1", "1.5", "zwanzig", "10001", "1e2", "0x10", " 5x"]) refuses("NEW_ACCOUNTS_PER_DAY", "*", perDay);
  refuses("NEW_ACCOUNTS_PER_DAY", "sub-a", "5");
  refuses("ALLOWED_APPLE_SUBS", undefined, "5");
});

test("#299 T9/AC-5: start() nimmt nur eine Liste oder eine offene Tür mit gültiger Grenze, sonst wirft es vor Pool und Port", async () => {
  for (const allowedSubs of [undefined, null, "*", {}, { open: true }, { open: true, perDay: 0 }, { open: false, perDay: 5 }]) {
    await assert.rejects(
      start({ databaseUrl: "postgres://x@127.0.0.1:1/x", port: 0, migrationsDir: migrations, auth: { allowedSubs } } as never),
      (error: Error) => error.message === "allowedSubs", JSON.stringify(allowedSubs),
    );
  }
});

test("AC-5: start() ohne Tür wirft, bevor ein Port geöffnet wird", async () => {
  await assert.rejects(
    start({ databaseUrl: "postgres://x@127.0.0.1:1/x", port: 0, migrationsDir: migrations } as Parameters<typeof start>[0]),
    (error: Error) => /allowedSubs/.test(error.message) && !error.message.includes("postgres://"),
  );
});

test("AC-6: endSession beendet genau eine Sitzung, eine unbekannte ist false", async (t) => {
  const pool = await migrated(t);
  const id = await findOrCreate(pool, "sub.a");
  const first = await createSession(pool, id);
  const second = await createSession(pool, id);
  assert.equal(await endSession(pool, first), true);
  assert.equal(await resolveSession(pool, first), null);
  assert.equal(await resolveSession(pool, second), id);
  assert.equal(await endSession(pool, first), false);
  assert.equal(await endSession(pool, ""), false);
});

// Alle Tabellen mit einer Spalte account_id (oder accounts selbst): so fällt eine später ergänzte Tabelle sofort auf.
async function accountTables(pool: pg.Pool): Promise<string[]> {
  const rows = await pool.query(
    "SELECT table_name FROM information_schema.columns WHERE table_schema = current_schema() AND column_name = 'account_id' ORDER BY table_name",
  );
  return rows.rows.map((row: { table_name: string }) => row.table_name);
}

test("AC-7: deleteAccount lässt in keiner Tabelle mit account_id eine Zeile zurück und rührt das andere Konto nicht an", async (t) => {
  const pool = await migrated(t);
  const doomed = await findOrCreate(pool, "sub.weg");
  const other = await findOrCreate(pool, "sub.bleibt");
  await fillAccount(pool, doomed);
  await storeRefreshToken(pool, doomed, encryptToken(Buffer.alloc(32, 2), doomed, "T"), "fuell.client");
  await fillAccount(pool, other);
  await storeRefreshToken(pool, other, encryptToken(Buffer.alloc(32, 3), other, "T"), "fuell.client");
  const before = await ownRows(pool, other);
  assert.ok(Object.values(await ownRows(pool, doomed)).every((n) => n >= 1), "Füllung deckt jede Tabelle ab");

  const deletion = await deleteAccount(pool, doomed);
  assert.equal(deletion.deleted, true);
  assert.deepEqual(deletion.tokens.map((token: { clientId: string }) => token.clientId), ["fuell.client"]);
  assert.deepEqual(await ownRows(pool, doomed), noRows);
  for (const table of await accountTables(pool)) {
    assert.equal(Number((await pool.query(`SELECT count(*) FROM ${table} WHERE account_id = $1`, [doomed])).rows[0].count), 0, table);
  }
  assert.deepEqual(await ownRows(pool, other), before, "das andere Konto bleibt unberührt");
  // D4 (#284, AC-16): die Interaktion der Füllung hängt nur über grant_id am Konto (account_id NULL) und muss trotzdem weg sein;
  // die vier OAuth-Zeilen des anderen Kontos (Grant, Access-, Refresh-Token, Interaktion) bleiben.
  const byGrant = async (grant: string) => Number((await pool.query("SELECT count(*) FROM oauth_records WHERE grant_id = $1", [grant])).rows[0].count);
  assert.equal(await byGrant(fillGrantId(doomed)), 0, "OAuth-Zeile des gelöschten Kontos übrig (nur über grant_id)");
  assert.equal(await byGrant(fillGrantId(other)), 4, "OAuth-Zeilen des anderen Kontos");
  assert.deepEqual((await accountTables(pool)).filter((name) => !(OWN_TABLES as readonly string[]).includes(name)), [],
    "eine neue Tabelle mit account_id gehört in OWN_TABLES und in deleteAccount");
});

test("AC-7: deleteAccount eines unbekannten oder schon gelöschten Kontos ändert nichts", async (t) => {
  const pool = await migrated(t);
  const id = await findOrCreate(pool, "sub.a");
  assert.deepEqual(await deleteAccount(pool, "kein-konto"), { deleted: false, tokens: [] });
  assert.equal((await deleteAccount(pool, id)).deleted, true);
  assert.deepEqual(await deleteAccount(pool, id), { deleted: false, tokens: [] });
});

// D4 (#284), Gegenprüfung Runde 2 (F009): jede der drei Stellen, an denen die Bibliothek das Konto im Payload einer Interaktion führt,
// einzeln. Die Zeilen tragen weder account_id noch grant_id; nur der eine JSON-Pfad nennt das Konto.
test("AC-16: deleteAccount räumt eine Interaktion über jeden der drei Payload-Pfade einzeln und lässt die des anderen Kontos stehen", async (t) => {
  const pool = await migrated(t);
  const [mine, other] = [await findOrCreate(pool, "sub.a"), await findOrCreate(pool, "sub.b")];
  const interaction = async (name: string, payload: object) => {
    await pool.query(
      "INSERT INTO oauth_records (model, id_hash, payload, uid, expires_at) VALUES ('Interaction', sha256(convert_to($1::text, 'UTF8')), $2, $1::text, now() + interval '10 minutes')",
      [name, JSON.stringify(payload)],
    );
  };
  const paths: Record<string, (account: string) => object> = {
    session: (account) => ({ kind: "Interaction", session: { accountId: account, uid: "s", cookie: "c" } }),
    result: (account) => ({ kind: "Interaction", result: { login: { accountId: account } } }),
    lastSubmission: (account) => ({ kind: "Interaction", lastSubmission: { login: { accountId: account } } }),
  };
  for (const [name, make] of Object.entries(paths)) {
    await interaction(`mine-${name}`, make(mine));
    await interaction(`other-${name}`, make(other));
  }
  // Gegenproben, die bleiben müssen: das Konto an einer anderen Stelle des Payloads und in einem anderen Modell.
  await interaction("elsewhere", { kind: "Interaction", params: { login_hint: mine } });
  await pool.query(
    "INSERT INTO oauth_records (model, id_hash, payload, uid) VALUES ('AppleLogin', sha256('x'::bytea), $1, 'x')",
    [JSON.stringify({ session: { accountId: mine } })],
  );
  const uids = async () => (await pool.query("SELECT uid FROM oauth_records ORDER BY uid")).rows.map((row) => row.uid);
  assert.equal((await uids()).length, 8);

  assert.equal((await deleteAccount(pool, mine)).deleted, true);
  assert.deepEqual(await uids(), ["elsewhere", "other-lastSubmission", "other-result", "other-session", "x"]);
  assert.equal((await deleteAccount(pool, other)).deleted, true);
  assert.deepEqual(await uids(), ["elsewhere", "x"], "jeder Pfad räumt auch das zweite Konto, nichts sonst");
});
