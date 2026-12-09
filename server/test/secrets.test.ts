// T8 (AC-8, AC-12): Das Repo ist öffentlich. Dieser Test sucht in allen getrackten (und noch nicht eingecheckten, nicht ignorierten)
// Dateien nach Schlüsseln und Passwörtern. Die Muster sind aus Fragmenten zusammengesetzt, damit der Test sich nicht selbst trifft.
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync, statSync } from "node:fs";
import { basename, extname, join } from "node:path";

const repoRoot = join(import.meta.dirname, "../..");

type Pattern = { name: string; hit: (text: string) => boolean; scope?: (path: string) => boolean; positive: string; positives?: string[]; negatives: string[] };

const re = (...parts: string[]) => new RegExp(parts.join(""));
const matches = (expression: RegExp) => (text: string) => expression.test(text);

const configFile = (path: string) => [".sh", ".yml", ".yaml"].includes(extname(path)) || basename(path).startsWith("." + "env");
const loopback = new Set(["127.0.0.1", "localhost", "[::1]"]);

const patterns: Pattern[] = [
  {
    name: "privater PEM-Block",
    hit: matches(re("-----BEGIN [A-Z ]*", "PRIV", "ATE KEY-----")),
    positive: "-----BEGIN " + "PRIV" + "ATE KEY-----\nMIIE",
    negatives: ["-----BEGIN PGP PUBLIC KEY BLOCK-----", "-----BEGIN PUBLIC KEY-----"],
  },
  {
    name: "AWS-Zugangskennung",
    hit: matches(re("\\bAK", "IA[0-9A-Z]{16}\\b")),
    positive: "id = AK" + "IAABCDEFGHIJKLMNOP",
    negatives: ["xxAK" + "IAABCDEFGHIJKLMNOPyy", "AK" + "IA"],
  },
  {
    name: "GitHub-Token",
    hit: (text) => re("gh", "p_[A-Za-z0-9]{36}").test(text) || re("github", "_pat_[A-Za-z0-9_]{22,}").test(text),
    positive: "gh" + "p_" + "a".repeat(36),
    negatives: ["gh" + "p_kurz", "github" + "_pat"],
  },
  {
    name: "Anthropic-Schlüssel",
    hit: matches(re("sk", "-ant-[A-Za-z0-9_-]{20,}")),
    positive: "sk" + "-ant-" + "a".repeat(30),
    negatives: ["sk" + "-ant-kurz", "task-ant-lang"],
  },
  {
    name: "Slack-Token",
    hit: matches(re("xox", "[bp]-[0-9A-Za-z-]{10,}")),
    positive: "xox" + "b-" + "1234567890-abcdef",
    negatives: ["xox" + "b-kurz", "xoxo-1234567890-abcdef"],
  },
  {
    name: "JWK mit privatem Anteil",
    hit: matches(re('"', "d", '"\\s*:\\s*"[A-Za-z0-9_-]{40,}"')),
    positive: '{"kty":"EC","d":"' + "a".repeat(43) + '"}',
    negatives: ['{"kty":"EC","x":"' + "a".repeat(43) + '"}', '{"d":"kurz"}'],
  },
  {
    name: "JWT",
    hit: matches(re("eyJ[A-Za-z0-9_-]{10,}\\.eyJ[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}")),
    positive: "ey" + "J" + "a".repeat(12) + ".ey" + "J" + "b".repeat(12) + "." + "c".repeat(12),
    negatives: ["ey" + "J" + "a".repeat(12), "eyJ.eyJ.x"],
  },
  {
    name: "Postgres-Adresse mit Passwort",
    hit: (text) => {
      for (const match of text.matchAll(/postgres(?:ql)?:\/\/[^:/\s@'"]+:([^@\s/'"]+)@([^\s/:?'"]+)/g)) {
        const host = match[2];
        // Platzhalter wie <db-password> oder geschwärzt *** (Belege aus #296, Issue #341) sind kein Geheimnis.
        if (loopback.has(host) || host.startsWith("$") || /^(<[^<>]+>|\*+)$/.test(match[1])) continue;
        return true;
      }
      return false;
    },
    positive: "postgres" + "://admin:s3cret@db.example.com:5432/app",
    negatives: ["postgres://postgres:postgres@127.0.0.1:5432/postgres", "postgres://postgres:postgres@localhost/x", "postgres://postgres:postgres@$db:5432/postgres", "postgres://postgres@127.0.0.1/x", "postgres://restock:<db-password>@db:5432/restock", "postgres://restock:***@db:5432/restock"],
  },
  {
    name: "langer Wert hinter SECRET/TOKEN/PASSWORD/KEY",
    scope: configFile,
    // Ausnahme: der Name eines UserDefaults-Schlüssels (kein Geheimnis), nur dieser eine Wert.
    // Removed only as a whole value: in quotes, or bare up to whitespace or the end of the line.
    hit: (text) => matches(re("(?:SECRET|TOKEN|PASS", "WORD|KEY)[A-Z_]*\\s*[=:]\\s*[\"']?[A-Za-z0-9+_=-]{24,}[\"']?"))(
      text.replace(/(=\s*)(?:"pendingShareExtensionReceipt"|'pendingShareExtensionReceipt'|pendingShareExtensionReceipt(?=\s|$))/gm, "$1"),
    ),
    positive: "API_" + "TOKEN=" + "a".repeat(32),
    positives: ["PASS" + "WORD=pendingShareExtensionReceipt" + "Abc123XYZ", "PASS" + "WORD=\"pendingShareExtensionReceipt" + "Abc123XYZ\"", "PASS" + "WORD=pendingShareExtensionReceipt" + "_" + "a".repeat(10)],
    negatives: ["PAYLOAD_" + "KEY=pendingShareExtensionReceipt", "PAYLOAD_" + "KEY='pendingShareExtensionReceipt'\n", "PAYLOAD_" + "KEY=\"pendingShareExtensionReceipt\"", "API_" + "TOKEN=${API_TOKEN}", "API_" + "TOKEN=kurz", "ASC_KEY_" + "PATH=/home/x/AuthKey.p8", "secret: ${{ secrets.X }}"],
  },
];

