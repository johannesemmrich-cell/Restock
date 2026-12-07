// Muster aus dem Healthy-Habits-Dienst (server/src/mcp.ts @ d3888a1, dort aus loose-ends @ 24a6da6): zustandslos, createMcpHandler,
// frischer McpServer je Anfrage, Konto nur aus authInfo, Hülle "guarded"; angepasst (#284, D4, E1): Name restock; (#285, D5): vier
// Lesewerkzeuge über die Abschrift des Kontos, strikte Eingabeschemas, Anleitung, die Uhr als Argument.
import type pg from "pg";
import { createMcpHandler, McpServer, type CallToolResult, type McpHttpHandler, type ServerContext } from "@modelcontextprotocol/server";
import { z } from "zod";
import { anleitung } from "./anleitung.ts";
import { dueSoonDoc, listItemsDoc, overviewDoc, searchItemsDoc, type ListArgs } from "./read-tools.ts";
import { getTranscript } from "./transcripts.ts";

const reply = (text: string): CallToolResult => ({ content: [{ type: "text", text }] });
const refusal = (text: string): CallToolResult => ({ ...reply(text), isError: true });

// The account comes only from the checked token; no tool has an argument for it.
function account(ctx: ServerContext): string | undefined {
  const value = ctx.http?.authInfo?.extra?.account;
  return typeof value === "string" && value !== "" ? value : undefined;
}

// Tool shell: without an account a refusal before any database access; a string from the tool is a refusal, anything else the JSON answer.
function guarded<A = Record<string, never>>(run: (owner: string, args: A) => Promise<unknown>) {
  return async (args: A, ctx: ServerContext): Promise<CallToolResult> => {
    const owner = account(ctx);
    if (owner === undefined) return refusal("kein Konto");
    const out = await run(owner, args);
    return typeof out === "string" ? refusal(out) : reply(JSON.stringify(out));
  };
}

const ReadOnly = { readOnlyHint: true };
// Strict: an unknown key or a wrong type yields no data.
const None = z.strictObject({});
const ListInput = z.strictObject({
  store: z.string().min(1).max(100).optional().describe("Name eines Ladens"),
  storeID: z.string().max(36).optional().describe("Kennung eines Ladens aus overview"),
  withoutStore: z.boolean().optional().describe("true: nur Artikel ohne Laden"),
  includeCompleted: z.boolean().optional().describe("true: zusätzlich kürzlich Erledigte"),
});
const SearchInput = z.strictObject({ query: z.string().min(1).max(100).describe("Suchwörter, alle müssen im Namen vorkommen") });

// Stateless: a fresh server with the read tools per request, nothing is kept between requests. One query per call: the account's transcript.
export function mcpHandler(pool: pg.Pool, now: () => number): McpHttpHandler {
  return createMcpHandler(() => {
    const server = new McpServer({ name: "restock", version: "1" }, { instructions: anleitung });
    server.registerTool("overview", {
      description: "Einstieg: Läden mit Zahl offener Artikel, dringende Artikel, fällige Nachkäufe und der Stand der Daten",
      inputSchema: None, annotations: ReadOnly,
    }, guarded(async (owner) => overviewDoc(await getTranscript(pool, owner), now())));
    server.registerTool("list_items", {
      description: "Offene Artikel auflisten: alle, eines Ladens (store oder storeID) oder ohne Laden (withoutStore); höchstens eine Auswahl, höchstens 200 Zeilen",
      inputSchema: ListInput, annotations: ReadOnly,
    }, guarded<ListArgs>(async (owner, args) => listItemsDoc(await getTranscript(pool, owner), args, now())));
    server.registerTool("search_items", {
      description: "Artikel nach Namen suchen, offen und kürzlich erledigt, über alle Läden; ohne Groß-/Kleinschreibung und Akzente",
      inputSchema: SearchInput, annotations: ReadOnly,
    }, guarded<{ query: string }>(async (owner, { query }) => searchItemsDoc(await getTranscript(pool, owner), query, now())));
    server.registerTool("due_soon", {
      description: "Nachkäufe, die fällig sind oder bald fällig werden, mit dueSince und dem Laden, falls bekannt",
      inputSchema: None, annotations: ReadOnly,
    }, guarded(async (owner) => dueSoonDoc(await getTranscript(pool, owner), now())));
    return server;
  });
}
