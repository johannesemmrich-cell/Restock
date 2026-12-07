// Die Lesewerkzeuge hinter der echten Tür /mcp (Issue #285, D5). Spec: docs/specs/services/claude-dienst-mcp-lesen.md, AC-12.
// Der Dienst läuft echt (start, HTTP, Postgres); nur der Token-Prüfer ist eingereicht, wie in anmeldung-rand.test.ts.
import { test } from "node:test";
import assert from "node:assert/strict";
import { Client, StreamableHTTPClientTransport } from "@modelcontextprotocol/client";
import { OAuthError, OAuthErrorCode, type AuthInfo } from "@modelcontextprotocol/server";
import pg from "pg";
import { createSession, findOrCreate } from "../src/accounts.ts";
import { putTranscript } from "../src/transcripts.ts";
import { due, empty, full, id, item, store, storeId } from "./abschrift.ts";
import { DEVICE } from "./auftrag.ts";
import { service, type Doc, type T } from "./service.ts";

const ORIGIN = "https://restock.test";
const NOT_FOUND = "Laden nicht gefunden. Namen und Kennungen liefert overview.";
type Running = Awaited<ReturnType<typeof service>>;

// Ein Dienst mit drei Konten: Henning (Vertragsbeispiel), Anna (eigene Abschrift), Neu (ohne Abschrift). Das Token nennt das Konto.
async function world(t: T): Promise<{ running: Running; annaStore: string }> {
  const accounts = new Map<string, string>();
  const verifier = { verifyAccessToken: async (token: string): Promise<AuthInfo> => {
    const account = accounts.get(token);
    if (account === undefined) throw new OAuthError(OAuthErrorCode.InvalidToken, "unknown");
    return { token, clientId: "claude-test", scopes: ["restock"], expiresAt: Math.floor(Date.now() / 1000) + 3600, resource: new URL(`${ORIGIN}/mcp`), extra: { account } };
  } };
  const running = await service(t, { oauth: { publicUrl: ORIGIN, verifier } });
  await running.ready;
  // Ein eigener Pool auf das Schema dieses Dienstes, um Konten und Abschriften abzulegen.
  const pool = new pg.Pool({ connectionString: running.databaseUrl });
  t.after(async () => { await pool.end(); });
  for (const who of ["henning", "anna", "neu"]) accounts.set(`token-${who}`, await findOrCreate(pool, `001234.${who}.0815`));
  const nowMs = Date.parse("2026-12-06T12:00:00Z");
  assert.equal(await putTranscript(pool, accounts.get("token-henning")!, full(), nowMs), "stored");
  const annaStore = storeId(77);
  const anna = empty({
    stores: [store(77, { name: "Annas Markt", openCount: 1 })],
    items: [item(77, { name: "Annas Geheimnis", storeID: annaStore, note: "nur für Anna" })],
    dueSoon: [due(1, { name: "Annas Tee", storeID: annaStore })],
  });
  assert.equal(await putTranscript(pool, accounts.get("token-anna")!, anna, nowMs), "stored");
  return { running, annaStore };
}

async function session(t: T, running: Running, token: string): Promise<Client> {
  const client = new Client({ name: "claude-test", version: "1" });
  await client.connect(new StreamableHTTPClientTransport(new URL(`${running.url}/mcp`), { requestInit: { headers: { Authorization: `Bearer ${token}` } } }));
  t.after(async () => { await client.close(); });
  return client;
}

async function tool(client: Client, name: string, args: Doc = {}): Promise<{ text: string; isError: boolean }> {
  const result: Doc = await client.callTool({ name, arguments: args });
  return { text: result.content.map((part: Doc) => part.text).join(""), isError: result.isError === true };
}
const data = async (client: Client, name: string, args: Doc = {}): Promise<Doc> => {
  const answer = await tool(client, name, args);
  assert.equal(answer.isError, false, answer.text);
  return JSON.parse(answer.text);
};

const post = (running: Running, body: Doc, authorization?: string) => fetch(`${running.url}/mcp`, {
  method: "POST", body: JSON.stringify(body),
  headers: { "content-type": "application/json", accept: "application/json, text/event-stream", ...(authorization === undefined ? {} : { authorization }) },
});

