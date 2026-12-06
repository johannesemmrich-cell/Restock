// T4, T5 (AC-6): die Probe-Route GET /app/ping
import { test } from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:net";
import pg from "pg";
import { createSession, findOrCreate } from "../src/accounts.ts";
import { start } from "../src/main.ts";
import { databaseUrl, migrations, service } from "./service.ts";

const ping = (url: string, token?: string) =>
  fetch(`${url}/app/ping`, { headers: token === undefined ? {} : { authorization: `Bearer ${token}` } });

test("T4/AC-6: mit gültiger Sitzung 204 ohne Body, sonst 401", async (t) => {
  const { url, ready, admin, schema } = await service(t);
  await ready;
  const pool = new pg.Pool({ connectionString: databaseUrl, options: `-c search_path=${schema}` });
  t.after(() => pool.end());
  const id = await findOrCreate(pool, "sub.henning");
  const token = await createSession(pool, id);

  const ok = await ping(url, token);
  assert.equal(ok.status, 204);
  assert.equal(await ok.text(), "");

  const flipped = (token[0] === "A" ? "B" : "A") + token.slice(1);
  for (const bad of [undefined, "", "unbekannt", flipped]) {
    const answer = await ping(url, bad);
    assert.equal(answer.status, 401, String(bad));
    assert.equal(await answer.text(), "");
  }
  const noScheme = await fetch(`${url}/app/ping`, { headers: { authorization: token } });
  assert.equal(noScheme.status, 401);

  await admin.query(`UPDATE ${schema}.sessions SET last_used_at = now() - interval '91 days'`);
  assert.equal((await ping(url, token)).status, 401, "abgelaufene Sitzung");
});

test("T4/AC-6: erst die Sitzung, dann die Methode: ohne gültige Sitzung 401 bei jeder Methode, mit Sitzung und Nicht-GET 405", async (t) => {
  const { url, ready, schema } = await service(t);
  await ready;
  const pool = new pg.Pool({ connectionString: databaseUrl, options: `-c search_path=${schema}` });
  t.after(() => pool.end());
  const token = await createSession(pool, await findOrCreate(pool, "sub.henning"));

  for (const method of ["POST", "PUT", "DELETE"]) {
    for (const headers of [{}, { authorization: "Bearer unbekannt" }] as Record<string, string>[]) {
      const answer = await fetch(`${url}/app/ping`, { method, headers });
      assert.equal(answer.status, 401, `${method} ohne gültige Sitzung`);
      assert.equal(await answer.text(), "");
    }
    const allowed = await fetch(`${url}/app/ping`, { method, headers: { authorization: `Bearer ${token}` } });
    assert.equal(allowed.status, 405, `${method} mit Sitzung`);
    assert.equal(allowed.headers.get("allow"), "GET");
    assert.equal(await allowed.text(), "");
  }
});

test("T5/AC-6: ohne abgeschlossene Migration antwortet /app/ping 503", async () => {
  const probe = createServer();
  await new Promise<void>((done) => probe.listen(0, "127.0.0.1", done));
  const port = (probe.address() as { port: number }).port;
  await new Promise((done) => probe.close(done));
  const running = await start({
    databaseUrl: `postgres://postgres@127.0.0.1:${port}/postgres`, port: 0, migrationsDir: migrations, auth: { allowedSubs: new Set(["sub.henning"]) }, retryMs: 50, maxAttempts: 20,
  });
  const refused = assert.rejects(running.ready);
  const answer = await fetch(`${running.url}/app/ping`, { headers: { authorization: "Bearer irgendein-token" } });
  assert.equal(answer.status, 503);
  await refused;
  await running.close();
});
