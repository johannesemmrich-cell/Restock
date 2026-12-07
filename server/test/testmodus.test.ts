// D4 (#284, AC-18): Listen bewusst erweitert (OAuth-Namen, oauthKeysFromEnv, /mcp und Metadatenpfad), dazu Quelltests für oauth-*.ts und mcp.ts.
// T9, T10 (AC-9): Der Testmodus (Sitzung ohne Apple-Anmeldung) ist im ausgelieferten Dienst nicht einschaltbar.
// Der Dienst kennt keinen Schalter; die Sitzung entsteht nur durch scripts/dev-fixture.ts, das im Image fehlt.
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { ROUTES } from "../src/main.ts";

const serverDir = join(import.meta.dirname, "..");
const srcDir = join(serverDir, "src");
const sources = readdirSync(srcDir).filter((name) => name.endsWith(".ts")).map((name) => ({ name, text: readFileSync(join(srcDir, name), "utf8") }));

const allowedNames = [
  "DATABASE_URL", "PORT", "HOST", "PUBLIC_URL", "NODE_ENV",
  // D2 (#282): Tür und Apple-Anmeldung, bewusst ergänzt.
  "ALLOWED_APPLE_SUBS", "APPLE_TEAM_ID", "APPLE_KEY_ID", "APPLE_CLIENT_IDS", "APPLE_PRIVATE_KEY", "APPLE_TOKEN_KEY", "APPLE_WEB_CLIENT_ID",
  // D4 (#284, E4): die zwei Namen des Ausstellers, bewusst ergänzt; gelesen nur als Literal in oauth-provider.ts.
  "OAUTH_COOKIE_KEYS", "OAUTH_SIGNING_JWK",
  // D7 (#287): Weckruf (APNs), bewusst ergänzt.
  "APNS_TEAM_ID", "APNS_KEY_ID", "APNS_PRIVATE_KEY", "APNS_TOPIC",
];
const OAUTH_NAMES = ["OAUTH_COOKIE_KEYS", "OAUTH_SIGNING_JWK"];

// D4 (#284): die sechs Dateien des Ausstellers und der MCP-Handler. Fehlt eine, scheitert der Quelltest mit klarer Meldung,
// statt über eine leere Menge still zu bestehen.
const OAUTH_FILES = ["oauth-adapter.ts", "oauth-consent.ts", "oauth-interaction.ts", "oauth-provider.ts", "oauth-resource.ts", "oauth-return.ts"];
function mustRead(name: string): string {
  const found = sources.find((source) => source.name === name);
  assert.ok(found, `server/src/${name} fehlt: der Quelltest kann die Datei nicht prüfen`);
  return found.text;
}