test("AC-12: eine MCP-Sitzung über HTTP von der Werkzeugliste bis zum Ergebnis, zwei Konten sehen nur das eigene", async (t) => {
  const { running, annaStore } = await world(t);
  const henning = await session(t, running, "token-henning");
  const anna = await session(t, running, "token-anna");

  // Werkzeugliste, dann jedes Werkzeug bis zum Ergebnis.
  assert.deepEqual((await henning.listTools()).tools.map((x) => x.name).sort(),
    ["add_items", "check_off", "due_soon", "get_order_result", "list_items", "move_item", "overview", "search_items", "update_item", "withdraw_item"]);
  assert.match(henning.getInstructions() ?? "", /overview/);
  const overview = await data(henning, "overview");
  assert.equal(overview.generatedAt, "2026-12-06T09:00:00Z");
  assert.deepEqual(overview.stores.map((x: Doc) => x.name), ["Lidl", "dm"]);
  assert.deepEqual((await data(henning, "list_items", { store: "dm" })).items.map((x: Doc) => x.name), ["Zahnpasta"]);
  assert.deepEqual((await data(henning, "search_items", { query: "milch" })).items.map((x: Doc) => x.name), ["Milch"]);
  assert.deepEqual((await data(henning, "due_soon")).dueSoon.map((x: Doc) => x.name), ["Kaffee", "Duschgel"]);

  // Anna sieht nur Anna.
  assert.deepEqual((await data(anna, "overview")).stores.map((x: Doc) => x.name), ["Annas Markt"]);
  assert.deepEqual((await data(anna, "list_items", { storeID: annaStore })).items.map((x: Doc) => x.name), ["Annas Geheimnis"]);
  assert.deepEqual((await data(anna, "due_soon")).dueSoon.map((x: Doc) => x.name), ["Annas Tee"]);
  assert.equal((await data(anna, "search_items", { query: "milch" })).total, 0);

  // Henning kommt mit keinem Werkzeug und keinem Argument an Annas Daten.
  const foreign = await tool(henning, "list_items", { storeID: annaStore });
  assert.deepEqual(foreign, { text: NOT_FOUND, isError: true });
  assert.deepEqual(await tool(henning, "list_items", { store: "Annas Markt" }), { text: NOT_FOUND, isError: true });
  assert.equal((await data(henning, "search_items", { query: "anna" })).total, 0);
  for (const name of ["overview", "list_items", "due_soon"]) {
    const text = (await tool(henning, name, name === "list_items" ? { includeCompleted: true } : {})).text;
    assert.ok(!text.includes("Anna") && !text.includes(annaStore), `${name} zeigt fremde Daten`);
  }

  // Ein Konto ohne Abschrift bekommt den Hinweis.
  const neu = await session(t, running, "token-neu");
  const hint = await data(neu, "overview");
  assert.equal(hint.transcript, "missing");
  assert.match(hint.message, /Restock muss einmal auf dem iPhone geöffnet werden/);
});

test("AC-12: ohne Token und mit falschem Token 401 ohne MCP-Körper, auch für tools/list und tools/call", async (t) => {
  const { running } = await world(t);
  const bodies: Doc[] = [
    { jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "x", version: "1" } } },
    { jsonrpc: "2.0", id: 2, method: "tools/list" },
    { jsonrpc: "2.0", id: 3, method: "tools/call", params: { name: "overview", arguments: {} } },
    { jsonrpc: "2.0", id: 4, method: "tools/call", params: { name: "list_items", arguments: { store: "Lidl" } } },
  ];
  for (const body of bodies) {
    for (const authorization of [undefined, "Bearer falsch", "Bearer ", "Basic dG9rZW4taGVubmluZw==", "token-henning"]) {
      const answer = await post(running, body, authorization);
      const text = await answer.text();
      assert.equal(answer.status, 401, `${body.method} mit ${authorization}: ${answer.status}`);
      assert.match(answer.headers.get("www-authenticate") ?? "", /^Bearer /);
      assert.ok(!text.includes("jsonrpc") && !text.includes("Lidl") && !text.includes("generatedAt"), text.slice(0, 120));
    }
  }
  // Gegenprobe: dieselbe rohe Anfrage mit gültigem Token liefert das Ergebnis.
  const good = await post(running, bodies[3], "Bearer token-henning");
  assert.equal(good.status, 200);
  assert.match(await good.text(), /Hackfleisch/);
});

