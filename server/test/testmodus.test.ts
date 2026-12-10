// D4 (#284, AC-18): Listen bewusst erweitert (OAuth-Namen, oauthKeysFromEnv, /mcp und Metadatenpfad), dazu Quelltests für oauth-*.ts und mcp.ts.
// T9, T10 (AC-9): Der Testmodus (Sitzung ohne Apple-Anmeldung) ist im ausgelieferten Dienst nicht einschaltbar.
// Der Dienst kennt keinen Schalter; die Sitzung entsteht nur durch scripts/dev-fixture.ts, das im Image fehlt.
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { generateKeyPairSync, randomBytes, randomUUID } from "node:crypto";
import { readdirSync, readFileSync } from "node:fs";
import { createServer } from "node:net";
import { join } from "node:path";
import pg from "pg";
import { ROUTES, start } from "../src/main.ts";
import { oauthKeysFromEnv } from "../src/oauth-provider.ts";

const serverDir = join(import.meta.dirname, "..");
const srcDir = join(serverDir, "src");
const sources = readdirSync(srcDir).filter((name) => name.endsWith(".ts")).map((name) => ({ name, text: readFileSync(join(srcDir, name), "utf8") }));

const allowedNames = [
  "DATABASE_URL", "PORT", "HOST", "PUBLIC_URL", "NODE_ENV",
  // D2 (#282): Tür und Apple-Anmeldung, bewusst ergänzt.
  "ALLOWED_APPLE_SUBS", "NEW_ACCOUNTS_PER_DAY", "APPLE_TEAM_ID", "APPLE_KEY_ID", "APPLE_CLIENT_IDS", "APPLE_PRIVATE_KEY", "APPLE_TOKEN_KEY", "APPLE_WEB_CLIENT_ID",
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
    assert.ok(!/\bprocess\.env\s*(?:[,)]|$)/m.test(text.replace(/(?:publicUrlFromEnv|doorFromEnv|appleConfigFromEnv|oauthKeysFromEnv|apnsConfigFromEnv)\(process\.env\)/g, "")), `${name}: Umgebung wird weitergereicht`);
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

// A6 (#293, A6-T41 und A6-T42): Der Testmodus stellt zusätzlich ein Zugriffs-Token für /mcp aus, damit ein Durchlauf einen echten
// tools/call add_items an /mcp schicken kann. Die Schlüssel entstehen frisch und gehören nur Dienstprozess und Fixture.
async function freePort(): Promise<number> {
  const probe = createServer();
  await new Promise<void>((done) => probe.listen(0, "127.0.0.1", done));
  const { port } = probe.address() as { port: number };
  await new Promise<void>((done) => probe.close(() => done()));
  return port;
}

