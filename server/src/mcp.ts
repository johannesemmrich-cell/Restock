// Muster aus dem Healthy-Habits-Dienst (server/src/mcp.ts @ d3888a1, dort aus loose-ends @ 24a6da6): zustandslos, createMcpHandler,
// frischer McpServer je Anfrage, Konto nur aus authInfo, Hülle "guarded"; angepasst (#284, D4, E1): Name restock; (#285, D5): vier
// Lesewerkzeuge über die Abschrift des Kontos, strikte Eingabeschemas, Anleitung, die Uhr als Argument; (#286, D6): fünf Schreibwerkzeuge,
// die je einen Auftrag anlegen und das Konto wecken, und get_order_result.
import type pg from "pg";
import { createMcpHandler, McpServer, type CallToolResult, type McpHttpHandler, type ServerContext } from "@modelcontextprotocol/server";
import { z } from "zod";
import { anleitung } from "./anleitung.ts";
import type { Waker } from "./apns.ts";
import { orderState, putOrder } from "./orders.ts";
import { dueSoonDoc, listItemsDoc, overviewDoc, searchItemsDoc, type ListArgs } from "./read-tools.ts";
import { getTranscript } from "./transcripts.ts";
import { addItemsOrder, type AddArgs, INVALID, type ItemArgs, type ItemKind, itemOrder, resultAnswer, storedAnswer } from "./write-tools.ts";

type Log = (event: string) => void;
const UNAVAILABLE = "Der Dienst ist gerade nicht erreichbar. Bitte später noch einmal versuchen.";
const reply = (text: string): CallToolResult => ({ content: [{ type: "text", text }] });
const refusal = (text: string): CallToolResult => ({ ...reply(text), isError: true });

// The account comes only from the checked token; no tool has an argument for it.
function account(ctx: ServerContext): string | undefined {
  const value = ctx.http?.authInfo?.extra?.account;
  return typeof value === "string" && value !== "" ? value : undefined;
}

