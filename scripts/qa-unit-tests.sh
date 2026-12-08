#!/usr/bin/env bash
# Unit-Suite für das Workflow-Qualitätstor (qa_gate.test_command in .claude/openspec.yaml).
# macOS: nimmt die Rechnersperren für schwere Läufe (belegt = warten), wählt das Restock-Testgerät
# des Macs (Restock-Validate-iMac auf dem iMac, sonst Restock-Validate, sonst das erste Restock-Validate-*)
# und fährt RestockTests.
# Linux (Server, kein Xcode): fährt die Python-Strukturtests aus dem CI-Schritt „Strukturtests (Python)“
# (Liste wird aus .github/workflows/ci.yml gelesen, nicht doppelt gepflegt) und, wenn dieser Zweig
# server/ oder contracts/ ändert, die Dienst-Tests per server/scripts/test-docker.sh.
set -u
cd "$(dirname "$0")/.."

if [ "$(uname -s)" = "Linux" ]; then
  python3 -I -c "import yaml" || { echo "PyYAML fehlt (python3-yaml installieren)" >&2; exit 2; }
  echo "== scripts/build-price-catalog.py --check"
  python3 -I scripts/build-price-catalog.py --check || exit 1
  TESTS=$(python3 -I -c '
import re, sys
text = open(".github/workflows/ci.yml", encoding="utf-8").read()
m = re.search(r"- name: Strukturtests \(Python\)\n(.*?)\n      - name:", text, re.S)
if not m:
    sys.exit("Schritt Strukturtests (Python) in ci.yml nicht gefunden")
loop = re.search(r"for t in (.*?); do", m.group(1), re.S)
if not loop:
    sys.exit("for-Schleife im Schritt Strukturtests (Python) nicht gefunden")
tests = re.findall(r"scripts/test_\w+\.py", loop.group(1))
if not tests:
    sys.exit("keine Strukturtests in ci.yml gefunden")
print("\n".join(tests))
') || exit 1
  for t in $TESTS; do
    echo "== $t"; python3 -I "$t" || exit 1
  done
  BASE=$(git merge-base origin/main HEAD 2>/dev/null || echo origin/main)
  if ! git diff --quiet "$BASE" -- server contracts; then
    echo "== server/scripts/test-docker.sh (server/ oder contracts/ geändert)"
    server/scripts/test-docker.sh || exit 1
  fi
  echo "Linux: nur Python-Strukturtests (und ggf. Dienst-Tests) gelaufen; die Swift-Unit-Tests laufen in der CI bzw. auf dem Mac."
  exit 0
fi

LOCKS=(/tmp/heavy-build.lock /tmp/loose-ends-testlauf.lock)
TAKEN=()
cleanup() { for l in ${TAKEN[@]+"${TAKEN[@]}"}; do rm -rf "$l"; done; }
trap cleanup EXIT INT TERM
for l in "${LOCKS[@]}"; do
  until mkdir "$l" 2>/dev/null; do sleep 20; done
  echo "restock-qa $$" > "$l/owner"; TAKEN+=("$l")
done
for name in "Restock-Validate-iMac " "Restock-Validate " "Restock-Validate-[^ ]* "; do
  UDID=$(xcrun simctl list devices available | grep -E "^ *${name}\(" | head -1 | grep -oE '[0-9A-F-]{36}')
  [ -n "$UDID" ] && break
done
[ -z "${UDID:-}" ] && { echo "Kein Restock-Testgerät (Restock-Validate[-iMac]) gefunden" >&2; exit 2; }
DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer} xcodebuild test \
  -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath build/dd-qa -only-testing:RestockTests
