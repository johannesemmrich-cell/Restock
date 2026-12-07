// Übernommen aus dem Healthy-Habits-Dienst (server/test/mcp-client.ts @ d3888a1, dort aus loose-ends server/test/mcp.test.ts); angepasst (#285, D5): Uhr als Argument, authInfo frei wählbar, Helfer für Konto und Abschrift.
// MCP-Testgeschirr: ein echter MCP-Client im Prozess, ohne Port. Jede Anfrage geht direkt an handler.fetch.
import assert from "node:assert/strict";
import { join } from "node:path";
import type pg from "pg";
import { Client, StreamableHTTPClientTransport } from "@modelcontextprotocol/client";
import { findOrCreate } from "../src/accounts.ts";
import type { Waker } from "../src/apns.ts";
import { mcpHandler } from "../src/mcp.ts";
import { migrate } from "../src/migrate.ts";
import { putTranscript } from "../src/transcripts.ts";
import { NOW } from "./abschrift.ts";
import { freshPool } from "./db.ts";

export type Doc = Record<string, any>;
export type T = Parameters<typeof freshPool>[0];

const migrations = join(import.meta.dirname, "../migrations");

export async function migrated(t: T): Promise<pg.Pool> {
  const pool = await freshPool(t);
  await migrate(pool, migrations);
  return pool;
}

// Ein Konto mit gespeicherter Abschrift; ohne doc nur das Konto.
export async function accountWith(pool: pg.Pool, sub: string, doc?: Doc): Promise<string> {
  const account = await findOrCreate(pool, sub);
  if (doc !== undefined) assert.equal(await putTranscript(pool, account, doc, NOW), "stored", "die Abschrift des Tests ist nicht vertragsgültig");
  return account;
}

// extra: was im geprüften Token als extra steht; undefined heißt: gar kein authInfo.
// waker (D6, #286): was beim Anlegen eines Auftrags geweckt wird; ohne Angabe nichts.
export async function connectAs(t: T, pool: pg.Pool, extra: Doc | undefined, now: () => number = () => NOW, log?: (event: string) => void, waker?: Waker): Promise<Client> {
  const handler = mcpHandler(pool, now, log, waker);
  const authInfo = extra === undefined ? undefined : { token: "test", clientId: "test", scopes: ["restock"], extra };
  const transport = new StreamableHTTPClientTransport(new URL("http://mcp.test/mcp"), {
    fetch: (url, init) => handler.fetch(new Request(url, init), { authInfo }),
  });
  const client = new Client({ name: "test", version: "1" });
  await client.connect(transport);
  t.after(async () => { await client.close(); await handler.close(); });
  return client;
}

export const connect = (t: T, pool: pg.Pool, account: string, now?: () => number, log?: (event: string) => void): Promise<Client> => connectAs(t, pool, { account }, now, log);

export async function call(client: Client, name: string, args: Doc = {}): Promise<{ text: string; isError: boolean }> {
  const result: Doc = await client.callTool({ name, arguments: args });
  return { text: result.content.map((part: Doc) => part.text).join(""), isError: result.isError === true };
}

export async function json(client: Client, name: string, args: Doc = {}): Promise<Doc> {
  const { text, isError } = await call(client, name, args);
  if (isError) throw new Error(`${name} lieferte einen Fehler: ${text}`);
  return JSON.parse(text);
}

// Eine Ablehnung: isError und genau dieser Satz.
export async function refused(client: Client, name: string, args: Doc, sentence: string): Promise<void> {
  const { text, isError } = await call(client, name, args);
  assert.equal(isError, true, `${name} ${JSON.stringify(args)} hätte ablehnen müssen: ${text.slice(0, 120)}`);
  assert.equal(text, sentence);
}

// Formfehler der Argumente: Protokollfehler oder isError, aber nie Daten.
export async function noData(client: Client, name: string, args: Doc): Promise<void> {
  let answer: { text: string; isError: boolean };
  try { answer = await call(client, name, args); } catch { return; }
  assert.equal(answer.isError, true, `${name} ${JSON.stringify(args)} lieferte Daten`);
  assert.ok(!answer.text.includes("generatedAt"), "die Ablehnung trägt Daten");
}