test("T9/AC-9: src/ liest nur die erlaubten Umgebungsnamen, nie dynamisch", () => {
  assert.ok(sources.length >= 10, "src/ ist zu klein");
  for (const { name, text } of sources) {
    for (const match of text.matchAll(/\b(?:process\.env|env)\.([A-Za-z_][A-Za-z0-9_]*)/g)) {
      assert.ok(allowedNames.includes(match[1]), `${name}: unerlaubter Umgebungsname ${match[1]}`);
    }
    // apple.ts und main.ts lesen die APPLE_*-Namen aus festen Listen und Literalen (alle in allowedNames), nie aus Eingaben.
    if (name !== "apple.ts" && name !== "main.ts" && name !== "apns.ts") assert.ok(!/\b(?:process\.env|env)\s*\[/.test(text), `${name}: dynamischer Zugriff auf die Umgebung`);
    assert.ok(!/Object\.(?:keys|entries|values|assign)\(\s*(?:process\.env|env)\b/.test(text), `${name}: Umgebung wird aufgezählt`);
    assert.ok(!/\.\.\.\s*(?:process\.env|env)\b/.test(text), `${name}: Umgebung wird verteilt`);
    assert.ok(!/\bprocess\.env\s*(?:[,)]|$)/m.test(text.replace(/(?:publicUrlFromEnv|allowedSubsFromEnv|appleConfigFromEnv|oauthKeysFromEnv|apnsConfigFromEnv)\(process\.env\)/g, "")), `${name}: Umgebung wird weitergereicht`);
  }
});

test("T9/AC-9: src/ importiert nichts aus scripts/ oder test/", () => {
  for (const { name, text } of sources) {
    for (const match of text.matchAll(/(?:from\s+|import\s*\(\s*|import\s+)["']([^"']+)["']/g)) {
      assert.ok(!/(^|\/)(scripts|test)(\/|$)/.test(match[1]), `${name}: importiert ${match[1]}`);
      assert.ok(!/dev-fixture/.test(match[1]), `${name}: importiert ${match[1]}`);
    }
  }
});

// D4 (#284, AC-18): /mcp und der Metadatenpfad der Ressource stehen in der Tabelle. Die Wege des Ausstellers (/oauth/*, die zwei
// Discovery-Dokumente) zweigen vor bridge() ab und stehen nicht in der Tabelle.
test("T9/AC-9: die Routentabelle enthält genau /health, /app/ping, /app/transcript (D3, #283), /app/device (D7, #287), die zwei Auftragswege (D6, #286), die drei /auth-Wege, /mcp und den Metadatenpfad der Ressource", () => {
  assert.deepEqual(Object.keys(ROUTES).sort(),
    ["/.well-known/oauth-protected-resource/mcp", "/app/device", "/app/orders/claim", "/app/orders/result", "/app/ping", "/app/transcript", "/auth/apple", "/auth/delete", "/auth/logout", "/health", "/mcp"]);
});

test("AC-18: die Dateien des Ausstellers lesen die Umgebung nie dynamisch und nur die zwei OAuth-Namen als Literal", () => {
  for (const name of OAUTH_FILES) {
    const text = mustRead(name);
    assert.ok(!/\b(?:process\.env|env)\s*\[/.test(text), `${name}: dynamischer Zugriff auf die Umgebung`);
    for (const match of text.matchAll(/\b(?:process\.env|env)\.([A-Za-z_][A-Za-z0-9_]*)/g)) {
      assert.ok(OAUTH_NAMES.includes(match[1]), `${name}: liest ${match[1]}`);
    }
  }
  const provider = mustRead("oauth-provider.ts");
  for (const variable of OAUTH_NAMES) assert.ok(provider.includes(`env.${variable}`), `oauth-provider.ts liest ${variable} nicht als Literal`);
  assert.ok(mustRead("main.ts").includes("oauthKeysFromEnv(process.env)"), "main.ts reicht die Umgebung nicht an oauthKeysFromEnv");
});

test("AC-18: createSession und findOrCreate kommen in den sechs oauth-*.ts und in mcp.ts nicht vor", () => {
  for (const name of [...OAUTH_FILES, "mcp.ts"]) {
    const text = mustRead(name);
    assert.ok(!text.includes("createSession"), `${name} nennt createSession`);
    assert.ok(!text.includes("findOrCreate"), `${name} nennt findOrCreate`);
  }
  // Konten entstehen im Web-Weg nur über die Tür.
  assert.match(mustRead("oauth-return.ts"), /\badmit\(/, "oauth-return.ts geht nicht über admit");
});

// Seit D5 (#285) registriert mcp.ts die vier Lesewerkzeuge; seit D6 (#286) dazu fünf Schreibwerkzeuge und get_order_result.
test("AC-4: mcp.ts registriert nur die zehn Werkzeuge aus D5 und D6 und heißt restock", () => {
  const text = mustRead("mcp.ts");
  const tools = [...text.matchAll(/registerTool\("([a-z_]+)"/g)].map((match) => match[1]).sort();
  assert.deepEqual(tools, ["add_items", "check_off", "due_soon", "get_order_result", "list_items", "move_item", "overview", "search_items", "update_item", "withdraw_item"], "mcp.ts registriert andere Werkzeuge");
  assert.equal(text.match(/registerTool|\.tool\(/g)?.length, 10, "mcp.ts registriert ein weiteres Werkzeug");
  assert.ok(text.includes("createMcpHandler("), "mcp.ts baut den Handler nicht mit createMcpHandler");
  assert.match(text, /name:\s*"restock"/, "MCP-Servername ist nicht restock");
});

test("T9/AC-9: createSession kommt in src/ nur in accounts.ts und auth.ts (nach Apple-Prüfung) vor", () => {
  for (const { name, text } of sources) {
    if (name === "accounts.ts") continue;
    // auth.ts gibt nach geprüfter Apple-Anmeldung die Sitzung aus; keine andere Datei darf es.
    assert.ok(name === "auth.ts" || !text.includes("createSession"), `${name} nennt createSession`);
    assert.ok(!text.includes("findOrCreate"), `${name} nennt findOrCreate`);
  }
});

function runFixture(settings: Record<string, string>) {
  const env: Record<string, string> = { PATH: process.env.PATH ?? "", ...settings };
  return spawnSync(process.execPath, [join(serverDir, "scripts/dev-fixture.ts")], { env, encoding: "utf8", timeout: 20_000 });
}

test("T10/AC-9: das Fixture lehnt eine Datenbank außerhalb von Loopback ab, ohne Adresse oder Passwort zu nennen", () => {
  for (const url of [
    "postgres" + "://geheim-nutzer:geheim-passwort@db.example.test:5432/postgres",
    "postgres" + "://geheim-nutzer:geheim-passwort@192.168.1.5:5432/postgres",
    "postgres" + "://geheim-nutzer:geheim-passwort@127.0.0.1.example.test:5432/postgres",
  ]) {
    const child = runFixture({ DATABASE_URL: url });
    assert.notEqual(child.status, 0, url);
    const output = child.stdout + child.stderr;
    assert.ok(!output.includes("SESSION_TOKEN"), "es darf keine Sitzung entstehen");
    for (const secret of ["geheim-nutzer", "geheim-passwort", "example.test", "192.168"]) assert.ok(!output.includes(secret), `Ausgabe nennt ${secret}`);
  }
});

test("T10/AC-9: das Fixture lehnt Parameter ab, die in pg den Host überschreiben, sofort und ohne zu verbinden", () => {
  for (const url of [
    "postgres" + "://u@localhost/db?host=192.0.2.1",
    "postgres" + "://u@localhost/db?hostaddr=192.0.2.1",
    "postgres" + "://u@127.0.0.1:5432/db?sslmode=disable",
  ]) {
    const began = Date.now();
    const child = runFixture({ DATABASE_URL: url });
    assert.notEqual(child.status, 0, url);
    assert.equal(child.error, undefined, `${url}: Zeitüberschreitung`);
    assert.ok(Date.now() - began < 5000, `${url}: dauerte ${Date.now() - began} ms`);
    const output = child.stdout + child.stderr;
    assert.ok(!output.includes("SESSION_TOKEN"), "es darf keine Sitzung entstehen");
    assert.ok(!output.includes("192.0.2.1"), `${url}: Ausgabe nennt die Adresse`);
  }
});

test("T10/AC-9: das Fixture lehnt NODE_ENV=production ab, auch bei Loopback", () => {
  const child = runFixture({ DATABASE_URL: "postgres://postgres@127.0.0.1:1/postgres", NODE_ENV: "production" });
  assert.notEqual(child.status, 0);
  assert.ok(!(child.stdout + child.stderr).includes("SESSION_TOKEN"));
  assert.match(child.stdout + child.stderr, /NODE_ENV/);
});

test("T10/AC-9: das Fixture lehnt eine fehlende DATABASE_URL ab", () => {
  const child = runFixture({});
  assert.notEqual(child.status, 0);
  assert.match(child.stdout + child.stderr, /DATABASE_URL/);
});
