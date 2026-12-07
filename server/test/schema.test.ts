// AC-7, AC-12 (Issue #283): der eigene Schema-Prüfer (server/src/schema.ts) je Schema-Wort, seine Grenzen und das Laden der Vertragsdatei.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { compile, loadSchema } from "../src/schema.ts";
import { contracts, full, schemaFile } from "./abschrift.ts";

const ok = (schema: unknown, value: unknown, note = "") => assert.equal(compile(schema)(value), undefined, `${note} ${JSON.stringify(value)}`);
const bad = (schema: unknown, value: unknown, note = "") => {
  const reason = compile(schema)(value);
  assert.equal(typeof reason, "string", `${note} ${JSON.stringify(value)} müsste abgewiesen werden`);
  assert.notEqual(reason, "");
};

test("AC-7: type unterscheidet object, array, string, number, integer, boolean; null passt zu keinem", () => {
  const samples: Record<string, unknown> = { object: {}, array: [], string: "", number: 1.5, boolean: false };
  for (const type of Object.keys(samples)) {
    for (const [kind, value] of Object.entries(samples)) {
      if (kind === type) ok({ type }, value, type);
      else bad({ type }, value, type);
    }
    bad({ type }, null, type);
  }
  ok({ type: "integer" }, 0);
  ok({ type: "integer" }, 7);
  ok({ type: "number" }, 7);
  bad({ type: "integer" }, 1.5);
  bad({ type: "integer" }, "1");
  bad({ type: "integer" }, true);
  bad({ type: "number" }, "1");
});

test("AC-7: const, pattern (mit Unicode-Schalter), Textlängen in Unicode-Zeichen", () => {
  ok({ const: 1 }, 1);
  bad({ const: 1 }, 2);
  bad({ const: 1 }, "1");
  bad({ const: 1 }, true);
  ok({ type: "string", pattern: "^[0-9]{2}$" }, "42");
  bad({ type: "string", pattern: "^[0-9]{2}$" }, "421");
  // Ohne Unicode-Schalter wäre ein Emoji zwei Zeichen und "^.$" träfe nicht.
  ok({ type: "string", pattern: "^.$" }, "😀");
  const limited = { type: "string", minLength: 1, maxLength: 3 };
  bad(limited, "");
  ok(limited, "a");
  ok(limited, "abc");
  bad(limited, "abcd");
  ok(limited, "😀😀😀", "drei Zeichen, sechs UTF-16-Einheiten");
  bad(limited, "😀😀😀😀");
  ok({ type: "string", minLength: 2 }, "😀😀");
  bad({ type: "string", minLength: 2 }, "😀", "ein Zeichen, zwei UTF-16-Einheiten");
});

test("AC-7: maxItems, minimum, exclusiveMinimum, maximum", () => {
  const list = { type: "array", maxItems: 2 };
  ok(list, []);
  ok(list, [1, 2]);
  bad(list, [1, 2, 3]);
  ok({ type: "integer", minimum: 0 }, 0);
  bad({ type: "integer", minimum: 0 }, -1);
  const quantity = { type: "number", exclusiveMinimum: 0, maximum: 9999 };
  bad(quantity, 0);
  ok(quantity, 0.001);
  ok(quantity, 9999);
  bad(quantity, 9999.0001);
  bad(quantity, -1);
});

test("AC-7: required, properties, additionalProperties false, items und $ref", () => {
  const schema = {
    type: "object", additionalProperties: false, required: ["a"],
    properties: { a: { $ref: "#/$defs/text" }, b: { type: "array", items: { $ref: "#/$defs/entry" } } },
    $defs: {
      text: { type: "string", minLength: 1 },
      entry: { type: "object", additionalProperties: false, required: ["n"], properties: { n: { type: "integer" } } },
    },
  };
  ok(schema, { a: "x" });
  ok(schema, { a: "x", b: [] });
  ok(schema, { a: "x", b: [{ n: 1 }, { n: 2 }] });
  bad(schema, {}, "Pflichtschlüssel fehlt");
  bad(schema, { a: "" }, "Verweis wird ausgewertet");
  bad(schema, { a: "x", c: 1 }, "unbekannter Schlüssel");
  bad(schema, { a: "x", b: [{ n: 1 }, { n: "2" }] }, "zweiter Eintrag");
  bad(schema, { a: "x", b: [{ n: 1, m: 2 }] }, "unbekannter Schlüssel im Eintrag");
  bad(schema, { a: "x", b: [{}] }, "Pflichtschlüssel im Eintrag fehlt");
  bad(schema, { a: "x", b: {} }, "Liste erwartet");
  bad(schema, [], "Objekt erwartet");
});

