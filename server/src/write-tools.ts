// Muster aus Loose Ends (Auftragswerkzeuge in server/src/mcp.ts @ df675ef: der Dienst vergibt die Kennung, Antwort nie mit dem Ergebnis);
// neu geschrieben nach dem Restock-Vertrag (#286, D6): reine Funktionen, die Form prüft allein checkOrder am fertigen Dokument.
// Pure functions of the write tools: mcp.ts stores the order they build and answers with the forms below.
import { randomUUID } from "node:crypto";
import type { OrderState } from "./orders.ts";

type Doc = Record<string, unknown>;
export type AddArgs = { lines: string[]; storeID?: string };
export type ItemArgs = { itemID: string; expectedLastModified: string; undo?: boolean; storeID?: string; fields?: Doc };
export type ItemKind = "check_off" | "update_item" | "move_item" | "withdraw_item";

// Fixed sentences: no refusal ever carries a value from the arguments or from the data.
export const INVALID = "Eingabe ungültig. Kennungen und lastModified unverändert aus list_items oder search_items übernehmen.";
export const UNKNOWN = "Auftrag nicht gefunden.";

// The service assigns the ids: a random UUID in capitals, as the contract writes them.
const newId = (): string => randomUUID().toUpperCase();
// Only a to f are raised: toUpperCase would also turn other letters (ligatures, ß) into hex digits and so let a non-UUID pass the form.
const upper = (id: string): string => id.replace(/[a-f]/g, (letter) => letter.toUpperCase());

// Ids may come in any case and are stored in capitals; every line gets its own id, in the order of the input.
export function addItemsOrder(args: AddArgs): Doc {
  return {
    version: 1, id: newId(), kind: "add_items", ...(args.storeID === undefined ? {} : { storeID: upper(args.storeID) }),
    lines: args.lines.map((text) => ({ id: newId(), text })),
  };
}

// check_off with undo: true is the kind uncheck; only the keys of the kind go into the document.
export function itemOrder(kind: ItemKind, args: ItemArgs): Doc {
  return {
    version: 1, id: newId(), kind: kind === "check_off" && args.undo === true ? "uncheck" : kind,
    itemID: upper(args.itemID), expectedLastModified: args.expectedLastModified,
    ...(kind === "update_item" ? { fields: args.fields } : {}),
    ...(kind === "move_item" && args.storeID !== undefined ? { storeID: upper(args.storeID) } : {}),
  };
}

// The answer of a write tool: the order's id and pending, for add_items the lines with their ids. Never the result.
export function storedAnswer(order: Doc): Doc {
  const lines = order.lines as { id: string; text: string }[] | undefined;
  return { orderID: order.id, state: "pending", ...(lines === undefined ? {} : { lines: lines.map((line) => ({ lineID: line.id, text: line.text })) }) };
}

// The answer of get_order_result, or the fixed sentence for an unknown order. Only what the result carries: the order's text never goes back.
export function resultAnswer(orderID: string, found: OrderState): Doc | string {
  if (found.state === "unknown") return UNKNOWN;
  const head = { orderID: orderID.toUpperCase(), kind: found.kind };
  if (found.state !== "result") return { ...head, state: found.state };
  const { outcome, reason, itemID, lines } = found.result;
  return {
    ...head, state: outcome, ...(outcome === "rejected" ? { reason } : {}),
    ...(itemID === undefined ? {} : { itemID }), ...(lines === undefined ? {} : { lines }),
  };
}