const forbiddenFile = (path: string) =>
  [".p8", ".p12", ".pem", ".key"].includes(extname(path).toLowerCase()) ||
  (basename(path).startsWith("." + "env") && basename(path) !== "." + "env.example");

function fileList(): string[] {
  const fromHost = process.env.REPO_FILE_LIST;
  const raw = fromHost
    ? readFileSync(fromHost, "utf8")
    : execFileSync("git", ["ls-files", "-z", "--cached", "--others", "--exclude-standard"], { cwd: repoRoot, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  return raw.split("\0").filter((path) => path !== "");
}

function textOf(path: string): string | null {
  const full = join(repoRoot, path);
  try {
    const stat = statSync(full);
    if (!stat.isFile() || stat.size > 2_000_000) return null;
    const buffer = readFileSync(full);
    return buffer.includes(0) ? null : buffer.toString("utf8");
  } catch {
    return null;
  }
}

test("T8/AC-8: jedes Muster schlägt bei seinem künstlichen Beispiel an und nicht bei den Gegenbeispielen", () => {
  for (const pattern of patterns) {
    assert.equal(pattern.hit(pattern.positive), true, `${pattern.name}: Positivfall`);
    for (const positive of pattern.positives ?? []) assert.equal(pattern.hit(positive), true, `${pattern.name}: Positivfall ${positive}`);
    for (const negative of pattern.negatives) assert.equal(pattern.hit(negative), false, `${pattern.name}: Negativfall ${negative}`);
  }
});

test("T8/AC-8: verbotene Dateiarten werden erkannt, der öffentliche PGP-Block bleibt erlaubt", () => {
  for (const path of ["AuthKey_X.p8", "a/b.pem", "c.key", "d.p12", "." + "env", "server/." + "env.local"]) assert.equal(forbiddenFile(path), true, path);
  for (const path of [".github/crash-recipient.asc", "." + "env.example", "server/src/main.ts"]) assert.equal(forbiddenFile(path), false, path);
});

test("T8/AC-8: im Repo liegen keine Schlüssel, Passwörter oder verbotene Dateien", () => {
  const files = fileList();
  assert.ok(files.length > 100, `Dateiliste zu kurz: ${files.length}`);
  const findings: string[] = [];
  for (const path of files) {
    if (forbiddenFile(path)) findings.push(`${path}: verbotene Dateiart`);
    const text = textOf(path);
    if (text === null) continue;
    for (const pattern of patterns) {
      if (pattern.scope !== undefined && !pattern.scope(path)) continue;
      if (pattern.hit(text)) findings.push(`${path}: ${pattern.name}`);
    }
  }
  assert.deepEqual(findings, []);
});
