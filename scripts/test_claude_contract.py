#!/usr/bin/env python3
"""Strukturtest Vertrag Claude-Verbindung (Issue #280, Epic #279).

Prüft ohne Fremdpakete:
- jedes Beispiel unter contracts/claude/valid/ erfüllt sein Schema und die Zusatzregeln,
- jedes Beispiel unter contracts/claude/invalid/ verletzt mindestens eins von beiden,
- jede Auftragsart und die Abschrift haben gültige und ungültige Beispiele,
- die ```json-Blöcke in docs/vertrag/claude-verbindung.md sind gültig und gleichen einem Beispiel,
- der Vertrag nennt alle Werkzeuge, Auftragsarten, Ablehnungsgründe und die Ausschlüsse,
- die Beispieldateien stehen in der festen Schreibweise (Schlüssel sortiert; gültige mit zwei Leerzeichen
  eingerückt, ungültige kompakt in einer Zeile).

Der Validator kann genau die Teilmenge von JSON Schema, die die drei Schemas benutzen; ein
unbekanntes Schlüsselwort lässt den Test scheitern, damit er nie still weniger prüft.
"""
import json
import re
import sys
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTRACT = ROOT / "contracts" / "claude"
DOC = ROOT / "docs" / "vertrag" / "claude-verbindung.md"

KINDS = ["add_items", "check_off", "uncheck", "update_item", "move_item", "withdraw_item"]
TOOLS_READ = ["overview", "list_items", "search_items", "due_soon", "get_order_result"]
TOOLS_WRITE = ["add_items", "check_off", "update_item", "move_item", "withdraw_item"]
REASONS = ["invalid", "missing", "stale"]
EXCLUDED = ["Fotos", "Mitgliedernamen", "Preise", "Kaufhistorie", "Menüplan", "Rezepte", "Entwickler"]

KNOWN_KEYWORDS = {
    "$schema", "$id", "title", "description", "$defs", "$ref", "oneOf", "type", "const", "enum",
    "properties", "required", "additionalProperties", "items", "minItems", "maxItems",
    "minLength", "maxLength", "pattern", "minimum", "maximum", "exclusiveMinimum", "minProperties",
}


def load_schema(name):
    return json.loads((CONTRACT / "schema" / name).read_text(encoding="utf-8"))


SCHEMAS = {
    "transcript": load_schema("transcript-v1.schema.json"),
    "order": load_schema("order-v1.schema.json"),
    "result": load_schema("result-v1.schema.json"),
}


def resolve(ref, root):
    assert ref.startswith("#/"), ref
    node = root
    for part in ref[2:].split("/"):
        node = node[part]
    return node


def type_ok(value, expected):
    if expected == "object":
        return isinstance(value, dict)
    if expected == "array":
        return isinstance(value, list)
    if expected == "string":
        return isinstance(value, str)
    if expected == "boolean":
        return isinstance(value, bool)
    if expected == "integer":
        return isinstance(value, int) and not isinstance(value, bool)
    if expected == "number":
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    raise AssertionError(f"unbekannter Typ {expected}")