// Tool shell: without an account a refusal before any database access; a string from the tool is a refusal, anything else the JSON answer.
// A failing tool (database down) answers with a fixed sentence and logs a fixed event, never the error's text: it can carry host, port, SQL.
function guarded<A = Record<string, never>>(log: Log, run: (owner: string, args: A) => Promise<unknown>) {
  return async (args: A, ctx: ServerContext): Promise<CallToolResult> => {
    const owner = account(ctx);
    if (owner === undefined) return refusal("kein Konto");
    let out: unknown;
    try { out = await run(owner, args); } catch { log("mcp tool failed"); return refusal(UNAVAILABLE); }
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

// D6: zod checks only types and keys here (strict, with generous upper bounds); every limit of the contract is checkOrder's alone,
// so a violation there is always the one fixed sentence.
const Id = z.string().max(100);
const Item = {
  itemID: Id.describe("Kennung des Artikels (id aus list_items oder search_items)"),
  expectedLastModified: z.string().max(100).describe("lastModified des Artikels, unverändert aus der Liste"),
};
const AddInput = z.strictObject({
  lines: z.array(z.string().max(4000)).max(1000).describe("1 bis 50 Zeilen, je ein Artikel, wie der Nutzer ihn nennt (z. B. „500 g Hackfleisch“)"),
  storeID: Id.optional().describe("Kennung eines Ladens aus overview; ohne sie ordnet die App zu"),
});
const CheckInput = z.strictObject({ ...Item, undo: z.boolean().optional().describe("true: das Abhaken zurücknehmen") });
const UpdateInput = z.strictObject({
  ...Item,
  fields: z.strictObject({
    quantity: z.number().optional(), unit: z.string().max(4000).optional(), note: z.string().max(4000).optional(), urgent: z.boolean().optional(),
  }).describe("mindestens eines: quantity (über 0 bis 9999), unit (bis 20 Zeichen), note (bis 500 Zeichen), urgent"),
});
const MoveInput = z.strictObject({ ...Item, storeID: Id.describe("Kennung des Ziel-Ladens aus overview") });
const ItemInput = z.strictObject(Item);
const OrderInput = z.strictObject({ orderID: Id.describe("orderID aus der Antwort eines Schreibwerkzeugs") });
const Write = { readOnlyHint: false, destructiveHint: false, idempotentHint: false };
const noWaker: Waker = { wake: async () => {} };

// Stores the order and answers with its id; only a stored order wakes the account's devices, detached: a throwing, rejecting or
// never ending wake changes neither the answer nor the order (the app also fetches by itself).
async function place(pool: pg.Pool, waker: Waker, owner: string, order: Record<string, unknown>, nowMs: number): Promise<unknown> {
  if ((await putOrder(pool, owner, order, nowMs)) !== "stored") return INVALID;
  void Promise.resolve().then(() => waker.wake(owner)).catch(() => {});
  return storedAnswer(order);
}

// The five write tools create one order each and never run anything themselves; get_order_result only looks the order up.
function registerOrders(server: McpServer, pool: pg.Pool, now: () => number, log: Log, waker: Waker): void {
  const item = (kind: ItemKind) => guarded<ItemArgs>(log, (owner, args) => place(pool, waker, owner, itemOrder(kind, args), now()));
  server.registerTool("add_items", {
    description: "Artikel eintragen: je Zeile ein Artikel; die App ordnet Laden, Menge und Kategorie zu. Antwort: orderID und je Zeile eine lineID",
    inputSchema: AddInput, annotations: Write,
  }, guarded<AddArgs>(log, (owner, args) => place(pool, waker, owner, addItemsOrder(args), now())));
  server.registerTool("check_off", {
    description: "Einen offenen Artikel abhaken; mit undo: true einen kürzlich erledigten wieder öffnen",
    inputSchema: CheckInput, annotations: Write,
  }, item("check_off"));
  server.registerTool("update_item", {
    description: "Menge, Einheit, Notiz oder Dringlichkeit eines Artikels ändern; nur die genannten Felder ändern sich",
    inputSchema: UpdateInput, annotations: Write,
  }, item("update_item"));
  server.registerTool("move_item", {
    description: "Einen Artikel in einen anderen Laden verschieben (storeID aus overview)",
    inputSchema: MoveInput, annotations: Write,
  }, item("move_item"));
  server.registerTool("withdraw_item", {
    description: "Einen eigenen Eintrag (addedByClaude) zurückziehen; Einträge des Nutzers lehnt die App ab",
    inputSchema: ItemInput, annotations: Write,
  }, item("withdraw_item"));
  server.registerTool("get_order_result", {
    description: "Stand eines Auftrags: pending (liegt bereit), done, rejected mit reason (invalid, missing, stale) oder expired",
    inputSchema: OrderInput, annotations: ReadOnly,
  }, guarded<{ orderID: string }>(log, async (owner, { orderID }) => resultAnswer(orderID, await orderState(pool, owner, orderID, now()))));
}

// Stateless: a fresh server with the tools per request, nothing is kept between requests. A read tool makes one query per call:
// the account's transcript. waker (D6): woken once per stored order; without one nothing is woken.
export function mcpHandler(pool: pg.Pool, now: () => number, log: Log = () => {}, waker: Waker = noWaker): McpHttpHandler {
  return createMcpHandler(() => {
    const server = new McpServer({ name: "restock", version: "1" }, { instructions: anleitung });
    registerOrders(server, pool, now, log, waker);
    server.registerTool("overview", {
      description: "Einstieg: Läden mit Zahl offener Artikel, dringende Artikel, fällige Nachkäufe und der Stand der Daten",
      inputSchema: None, annotations: ReadOnly,
    }, guarded(log, async (owner) => overviewDoc(await getTranscript(pool, owner), now())));
    server.registerTool("list_items", {
      description: "Offene Artikel auflisten: alle, eines Ladens (store oder storeID) oder ohne Laden (withoutStore); höchstens eine Auswahl, höchstens 200 Zeilen",
      inputSchema: ListInput, annotations: ReadOnly,
    }, guarded<ListArgs>(log, async (owner, args) => listItemsDoc(await getTranscript(pool, owner), args, now())));
    server.registerTool("search_items", {
      description: "Artikel nach Namen suchen, offen und kürzlich erledigt, über alle Läden; ohne Groß-/Kleinschreibung und Akzente",
      inputSchema: SearchInput, annotations: ReadOnly,
    }, guarded<{ query: string }>(log, async (owner, { query }) => searchItemsDoc(await getTranscript(pool, owner), query, now())));
    server.registerTool("due_soon", {
      description: "Nachkäufe, die fällig sind oder bald fällig werden, mit dueSince und dem Laden, falls bekannt",
      inputSchema: None, annotations: ReadOnly,
    }, guarded(log, async (owner) => dueSoonDoc(await getTranscript(pool, owner), now())));
    return server;
  });
}
