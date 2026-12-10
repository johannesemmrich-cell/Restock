// T6, T7 (AC-7): PUBLIC_URL ist Pflicht ohne Vorgabewert
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import { publicUrlFromEnv } from "../src/config.ts";

const valid = ["https://example.test", "https://claude.example.test", "http://127.0.0.1:8080", "http://localhost:3000", "http://[::1]:8080"];
const invalid = [
  undefined, "", "   ", "example.test", "ftp://example.test", "http://example.test", "http://192.168.1.5:8080",
  "https://example.test/pfad", "https://example.test/?q=1", "https://example.test#frag", "https://nutzer:passwort@example.test",
  "https://nutzer@example.test", "not a url",
];

test("T6/AC-7: gültige Adressen werden angenommen", () => {
  for (const value of valid) assert.equal(typeof publicUrlFromEnv({ PUBLIC_URL: value }), "string", value);
  assert.equal(new URL(publicUrlFromEnv({ PUBLIC_URL: "https://example.test" })).hostname, "example.test");
});

test("T6/AC-7: ungültige oder fehlende Adressen werfen einen Fehler, der nur den Variablennamen nennt", () => {
  for (const value of invalid) {
    assert.throws(() => publicUrlFromEnv(value === undefined ? {} : { PUBLIC_URL: value }), (error: Error) => {
      assert.equal(error.message, "PUBLIC_URL", String(value));
      for (const part of ["passwort", "nutzer", "example.test", "192.168"]) assert.ok(!String(error.stack).includes(part), `${value}: ${part} im Stack`);
      return true;
    }, String(value));
  }
});

function runService(extra: Record<string, string>) {
  const settings: Record<string, string> = {
    PATH: process.env.PATH ?? "",
    DATABASE_URL: "postgres://geheim-nutzer:geheim-passwort@127.0.0.1:1/postgres",
    ...extra,
  };
  return spawnSync(process.execPath, [join(import.meta.dirname, "../src/main.ts")], { env: settings, encoding: "utf8", timeout: 20_000 });
}

test("T7/AC-7: als Prozess ohne PUBLIC_URL endet der Dienst mit Exit 1 und gibt keinen Wert aus", () => {
  const child = runService({});
  assert.equal(child.status, 1);
  const output = child.stdout + child.stderr;
  assert.match(output, /PUBLIC_URL/);
  for (const secret of ["geheim-nutzer", "geheim-passwort", "127.0.0.1:1"]) assert.ok(!output.includes(secret), `Ausgabe nennt ${secret}`);
});

test("T7/AC-7: als Prozess mit ungültiger PUBLIC_URL endet der Dienst mit Exit 1 und nennt den Wert nicht", () => {
  const child = runService({ PUBLIC_URL: "http://nutzer:passwort@example.test/pfad" });
  assert.equal(child.status, 1);
  const output = child.stdout + child.stderr;
  assert.match(output, /PUBLIC_URL/);
  for (const secret of ["passwort", "example.test", "geheim-passwort"]) assert.ok(!output.includes(secret), `Ausgabe nennt ${secret}`);
});

// D2 (#282, AC-5, AC-10): Tür und Apple-Einstellungen beenden den Prozess mit Exit 1 und nennen nie einen Wert.
const base = { PUBLIC_URL: "https://claude.example.test" };

test("AC-5: als Prozess ohne ALLOWED_APPLE_SUBS endet der Dienst mit Exit 1 und nennt nur den Namen", () => {
  const cases: Record<string, string>[] = [{}, { ALLOWED_APPLE_SUBS: "" }, { ALLOWED_APPLE_SUBS: "a,,b" }, { ALLOWED_APPLE_SUBS: "a,*" }];
  for (const extra of cases) {
    const child = runService({ ...base, ...extra });
    assert.equal(child.status, 1, JSON.stringify(extra));
    const output = child.stdout + child.stderr;
    assert.match(output, /door invalid: ALLOWED_APPLE_SUBS$/m);
    assert.doesNotMatch(output, /listening/);
    for (const secret of ["geheim-nutzer", "geheim-passwort", "a,,b", "a,*"]) assert.ok(!output.includes(secret), `Ausgabe nennt ${secret}`);
  }
});

test("#299 T9/AC-5: eine ungültige Tagesgrenze beendet den Dienst mit Exit 1 und nennt nur den Namen", () => {
  for (const extra of [{ ALLOWED_APPLE_SUBS: "*", NEW_ACCOUNTS_PER_DAY: "zwanzig-geheim" }, { ALLOWED_APPLE_SUBS: "sub.geheim", NEW_ACCOUNTS_PER_DAY: "4711" }]) {
    const child = runService({ ...base, ...extra });
    assert.equal(child.status, 1, JSON.stringify(extra));
    const output = child.stdout + child.stderr;
    assert.match(output, /door invalid: NEW_ACCOUNTS_PER_DAY$/m);
    assert.doesNotMatch(output, /listening/);
    for (const secret of ["zwanzig-geheim", "sub.geheim", "4711"]) assert.ok(!output.includes(secret), `Ausgabe nennt ${secret}`);
  }
});

test("AC-10: fehlerhafte APPLE_*-Einstellungen beenden den Dienst mit Exit 1 und nennen nur den Namen", () => {
  const child = runService({
    ...base, ALLOWED_APPLE_SUBS: "sub.a", APPLE_TEAM_ID: "TEAM123456", APPLE_KEY_ID: "KEY1234567", APPLE_CLIENT_IDS: "com.johannesemmrich.Restock",
    APPLE_PRIVATE_KEY: "GEHEIMER-SCHLUESSEL-KEIN-PEM", APPLE_TOKEN_KEY: "GEHEIMER-TOKENSCHLUESSEL",
  });
  assert.equal(child.status, 1);
  const output = child.stdout + child.stderr;
  assert.match(output, /APPLE_PRIVATE_KEY/);
  for (const secret of ["GEHEIMER-SCHLUESSEL", "GEHEIMER-TOKENSCHLUESSEL"]) assert.ok(!output.includes(secret), `Ausgabe nennt ${secret}`);
});