def validate(value, schema, root, path="$"):
    """Liefert eine Liste von Fehlern (leer = gültig)."""
    unknown = set(schema) - KNOWN_KEYWORDS
    if unknown:
        raise AssertionError(f"unbekanntes Schlüsselwort {sorted(unknown)} bei {path}")
    if "$ref" in schema:
        return validate(value, resolve(schema["$ref"], root), root, path)
    if "oneOf" in schema:
        hits = [s for s in schema["oneOf"] if not validate(value, s, root, path)]
        return [] if len(hits) == 1 else [f"{path}: passt auf {len(hits)} statt genau 1 Form"]
    errors = []
    if "const" in schema and value != schema["const"]:
        return [f"{path}: {value!r} ist nicht {schema['const']!r}"]
    if "enum" in schema and value not in schema["enum"]:
        return [f"{path}: {value!r} nicht in {schema['enum']}"]
    if "type" in schema and not type_ok(value, schema["type"]):
        return [f"{path}: Typ {schema['type']} erwartet"]
    if isinstance(value, dict):
        props = schema.get("properties", {})
        for key in schema.get("required", []):
            if key not in value:
                errors.append(f"{path}: Pflichtfeld {key} fehlt")
        if schema.get("additionalProperties") is False:
            for key in value:
                if key not in props:
                    errors.append(f"{path}: Schlüssel {key} ist nicht erlaubt")
        if len(value) < schema.get("minProperties", 0):
            errors.append(f"{path}: zu wenige Schlüssel")
        for key, sub in props.items():
            if key in value:
                errors += validate(value[key], sub, root, f"{path}.{key}")
    if isinstance(value, list):
        if len(value) < schema.get("minItems", 0):
            errors.append(f"{path}: zu wenige Einträge")
        if "maxItems" in schema and len(value) > schema["maxItems"]:
            errors.append(f"{path}: zu viele Einträge")
        if "items" in schema:
            for i, entry in enumerate(value):
                errors += validate(entry, schema["items"], root, f"{path}[{i}]")
    if isinstance(value, str):
        if len(value) < schema.get("minLength", 0):
            errors.append(f"{path}: zu kurz")
        if "maxLength" in schema and len(value) > schema["maxLength"]:
            errors.append(f"{path}: zu lang")
        if "pattern" in schema and not re.search(schema["pattern"], value):
            errors.append(f"{path}: Muster {schema['pattern']} verfehlt")
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        if "minimum" in schema and value < schema["minimum"]:
            errors.append(f"{path}: kleiner als {schema['minimum']}")
        if "maximum" in schema and value > schema["maximum"]:
            errors.append(f"{path}: größer als {schema['maximum']}")
        if "exclusiveMinimum" in schema and value <= schema["exclusiveMinimum"]:
            errors.append(f"{path}: nicht größer als {schema['exclusiveMinimum']}")
    return errors


def ts(text):
    return datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)


def rule_errors(kind, doc):
    """Zusatzregeln des Vertrags, die JSON Schema nicht ausdrückt."""
    errors = []
    if kind == "transcript":
        store_ids = [s["id"] for s in doc["stores"]]
        if len(set(store_ids)) != len(store_ids):
            errors.append("Ladenkennung doppelt")
        item_ids = [i["id"] for i in doc["items"]] + [i["id"] for i in doc["recentlyCompleted"]]
        if len(set(item_ids)) != len(item_ids):
            errors.append("Artikelkennung doppelt")
        generated = ts(doc["generatedAt"])
        for entry in doc["items"] + doc["recentlyCompleted"] + doc["dueSoon"]:
            if "storeID" in entry and entry["storeID"] not in store_ids:
                errors.append(f"unbekannter Laden {entry['storeID']}")
        for entry in doc["items"] + doc["recentlyCompleted"]:
            if ts(entry["lastModified"]) > generated:
                errors.append("lastModified nach generatedAt")
        for entry in doc["recentlyCompleted"]:
            done = ts(entry["completedAt"])
            if done > generated or generated - done > timedelta(days=7):
                errors.append("erledigt außerhalb der letzten 7 Tage")
        for store in doc["stores"]:
            count = sum(1 for i in doc["items"] if i.get("storeID") == store["id"])
            if count != store["openCount"]:
                errors.append(f"openCount {store['name']} ist {store['openCount']} statt {count}")
    elif kind == "order" and doc.get("kind") == "add_items":
        ids = [line.get("id") for line in doc.get("lines", [])]
        if len(set(ids)) != len(ids):
            errors.append("Zeilenkennung doppelt")
    elif kind == "result":
        ids = [line["lineID"] for line in doc.get("lines", [])]
        if len(set(ids)) != len(ids):
            errors.append("Zeilenkennung doppelt")
        for line in doc.get("lines", []):
            has_item = "itemID" in line
            if line["outcome"] in ("added", "duplicate") and not has_item:
                errors.append("Zeile ohne itemID")
            if line["outcome"] == "invalid" and (has_item or "storeID" in line):
                errors.append("abgelehnte Zeile mit Artikel")
        if "lines" in doc and "itemID" in doc:
            errors.append("lines und itemID zugleich")
    return errors


def kind_of(path):
    return path.stem.split("-")[0]


