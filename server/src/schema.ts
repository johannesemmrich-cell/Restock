// Eigener Prüfer statt Ajv (Vorlage Healthy Habits server/src/transcripts.ts @ d3888a1 nutzt Ajv); neu geschrieben für genau die
// Schema-Wörter des Vertrags (Issue #283). Ein unbekanntes Wort oder ein unauflösbarer Verweis lässt das Laden scheitern.
// D6 (#286): dazu oneOf, enum, minItems und minProperties für die Schemata von Auftrag und Ergebnis.
import { readFileSync } from "node:fs";

export type Check = (value: unknown) => string | undefined;
type Node = Record<string, unknown>;

const isObject = (value: unknown): value is Node => typeof value === "object" && value !== null && !Array.isArray(value);
const TYPES: Record<string, (value: unknown) => boolean> = {
  object: isObject, array: Array.isArray, string: (value) => typeof value === "string",
  number: (value) => typeof value === "number" && Number.isFinite(value), integer: (value) => Number.isInteger(value),
  boolean: (value) => typeof value === "boolean",
};
const EXTRAS = ["$schema", "$id", "title", "description"];
const NUMBERS = ["minLength", "maxLength", "minItems", "maxItems", "minProperties", "minimum", "exclusiveMinimum", "maximum"];
const patterns = new Map<string, RegExp>();
const invalid = (word: string): Error => new Error(`schema: ${word}`);

// Only "#/$defs/<name>" with an own entry in the root's $defs.
function resolve(ref: unknown, defs: Node): Node {
  const name = typeof ref === "string" && ref.startsWith("#/$defs/") ? ref.slice(8) : undefined;
  if (name === undefined || !Object.hasOwn(defs, name)) throw invalid("$ref");
  return defs[name] as Node;
}

// A reference whose target refers on without a step through properties or items must end: a circle would never stop checking.
function acyclic(ref: unknown, defs: Node): boolean {
  const seen = new Set<unknown>();
  for (let node: unknown = resolve(ref, defs); isObject(node) && node.$ref !== undefined; node = resolve(node.$ref, defs)) {
    if (seen.has(node)) throw invalid("$ref");
    seen.add(node);
  }
  return true;
}

// Walks the whole schema once, unused $defs included: every word must be known and well-formed, else it throws.
function inspect(node: unknown, defs: Node): void {
  if (!isObject(node)) throw invalid("node");
  for (const [word, value] of Object.entries(node)) {
    let fine: boolean;
    if (EXTRAS.includes(word)) fine = true;
    else if (word === "type") fine = typeof value === "string" && Object.hasOwn(TYPES, value);
    else if (word === "const") fine = ["string", "number", "boolean"].includes(typeof value);
    else if (word === "pattern") fine = typeof value === "string" && patterns.set(value, new RegExp(value, "u")).has(value);
    else if (NUMBERS.includes(word)) fine = typeof value === "number";
    else if (word === "required") fine = Array.isArray(value) && value.every((key) => typeof key === "string");
    else if (word === "additionalProperties") fine = value === false;
    else if (word === "properties" || word === "$defs") fine = isObject(value) && (Object.values(value).forEach((inner) => inspect(inner, defs)), true);
    else if (word === "items") fine = (inspect(value, defs), true);
    else if (word === "$ref") fine = acyclic(value, defs);
    else if (word === "oneOf") fine = Array.isArray(value) && value.length > 0 && (value.forEach((inner) => inspect(inner, defs)), true);
    else if (word === "enum") fine = Array.isArray(value) && value.length > 0 && value.every((entry) => typeof entry === "string");
    else fine = false;
    if (!fine) throw invalid(word);
  }
}

// The violated word for a text or a number; lengths count code points.
function scalarWord(node: Node, value: string | number): string | undefined {
  if (typeof value === "number") {
    if (node.minimum !== undefined && value < (node.minimum as number)) return "minimum";
    if (node.exclusiveMinimum !== undefined && value <= (node.exclusiveMinimum as number)) return "exclusiveMinimum";
    return node.maximum !== undefined && value > (node.maximum as number) ? "maximum" : undefined;
  }
  const length = node.minLength === undefined && node.maxLength === undefined ? 0 : [...value].length;
  if (node.minLength !== undefined && length < (node.minLength as number)) return "minLength";
  if (node.maxLength !== undefined && length > (node.maxLength as number)) return "maxLength";
  return node.pattern !== undefined && !patterns.get(node.pattern as string)!.test(value) ? "pattern" : undefined;
}

// Keys are read as own properties only; the reason names path and word, never a value or a key the schema does not know.
function objectReason(node: Node, value: Node, path: string, defs: Node): string | undefined {
  for (const key of (node.required as string[] | undefined) ?? []) if (!Object.hasOwn(value, key)) return `${path}: required`;
  if (node.minProperties !== undefined && Object.keys(value).length < (node.minProperties as number)) return `${path}: minProperties`;
  const properties = (node.properties as Node | undefined) ?? {};
  for (const key of Object.keys(value)) {
    if (Object.hasOwn(properties, key)) {
      const reason = check(properties[key] as Node, value[key], `${path}.${key}`, defs);
      if (reason !== undefined) return reason;
    } else if (node.additionalProperties === false) return `${path}: additionalProperties`;
  }
  return undefined;
}

function check(node: Node, value: unknown, path: string, defs: Node): string | undefined {
  if (node.$ref !== undefined) {
    const reason = check(resolve(node.$ref, defs), value, path, defs);
    if (reason !== undefined) return reason;
  }
  if (node.type !== undefined && !TYPES[node.type as string](value)) return `${path}: type`;
  if (Object.hasOwn(node, "const") && value !== node.const) return `${path}: const`;
  // Exactly one branch must take the value; the reason never tells which branch came close.
  if (node.oneOf !== undefined && (node.oneOf as Node[]).filter((branch) => check(branch, value, path, defs) === undefined).length !== 1) return `${path}: oneOf`;
  // Before the scalar branch: an enum holds for a value of any type.
  if (node.enum !== undefined && !(node.enum as unknown[]).includes(value)) return `${path}: enum`;
  if (typeof value === "string" || typeof value === "number") {
    const word = scalarWord(node, value);
    return word === undefined ? undefined : `${path}: ${word}`;
  }
  if (Array.isArray(value)) {
    if (node.minItems !== undefined && value.length < (node.minItems as number)) return `${path}: minItems`;
    if (node.maxItems !== undefined && value.length > (node.maxItems as number)) return `${path}: maxItems`;
    if (node.items === undefined) return undefined;
    for (const [index, entry] of value.entries()) {
      const reason = check(node.items as Node, entry, `${path}[${index}]`, defs);
      if (reason !== undefined) return reason;
    }
    return undefined;
  }
  return isObject(value) ? objectReason(node, value, path, defs) : undefined;
}

// Throws for a schema this checker cannot evaluate completely; the returned check gives undefined or "path: word".
export function compile(schema: unknown): Check {
  const defs = isObject(schema) && isObject(schema.$defs) ? schema.$defs : {};
  inspect(schema, defs);
  return (value) => check(schema as Node, value, "$", defs);
}

// Throws when the file is missing, is no JSON or holds a schema compile refuses.
export function loadSchema(file: string): Check {
  return compile(JSON.parse(readFileSync(file, "utf8")));
}
