// Die Tür ist Pflicht: jeder Dienst der Tests bekommt eine Liste (Vorgabe sub.henning), Tests dürfen sie überschreiben.
// Hilfe für Tests, die den Dienst im Prozess starten: eigenes Schema und eigener application_name je Dienst.
import { randomUUID } from "node:crypto";
import { join } from "node:path";
import pg from "pg";
import { start } from "../src/main.ts";

export type T = { after: (fn: () => Promise<void>) => void; mock: any };
export type Options = Partial<Parameters<typeof start>[0]>;
export type Doc = Record<string, any>;

export const databaseUrl = process.env.DATABASE_URL;
if (!databaseUrl) throw new Error("DATABASE_URL fehlt: die Tests laufen nur gegen echtes Postgres");
export const migrations = join(import.meta.dirname, "../migrations");

export async function service(t: T, options: Options = {}) {
  const schema = `t_${randomUUID().replaceAll("-", "")}`;
  const applicationName = `restock-test-${schema.slice(2, 14)}`;
  const admin = new pg.Pool({ connectionString: databaseUrl });
  await admin.query(`CREATE SCHEMA ${schema}`);
  const url = new URL(databaseUrl!);
  url.searchParams.set("options", `-c search_path=${schema}`);
  const running = await start({ databaseUrl: url.toString(), port: 0, migrationsDir: migrations, applicationName, auth: { allowedSubs: new Set(["sub.henning"]) }, ...options });
  t.after(async () => {
    await running.close();
    await admin.query(`DROP SCHEMA ${schema} CASCADE`);
    await admin.end();
  });
  return { ...running, admin, schema, applicationName, databaseUrl: url.toString() };
}

export async function health(url: string): Promise<{ status: number; body: Doc }> {
  const answer = await fetch(`${url}/health`);
  return { status: answer.status, body: await answer.json() };
}