test("AC-10: Schlüssel zählen nur als eigene Eigenschaften (__proto__, constructor, toString)", () => {
  const schema = { type: "object", additionalProperties: false, properties: { a: { type: "integer" } } };
  bad(schema, JSON.parse('{"__proto__": 1}'), "__proto__ ist ein unbekannter Schlüssel");
  bad(schema, JSON.parse('{"a": 1, "__proto__": {"a": 2}}'));
  bad(schema, JSON.parse('{"constructor": 1}'));
  // Geerbtes erfüllt keinen Pflichtschlüssel.
  bad({ type: "object", required: ["constructor"], properties: { constructor: { type: "object" } } }, {});
  bad({ type: "object", required: ["toString"] }, {});
  // Ein Schlüssel namens __proto__ in properties des Schemas darf keinen anderen Schlüssel erlauben.
  bad({ type: "object", additionalProperties: false, properties: {} }, { toString: 1 });
});

test("AC-12: ein unbekanntes Schema-Wort lässt das Laden scheitern, auch tief im Schema", () => {
  for (const schema of [
    { type: "string", format: "date-time" },
    { enum: [1, 2] },
    { type: "string", minlength: 1 },
    { type: "null" },
    { type: ["string", "number"] },
    { type: "object", additionalProperties: true },
    { type: "object", additionalProperties: { type: "string" } },
    { type: "object", properties: { a: { type: "string", oneOf: [] } } },
    { type: "array", minItems: "1" },
    { type: "object", minProperties: true },
    { enum: [] },
    { enum: "a" },
    { oneOf: {} },
    { oneOf: [{ type: "string" }, { format: "x" }] },
    { $ref: "#/$defs/x", $defs: { x: { type: "object", patternProperties: {} } } },
    { type: "object", $defs: { unbenutzt: { anyOf: [] } } },
  ]) {
    assert.throws(() => compile(schema), JSON.stringify(schema));
  }
  // Beiwerk ist erlaubt.
  assert.doesNotThrow(() => compile({ $schema: "https://json-schema.org/draft/2020-12/schema", $id: "x", title: "t", description: "d", type: "string" }));
});

test("AC-12: ein Verweis, der sich nicht auflösen lässt, lässt das Laden scheitern", () => {
  for (const schema of [
    { $ref: "#/$defs/fehlt" },
    { $ref: "#/$defs/fehlt", $defs: { da: { type: "string" } } },
    { type: "object", properties: { a: { $ref: "#/$defs/fehlt" } }, $defs: {} },
    { $ref: "andere.schema.json#/$defs/x", $defs: { x: { type: "string" } } },
    { $ref: "#/properties/a", properties: { a: { type: "string" } } },
    { $ref: "#/$defs/toString" },
    { $ref: 7 },
  ]) {
    assert.throws(() => compile(schema), JSON.stringify(schema));
  }
});

test("AC-12 (F005): ein Verweis im Kreis ohne Schritt über properties oder items lässt das Laden scheitern", () => {
  for (const schema of [
    { $ref: "#/$defs/a", $defs: { a: { $ref: "#/$defs/a" } } },
    { $ref: "#/$defs/a", $defs: { a: { $ref: "#/$defs/b" }, b: { $ref: "#/$defs/a" } } },
    { $ref: "#/$defs/a", $defs: { a: { type: "string", $ref: "#/$defs/b" }, b: { $ref: "#/$defs/c" }, c: { $ref: "#/$defs/a" } } },
    // Auch unbenutzt und auch unterhalb einer Eigenschaft.
    { type: "string", $defs: { a: { $ref: "#/$defs/a" } } },
    { type: "object", properties: { x: { $ref: "#/$defs/a" } }, $defs: { a: { $ref: "#/$defs/b" }, b: { $ref: "#/$defs/a" } } },
  ]) {
    assert.throws(() => compile(schema), JSON.stringify(schema));
  }
  // Rekursion über properties und items bleibt erlaubt: sie endet mit den Daten.
  const tree = {
    $ref: "#/$defs/node",
    $defs: {
      node: { type: "object", additionalProperties: false, required: ["n"], properties: { n: { type: "integer" }, next: { $ref: "#/$defs/node" }, kids: { type: "array", items: { $ref: "#/$defs/node" } } } },
    },
  };
  ok(tree, { n: 1, next: { n: 2, kids: [{ n: 3 }, { n: 4, next: { n: 5 } }] } });
  bad(tree, { n: 1, next: { n: 2, kids: [{ n: 3 }, { n: 4, next: { n: "5" } }] } });
  // Eine Kette ohne Kreis ist erlaubt.
  ok({ $ref: "#/$defs/a", $defs: { a: { $ref: "#/$defs/b" }, b: { type: "string" } } }, "x");
});

