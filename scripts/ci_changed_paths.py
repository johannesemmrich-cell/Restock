#!/usr/bin/env python3
"""Pfadprüfung der CI (Issue #114): Braucht eine Änderung die macOS-Jobs?

Liest geänderte Pfade (einer je Zeile, relativ zum Repo) von stdin und gibt
`true` aus, wenn mindestens ein Pfad die macOS-Jobs (Unit-, Release-, UI-Tests,
Teilen-Erweiterung) betreffen kann, sonst `false`.

Grundsatz: Im Zweifel `true`. Nur Pfade, die nachweislich kein macOS-Job liest,
zählen als übersprungbar. Eine leere Liste ergibt `true` (Diff nicht ermittelbar).

Übersprungbar:
- `docs/**` außer `docs/appstore/**` und `docs/cloudkit/**` (beide lesen
  Swift-Unit-Tests: PaywallLegalLinksTests, PrivacyManifestTests,
  MirroredSchemaSnapshotTests, SharedStoreSchemaTests, CommunityPriceTests)
- Markdown-Dateien im Repo-Wurzelverzeichnis (CLAUDE.md, BACKLOG.md, …)
- `server/**` (Dienst aus Epic #279, eigener Linux-Ablauf #281)
- `.github/**` außer `.github/workflows/ci.yml` (die Strukturtests in Python
  laufen weiter bei jedem Lauf, auch ohne macOS)
- `scripts/test_*.py` und `scripts/asc_*.py` (nur von den Python-Strukturtests
  gelesen, die immer laufen)
- genau `.dockerignore` im Wurzelverzeichnis (liest nur der Docker-Bau des
  Dienstes, #318)
- `.claude/**` (Werkzeug der Claude-Sitzungen, kein Xcode-Ziel, kein Schritt der
  macOS-Jobs, kein Swift-Test liest es, #318)

Nicht übersprungbar: `contracts/**`, weil RestockTests/ClaudeTranscriptTests den
Vertrag unter `contracts/claude/` liest (Lücke aus v1.2, #318).
Ebenso nie übersprungbar: jede Datei mit Endung `.strings` oder `.xcstrings`
(Groß/Klein egal), auch unter `docs/`, `server/` oder `.claude/`, weil
RestockTests/PrivacyManifestTests (testStringsFilesContainNoSwiftEscapes) das
ganze Repo samt versteckter Ordner nach `*.strings` durchsucht (#318). Der Wächter in
scripts/test_ci_path_filter.py prüft, dass kein Pfad, den Swift-Code liest, hier
übersprungbar ist und dass die macOS-Jobs `.dockerignore` und `.claude/` nicht
lesen.
"""
import sys

KEEP_DOC_PREFIXES = ("docs/appstore/", "docs/cloudkit/")
SKIP_PREFIXES = ("server/",)
SKIP_EXACT = (".dockerignore",)
SKIP_DIR = ".claude/"


def is_skippable(path: str) -> bool:
    p = path.strip()
    if not p or p.startswith("/") or ".." in p.split("/"):
        return False
    if any(part.lower().endswith((".strings", ".xcstrings")) for part in p.split("/")):
        return False
    if p.startswith("docs/"):
        return not p.startswith(KEEP_DOC_PREFIXES)
    if "/" not in p and p.lower().endswith(".md"):
        return True
    if p in SKIP_EXACT:
        return True
    if p.startswith(SKIP_DIR) and len(p) > len(SKIP_DIR):
        return True
    if p.startswith(SKIP_PREFIXES):
        return True
    if p.startswith(".github/"):
        return p != ".github/workflows/ci.yml"
    if p.startswith("scripts/") and p.count("/") == 1:
        name = p[len("scripts/"):]
        return name.endswith(".py") and name.startswith(("test_", "asc_"))
    return False


def needs_macos(paths) -> bool:
    paths = [p.strip() for p in paths if p.strip()]
    if not paths:
        return True
    return not all(is_skippable(p) for p in paths)


if __name__ == "__main__":
    print("true" if needs_macos(sys.stdin.read().splitlines()) else "false")
