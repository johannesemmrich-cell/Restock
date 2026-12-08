// Testmodus für Simulator-Durchläufe auf dem Mac (Muster: loose-ends server/scripts/local-fixture.ts @ df675ef): legt ein Konto
// und eine Sitzung direkt in der lokalen Wegwerf-Datenbank an, ohne Apple-Anmeldung, und gibt die Sitzung als SESSION_TOKEN=… aus.
// Seit A6 (#293) dazu ein Zugriffs-Token für /mcp als MCP_TOKEN=… (Aussteller wie im Dienst gebaut, Schlüssel und PUBLIC_URL von dev-up.sh).
// Nur für dev-up.sh; liegt nicht im Image. Verweigert jede Datenbank außerhalb von Loopback und NODE_ENV=production,
// und nennt dabei nie Adresse oder Passwort.
import pg from "pg";
import { parse } from "pg-connection-string";
import { createSession, findOrCreate } from "../src/accounts.ts";
import { createProvider, type OAuthKeys, oauthKeysFromEnv } from "../src/oauth-provider.ts";
import { resourceFor } from "../src/oauth-resource.ts";

const LOOPBACK = new Set(["127.0.0.1", "localhost", "[::1]"]);
const DEV_SUB = "dev.fixture.simulator";
// The client of the test token: the same document address claude.ai uses (server/test/anmeldung.test.ts).
const DEV_CLIENT = "https://claude.ai/oauth/mcp-oauth-client-metadata";

function refuse(reason: string): never {
  console.error(`dev-fixture: ${reason}`);
  process.exit(1);
}

if (process.env.NODE_ENV === "production") refuse("NODE_ENV=production, abgebrochen");
const databaseUrl = process.env.DATABASE_URL;
if (databaseUrl === undefined || databaseUrl.trim() === "") refuse("DATABASE_URL fehlt");
const url = URL.parse(databaseUrl);
if (url === null || !["postgres:", "postgresql:"].includes(url.protocol)) refuse("DATABASE_URL ist keine Postgres-Adresse");
// Query parameters (host=, hostaddr=, …) override the host in pg: none are allowed.
if (url.search !== "" || databaseUrl.includes("?")) refuse("DATABASE_URL hat Parameter, abgebrochen");
if (!LOOPBACK.has(url.hostname)) refuse("DATABASE_URL zeigt nicht auf 127.0.0.1, localhost oder [::1], abgebrochen");
// The host pg will really use, parsed the way pg parses it.
const actualHost = parse(databaseUrl).host ?? "";
if (!LOOPBACK.has(actualHost) && actualHost !== "::1") refuse("DATABASE_URL zeigt nicht auf 127.0.0.1, localhost oder [::1], abgebrochen");

// A6 (#293): the token for /mcp needs the issuer's keys and the service's public address (the token's audience); both come from
// dev-up.sh, which generates the keys fresh. Refusals name only the variable.
const publicUrl = process.env.PUBLIC_URL;
if (publicUrl === undefined || publicUrl.trim() === "") refuse("PUBLIC_URL fehlt");
const publicParsed = URL.parse(publicUrl);
if (publicParsed === null || !["127.0.0.1", "localhost", "[::1]"].includes(publicParsed.hostname)) refuse("PUBLIC_URL zeigt nicht auf Loopback, abgebrochen");
let keys: OAuthKeys | undefined;
try {
  keys = oauthKeysFromEnv(process.env);
} catch (error) {
  refuse(`${(error as Error).message} ist ungültig`);
}
if (keys === undefined) refuse("OAUTH_COOKIE_KEYS und OAUTH_SIGNING_JWK fehlen");

const pool = new pg.Pool({ connectionString: databaseUrl, application_name: "restock-dev-fixture" });
try {
  const account = await findOrCreate(pool, DEV_SUB);
  const session = await createSession(pool, account);
  // The issuer is built like the service builds it (no HTTP server); the token is saved through its own model and store,
  // so the service's verifier (providerVerifier) finds it. Resource and scope are the only ones the issuer knows.
  const provider = createProvider({ publicUrl, pool, now: () => new Date(), fetch: globalThis.fetch, keys });
  const access = new provider.AccessToken({ accountId: account, clientId: DEV_CLIENT, aud: resourceFor(publicUrl).href, scope: "restock", gty: "authorization_code" });
  const mcpToken = await access.save();
  console.log(`SESSION_TOKEN=${session}`);
  console.log(`MCP_TOKEN=${mcpToken}`);
} catch {
  console.error("dev-fixture: Konto, Sitzung oder Zugriffs-Token konnte nicht angelegt werden (Datenbank migriert?)");
  process.exitCode = 1;
} finally {
  await pool.end();
}