def check(kind, doc):
    try:
        errors = validate(doc, SCHEMAS[kind], SCHEMAS[kind])
        branch = {"order": doc.get("kind"), "result": doc.get("outcome")}.get(kind)
        if errors and branch in SCHEMAS[kind].get("$defs", {}):
            # Genauere Meldung: der Zweig, den das Dokument selbst nennt.
            errors = validate(doc, SCHEMAS[kind]["$defs"][branch], SCHEMAS[kind]) or errors
        return errors or rule_errors(kind, doc)
    except (KeyError, TypeError) as exc:  # Zusatzregeln auf formfalschen Dokumenten
        return [f"nicht prüfbar: {exc!r}"]


def files(sub):
    return sorted((CONTRACT / sub).glob("*.json"))


def doc_json_blocks():
    text = DOC.read_text(encoding="utf-8")
    return [json.loads(b) for b in re.findall(r"```json\n(.*?)```", text, re.S)]


def classify(doc):
    if "generatedAt" in doc:
        return "transcript"
    if "orderID" in doc:
        return "result"
    return "order"


class ContractTests(unittest.TestCase):
    def test_valid_examples_pass(self):
        self.assertTrue(files("valid"))
        for path in files("valid"):
            with self.subTest(path.name):
                doc = json.loads(path.read_text(encoding="utf-8"))
                self.assertEqual(check(kind_of(path), doc), [])

    def test_invalid_examples_fail(self):
        self.assertTrue(files("invalid"))
        for path in files("invalid"):
            with self.subTest(path.name):
                doc = json.loads(path.read_text(encoding="utf-8"))
                self.assertNotEqual(check(kind_of(path), doc), [], "ungültiges Beispiel wird angenommen")

    def test_every_kind_has_examples(self):
        for sub in ("valid", "invalid"):
            names = [p.name for p in files(sub)]
            for kind in KINDS:
                self.assertTrue(any(n.startswith(f"order-{kind}") for n in names), f"{sub}: {kind}")
            self.assertTrue(any(n.startswith("transcript") for n in names), f"{sub}: transcript")
            self.assertTrue(any(n.startswith("result") for n in names), f"{sub}: result")
        valid_reasons = {json.loads(p.read_text())["reason"] for p in files("valid")
                         if p.name.startswith("result") and "reason" in json.loads(p.read_text())}
        self.assertEqual(valid_reasons, set(REASONS))

    def test_schema_kinds_match_contract(self):
        refs = [entry["$ref"].split("/")[-1] for entry in SCHEMAS["order"]["oneOf"]]
        self.assertEqual(refs, KINDS)

    def test_canonical_formatting(self):
        for path in files("valid") + files("invalid") + sorted((CONTRACT / "schema").glob("*.json")):
            with self.subTest(path.name):
                if path.parent.name == "schema":
                    json.loads(path.read_text(encoding="utf-8"))
                    continue
                text = path.read_text(encoding="utf-8")
                if path.parent.name == "invalid":  # eine Zeile, kompakt
                    canonical = json.dumps(json.loads(text), ensure_ascii=False, sort_keys=True,
                                           separators=(",", ":")) + "\n"
                else:
                    canonical = json.dumps(json.loads(text), ensure_ascii=False, indent=2, sort_keys=True) + "\n"
                self.assertEqual(text, canonical)

    def test_doc_blocks_valid_and_match_examples(self):
        blocks = doc_json_blocks()
        self.assertGreaterEqual(len(blocks), 4)
        examples = [json.loads(p.read_text(encoding="utf-8")) for p in files("valid")]
        for i, block in enumerate(blocks):
            with self.subTest(block=i):
                self.assertEqual(check(classify(block), block), [])
                self.assertIn(block, examples, "Block im Vertrag weicht von den Beispieldateien ab")

    def test_doc_names_tools_kinds_reasons_exclusions(self):
        text = DOC.read_text(encoding="utf-8")
        for word in TOOLS_READ + TOOLS_WRITE + KINDS + REASONS + EXCLUDED:
            with self.subTest(word):
                self.assertIn(word, text)
        for field in ("generatedAt", "lastModified", "addedByClaude", "expectedLastModified", "dueSince"):
            self.assertIn(f"`{field}`", text)

    def test_validator_rejects_unknown_keyword(self):
        with self.assertRaises(AssertionError):
            validate({}, {"uniqueItems": True}, {})


if __name__ == "__main__":
    result = unittest.main(exit=False, verbosity=1).result
    sys.exit(0 if result.wasSuccessful() else 1)