test("A6-T41: das Fixture gibt SESSION_TOKEN und MCP_TOKEN aus; jedes Token öffnet nur seine Tür, die Ausgabe nennt weder Schlüssel noch Adresse", async (t) => {
  const base = process.env.DATABASE_URL;
  assert.ok(base, "DATABASE_URL fehlt: der Test läuft nur gegen echtes Postgres");
  const dbName = `t_dev_${randomUUID().replaceAll("-", "")}`;
  const admin = new pg.Pool({ connectionString: base });
  await admin.query(`CREATE DATABASE ${dbName}`);
  const databaseUrl = new URL(base);
  databaseUrl.pathname = `/${dbName}`;
  const port = await freePort();
  const publicUrl = `http://127.0.0.1:${port}`;
  const cookieKeys = randomBytes(32).toString("hex");
  const signingJwk = JSON.stringify(generateKeyPairSync("ec", { namedCurve: "P-256" }).privateKey.export({ format: "jwk" }));
  const keys = oauthKeysFromEnv({ OAUTH_COOKIE_KEYS: cookieKeys, OAUTH_SIGNING_JWK: signingJwk });
  const running = await start({
    databaseUrl: databaseUrl.toString(), port, migrationsDir: join(serverDir, "migrations"), applicationName: "restock-test-testmodus",
    auth: { allowedSubs: new Set(["dev.fixture.simulator"]) }, oauth: { publicUrl, keys },
  });
  t.after(async () => {
    await running.close();
    await admin.query(`DROP DATABASE ${dbName} WITH (FORCE)`);
    await admin.end();
  });
  await running.ready;

  const child = runFixture({ DATABASE_URL: databaseUrl.toString(), PUBLIC_URL: publicUrl, OAUTH_COOKIE_KEYS: cookieKeys, OAUTH_SIGNING_JWK: signingJwk });
  assert.equal(child.status, 0, `Fixture endete mit ${child.status}: ${child.stderr}`);
  const output = child.stdout + child.stderr;
  const lines = child.stdout.trim().split("\n");
  assert.equal(lines.length, 2, "genau zwei Zeilen: SESSION_TOKEN und MCP_TOKEN");
  const session = /^SESSION_TOKEN=(\S+)$/.exec(lines[0])?.[1];
  const mcpToken = /^MCP_TOKEN=(\S+)$/.exec(lines[1])?.[1];
  assert.ok(session && mcpToken, "SESSION_TOKEN= und MCP_TOKEN= fehlen");
  for (const secret of [cookieKeys, signingJwk, JSON.parse(signingJwk).d, "127.0.0.1", String(port)]) assert.ok(!output.includes(secret), "Ausgabe nennt einen Schlüssel oder die Adresse");

  const initialize = (token: string) => fetch(`${publicUrl}/mcp`, {
    method: "POST",
    headers: { "content-type": "application/json", accept: "application/json, text/event-stream", authorization: `Bearer ${token}` },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "test", version: "1" } } }),
  });
  const ping = (token: string) => fetch(`${publicUrl}/app/ping`, { headers: { authorization: `Bearer ${token}` } });
  const accepted = await initialize(mcpToken);
  assert.equal(accepted.status, 200, "MCP_TOKEN besteht initialize an /mcp");
  await accepted.arrayBuffer();
  assert.equal((await initialize(session)).status, 401, "SESSION_TOKEN gilt an /mcp nicht");
  assert.equal((await ping(mcpToken)).status, 401, "MCP_TOKEN gilt an /app/ping nicht");
  assert.equal((await ping(session)).status, 204, "SESSION_TOKEN öffnet /app/ping");
});

test("A6-T42: dev-up.sh erzeugt die OAuth-Schlüssel frisch, gibt sie nur Dienstprozess und Fixture und schreibt MCP_TOKEN in die Zustandsdatei", () => {
  const script = readFileSync(join(serverDir, "scripts/dev-up.sh"), "utf8");
  assert.ok(!/unset[^\n]*OAUTH_(COOKIE_KEYS|SIGNING_JWK)/.test(script), "dev-up.sh entfernt die OAuth-Schlüssel noch");
  assert.ok(!/export\s+OAUTH_/.test(script), "dev-up.sh exportiert einen OAuth-Schlüssel");
  assert.match(script, /generateKeyPairSync\(\s*["']ec["']/, "kein frisches ES256-Schlüsselpaar");
  assert.match(script, /P-256/, "der Signaturschlüssel ist nicht P-256");
  const bytes = Number(/randomBytes\((\d+)\)/.exec(script)?.[1]);
  assert.ok(bytes >= 24, "der Cookie-Schlüssel hat keine 32 Zeichen");
  // Genau zwei Befehle bekommen die Schlüssel: der Dienstprozess und das Fixture.
  const givenTo = script.split("\n").filter((line) => /OAUTH_COOKIE_KEYS=/.test(line) || /OAUTH_SIGNING_JWK=/.test(line));
  assert.equal(givenTo.length, 2, `Schlüssel an ${givenTo.length} Stellen vergeben`);
  assert.ok(script.includes("dev-fixture.ts"), "das Fixture fehlt");
  // Nichts davon wird ausgegeben oder in die Zustandsdatei geschrieben.
  for (const line of script.split("\n").filter((l) => /\b(echo|printf)\b/.test(l))) {
    assert.ok(!/OAUTH_|cookie_keys|signing_jwk/i.test(line), `Schlüssel in einer Ausgabezeile: ${line.trim()}`);
  }
  assert.match(script, /chmod 600 "\$work_dir\/state"/, "die Zustandsdatei hat nicht die Rechte 600");
  const stateWrite = script.slice(script.indexOf("printf 'DATABASE_URL="), script.indexOf("chmod 600"));
  assert.match(script, /MCP_TOKEN=\?\*/, "dev-up.sh prüft nicht, dass das Fixture MCP_TOKEN= geliefert hat");
  assert.ok(stateWrite.includes("$fixture_out"), "die Ausgabe des Fixtures (SESSION_TOKEN und MCP_TOKEN) steht nicht in der Zustandsdatei");
});