// D6 (#286), Spec docs/specs/services/claude-dienst-auftraege.md, „Expected Behavior“ und AC-12: die ganze Kette am echten Dienst.
// Der Auftrag entsteht über /mcp, die App holt ihn über HTTP ab und meldet das Ergebnis, Claude liest es über /mcp.
test("D6 Kette: add_items über /mcp, Abholen und Ergebnis über die App-Wege, get_order_result zeigt done; das zweite Konto bleibt außen vor", async (t) => {
  const { running } = await world(t);
  const pool = new pg.Pool({ connectionString: running.databaseUrl });
  t.after(async () => { await pool.end(); });
  const appToken = async (who: string) => createSession(pool, await findOrCreate(pool, `001234.${who}.0815`));
  const [henningApp, annaApp] = [await appToken("henning"), await appToken("anna")];
  const henning = await session(t, running, "token-henning");
  const anna = await session(t, running, "token-anna");
  const app = (token: string, path: string, body?: Doc) => fetch(`${running.url}${path}`, {
    method: "POST", body: body === undefined ? undefined : JSON.stringify(body),
    headers: { authorization: `Bearer ${token}`, "x-device": DEVICE, ...(body === undefined ? {} : { "content-type": "application/json" }) },
  });
  const lidl = storeId(1);

  const placed = await data(henning, "add_items", { lines: ["500 g Hackfleisch", "Milch"], storeID: lidl.toLowerCase() });
  assert.equal(placed.state, "pending");
  assert.deepEqual(await data(henning, "get_order_result", { orderID: placed.orderID }), { orderID: placed.orderID, kind: "add_items", state: "pending" });

  assert.equal((await app(annaApp, "/app/orders/claim")).status, 204, "Anna holt Hennings Auftrag nicht");
  const claimed = await app(henningApp, "/app/orders/claim");
  assert.equal(claimed.status, 200);
  const order: Doc = await claimed.json();
  assert.deepEqual(order, {
    version: 1, id: placed.orderID, kind: "add_items", storeID: lidl,
    lines: placed.lines.map((line: Doc) => ({ id: line.lineID, text: line.text })),
  });
  assert.deepEqual(order.lines.map((line: Doc) => line.text), ["500 g Hackfleisch", "Milch"]);
  assert.equal((await app(henningApp, "/app/orders/claim")).status, 204, "gleich danach liegt nichts mehr bereit");

  const result = {
    orderID: placed.orderID, outcome: "done",
    lines: [
      { lineID: order.lines[0].id, outcome: "added", itemID: id(7), storeID: lidl },
      { lineID: order.lines[1].id, outcome: "duplicate", itemID: id(1), storeID: lidl },
    ],
  };
  assert.equal((await app(annaApp, "/app/orders/result", result)).status, 409, "Anna meldet nicht für Henning");
  assert.equal((await app(henningApp, "/app/orders/result", result)).status, 204);
  assert.equal((await app(henningApp, "/app/orders/result", { orderID: placed.orderID, outcome: "rejected", reason: "stale" })).status, 204, "Wiederholung ohne Wirkung");

  const done = await tool(henning, "get_order_result", { orderID: placed.orderID });
  assert.deepEqual(JSON.parse(done.text), { orderID: placed.orderID, kind: "add_items", state: "done", lines: result.lines });
  assert.ok(!done.text.includes("Hackfleisch"), "der Text des Auftrags geht nie zurück");
  const foreign = await tool(anna, "get_order_result", { orderID: placed.orderID });
  assert.deepEqual(foreign, { text: "Auftrag nicht gefunden.", isError: true });
});