test("AC-12: eine fehlende oder kaputte Schema-Datei lässt das Laden scheitern; die Vertragsdatei lädt und prüft", () => {
  assert.throws(() => loadSchema(join(import.meta.dirname, "gibt-es-nicht.schema.json")));
  assert.throws(() => loadSchema(join(import.meta.dirname, "abschrift.ts")), "kein JSON");
  const check = loadSchema(schemaFile);
  assert.equal(check(full()), undefined);
  assert.equal(typeof check({ ...full(), preis: 1 }), "string");
});

test("AC-7: der Grund nennt Pfad und Regel, nie den Inhalt", () => {
  const check = loadSchema(schemaFile);
  const doc = full();
  doc.stores[1].name = "GEHEIMER-LADENNAME".repeat(20);
  const reason = check(doc);
  assert.equal(typeof reason, "string");
  assert.ok(!reason!.includes("GEHEIM"), "Inhalt im Grund");
  assert.match(reason!, /stores/);
  assert.match(reason!, /name/);
  assert.match(reason!, /maxLength/);
  const extra = check({ ...full(), "GEHEIMER-SCHLUESSEL": 1 });
  assert.ok(!extra!.includes("GEHEIM"), "fremder Schlüsselname im Grund");
});

test("AC-12: das Image bekommt die Schema-Datei unter /app/contracts/claude/schema, .dockerignore lässt genau diesen Ordner zu", () => {
  const root = join(import.meta.dirname, "../..");
  const dockerfile = readFileSync(join(root, "server/Dockerfile"), "utf8");
  assert.match(dockerfile, /^COPY\b.*\bcontracts\/claude\/schema\/?\s+\/app\/contracts\/claude\/schema\/?\s*$/m);
  const ignore = readFileSync(join(root, ".dockerignore"), "utf8").split("\n").map((line) => line.trim());
  assert.ok(ignore.includes("!contracts/claude/schema"), ".dockerignore lässt contracts/claude/schema nicht zu");
  assert.deepEqual(ignore.filter((line) => line.startsWith("!contracts")), ["!contracts/claude/schema"], "nur der Schema-Ordner");
});

// D6 (#286), Spec docs/specs/services/claude-dienst-auftraege.md, AC-1: die vier Wörter, die Auftrag und Ergebnis brauchen.
test("D6 AC-1: oneOf nimmt genau einen passenden Zweig an; keiner und zwei sind ein Fehler", () => {
  const a = { type: "object", additionalProperties: false, required: ["kind"], properties: { kind: { const: "a" }, n: { type: "number" } } };
  const b = { type: "object", additionalProperties: false, required: ["kind"], properties: { kind: { const: "b" } } };
  const one = compile({ oneOf: [{ $ref: "#/$defs/a" }, { $ref: "#/$defs/b" }], $defs: { a, b } });
  assert.equal(one({ kind: "a", n: 1 }), undefined);
  assert.equal(one({ kind: "b" }), undefined);
  assert.equal(one({ kind: "c" }), "$: oneOf");
  assert.equal(one({ kind: "b", n: 1 }), "$: oneOf", "der Schlüssel gehört nur zum anderen Zweig");
  assert.equal(one("a"), "$: oneOf");
  // Überlappende Zweige: ein Wert, der beide erfüllt, ist kein Treffer.
  const overlap = compile({ oneOf: [{ type: "number", minimum: 0 }, { type: "number", maximum: 10 }] });
  assert.equal(overlap(-1), undefined);
  assert.equal(overlap(11), undefined);
  assert.equal(overlap(5), "$: oneOf");
  // Der Pfad nennt die Stelle, nie einen Wert.
  assert.equal(compile({ type: "object", properties: { x: { oneOf: [{ type: "string" }] } } })({ x: 1 }), "$.x: oneOf");
});

test("D6 AC-1: enum, minItems und minProperties weisen mit ihrem Wort ab", () => {
  const word = compile({ enum: ["added", "duplicate"] });
  assert.equal(word("added"), undefined);
  assert.equal(word("skipped"), "$: enum");
  assert.equal(word(1), "$: enum");
  assert.equal(word(["added"]), "$: enum");
  const list = compile({ type: "array", minItems: 1, maxItems: 2, items: { type: "string" } });
  assert.equal(list([]), "$: minItems");
  assert.equal(list(["a"]), undefined);
  assert.equal(list(["a", "b", "c"]), "$: maxItems");
  const fields = compile({ type: "object", additionalProperties: false, minProperties: 1, properties: { a: { type: "boolean" } } });
  assert.equal(fields({}), "$: minProperties");
  assert.equal(fields({ a: true }), undefined);
  // Geerbtes zählt nicht.
  assert.equal(fields(Object.create({ a: true })), "$: minProperties");
});

test("D6 AC-1: die Vertragsschemata für Auftrag und Ergebnis laden", () => {
  for (const name of ["order-v1.schema.json", "result-v1.schema.json", "transcript-v1.schema.json"]) {
    assert.equal(typeof loadSchema(join(contracts, "schema", name)), "function", name);
  }
});
