// Testmodus für Simulator-Durchläufe auf dem Mac (Muster: loose-ends server/scripts/local-fixture.ts @ df675ef): legt ein Konto
// und eine Sitzung direkt in der lokalen Wegwerf-Datenbank an, ohne Apple-Anmeldung, und gibt die Sitzung als SESSION_TOKEN=… aus.
// Nur für dev-up.sh; liegt nicht im Image. Verweigert jede Datenbank außerhalb von Loopback und NODE_ENV=production,
// und nennt dabei nie Adresse oder Passwort.
import pg from "pg";
import { parse } from "pg-connection-string";
import { createSession, findOrCreate } from "../src/accounts.ts";

const LOOPBACK = new Set(["127.0.0.1", "localhost", "[::1]"]);
const DEV_SUB = "dev.fixture.simulator";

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

const pool = new pg.Pool({ connectionString: databaseUrl, application_name: "restock-dev-fixture" });
try {
  const account = await findOrCreate(pool, DEV_SUB);
  const token = await createSession(pool, account);
  console.log(`SESSION_TOKEN=${token}`);
} catch {
  console.error("dev-fixture: Konto oder Sitzung konnte nicht angelegt werden (Datenbank migriert?)");
  process.exitCode = 1;
} finally {
  await pool.end();
}
