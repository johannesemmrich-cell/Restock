#!/bin/zsh
# Unit-Suite für das Workflow-Qualitätstor (qa_gate.test_command in .claude/openspec.yaml).
# Nimmt die Rechnersperren für schwere Läufe (belegt = warten), wählt das Restock-Testgerät
# des Macs (Restock-Validate-iMac auf dem iMac, sonst Restock-Validate, sonst das erste Restock-Validate-*)
# und fährt RestockTests.
set -u
LOCKS=(/tmp/heavy-build.lock /tmp/loose-ends-testlauf.lock)
TAKEN=()
cleanup() { for l in $TAKEN; do rm -rf "$l"; done }
trap cleanup EXIT INT TERM
for l in $LOCKS; do
  until mkdir "$l" 2>/dev/null; do sleep 20; done
  echo "restock-qa $$" > "$l/owner"; TAKEN+=("$l")
done
for name in "Restock-Validate-iMac " "Restock-Validate " "Restock-Validate-[^ ]* "; do
  UDID=$(xcrun simctl list devices available | grep -E "^ *${name}\(" | head -1 | grep -oE '[0-9A-F-]{36}')
  [ -n "$UDID" ] && break
done
[ -z "${UDID:-}" ] && { echo "Kein Restock-Testgerät (Restock-Validate[-iMac]) gefunden" >&2; exit 2; }
cd "$(dirname "$0")/.."
DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer} xcodebuild test \
  -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath build/dd-qa -only-testing:RestockTests
