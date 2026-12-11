#!/usr/bin/env bash
# Pflicht-Durchlauf #310-T9 (AC-9): Die App mit gesperrtem Konto wird vom echten Dienst mit 403 abgelehnt, bleibt angemeldet
# und kann das Konto löschen. Frischer server/scripts/dev-up.sh (Wegwerf-Datenbank); das Skript sperrt das Konto per psql wie
# der Betreiber, der Test läuft im Simulator über den Produktcode, danach belegt psql, dass kein Konto mehr da ist.
# Nur auf committetem Stand, außer mit ALLOW_DIRTY=1 (Lauf vor dem Commit): dann stehen die Git-Blob-Kennungen der geänderten
# Dateien im Protokoll und lassen sich nach dem Commit mit `git ls-tree -r HEAD` vergleichen.
# Nimmt die Rechnersperren; eigener Wegwerf-Simulator, am Ende gelöscht.
# Aufruf: scripts/run-claude-blocked-live.sh [Zielordner] [Simulator-Name]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/artifacts/feat-310-konto-sperre/durchlauf}"
SIM_NAME="${2:-Restock-Blocked-310}"
LOG="$OUT/lauf-protokoll.txt"
CODE=(SmartCart RestockTests Restock.xcodeproj server scripts/run-claude-blocked-live.sh)
if [ -n "$(git status --porcelain -- "${CODE[@]}")" ] && [ "${ALLOW_DIRTY:-}" != 1 ]; then
  echo "Abbruch: uncommittete Änderungen an App-, Test- oder Dienst-Code; Durchlauf nur auf committetem Stand." >&2
  exit 3
fi
export PATH="$PATH:/opt/homebrew/opt/postgresql@18/bin"
command -v psql >/dev/null || { echo "psql fehlt (brew install postgresql@18)" >&2; exit 2; }
LOCKS=(/tmp/heavy-build.lock /tmp/loose-ends-testlauf.lock)
TAKEN=()
SVC_PID=""
SVC_LOG=""
UDID=""
cleanup() {
  [ -n "$SVC_PID" ] && { kill -TERM "$SVC_PID" 2>/dev/null || true; wait "$SVC_PID" 2>/dev/null || true; }
  [ -n "$SVC_LOG" ] && rm -f "$SVC_LOG"
  [ -n "$UDID" ] && { xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true; xcrun simctl delete "$UDID" >/dev/null 2>&1 || true; }
  for l in "${TAKEN[@]:-}"; do [ -n "$l" ] && rm -rf "$l"; done
  return 0
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
for l in "${LOCKS[@]}"; do
  until mkdir "$l" 2>/dev/null; do sleep 20; done
  TAKEN+=("$l"); echo "restock-blocked-live $$" > "$l/owner"
done
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
UDID="$(xcrun simctl create "$SIM_NAME" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro \
  "$(xcrun simctl list runtimes available | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9]+-[0-9]+$' | tail -1)")"
mkdir -p "$OUT"
HEAD_SHA="$(git rev-parse HEAD)"
DD=build/dd-claude-blocked
{
  echo "== Durchlauf #310-T9 $(date '+%Y-%m-%d %H:%M:%S %Z') HEAD $HEAD_SHA"
  if [ -z "$(git status --porcelain -- "${CODE[@]}")" ]; then
    echo "App-, Test-, Dienst-Code sauber committet"
  else
    echo "Vor dem Commit (ALLOW_DIRTY=1), geänderte Dateien mit Blob-Kennung:"
    { git diff --name-only HEAD -- "${CODE[@]}"; git ls-files -o --exclude-standard -- "${CODE[@]}"; } | sort -u \
      | while read -r f; do [ -f "$f" ] && echo "  $(git hash-object "$f") $f" || echo "  gelöscht $f"; done
  fi
  echo "Simulator $SIM_NAME ($UDID), Wegwerf"
} > "$LOG"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcodebuild build-for-testing -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath "$DD" 2>&1 | grep -E "error:|TEST BUILD (SUCCEEDED|FAILED)" | tee -a "$LOG"

SVC_LOG="$(mktemp)"
server/scripts/dev-up.sh >"$SVC_LOG" 2>&1 &
SVC_PID=$!
STATE=""
for _ in $(seq 1 120); do
  STATE="$(grep -m1 '^STATE=' "$SVC_LOG" | cut -d= -f2- || true)"
  [ -n "$STATE" ] && [ -f "$STATE" ] && break
  kill -0 "$SVC_PID" 2>/dev/null || { cat "$SVC_LOG" >&2; exit 1; }
  sleep 0.5
done
[ -n "$STATE" ] && [ -f "$STATE" ] || { echo "dev-up lieferte keinen Stand" >&2; cat "$SVC_LOG" >&2; exit 1; }
DB="$(grep '^DATABASE_URL=' "$STATE" | cut -d= -f2-)"
sql() { psql "$DB" -v ON_ERROR_STOP=1 -qtA -c "$1"; }
# Konten/gesperrte Konten/Sitzungen in der ganzen Wegwerf-Datenbank
counts() { sql "SELECT (SELECT count(*) FROM accounts) || '/' || (SELECT count(*) FROM accounts WHERE blocked_at IS NOT NULL) || '/' || (SELECT count(*) FROM sessions)"; }

sql "UPDATE accounts SET blocked_at = now() WHERE apple_sub = 'dev.fixture.simulator'"
before="$(counts)"
echo "vorher (Konten/gesperrt/Sitzungen): $before" >> "$LOG"
TEST_OUT="$(dirname "$STATE")/xcodebuild.log"
set +e
TEST_RUNNER_RESTOCK_CLAUDE_LIVE_STATE="$STATE" TEST_RUNNER_RESTOCK_CLAUDE_LIVE_CASE=blocked \
xcodebuild test-without-building -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath "$DD" \
  -only-testing:RestockTests/AccountLiveServiceTests/testIssue310T9_BlockedAccountStaysSignedInAndCanBeDeleted >"$TEST_OUT" 2>&1
rc=$?
grep -E "Executed [0-9]+ test|Test Case|skipped|error:|failed|TEST EXECUTE" "$TEST_OUT" | sort -u >> "$LOG"
set -e
after="$(counts)"
echo "nachher (Konten/gesperrt/Sitzungen): $after" >> "$LOG"
FAILED=0
# Genau ein Test, kein Fehlschlag; „with 1 test skipped“ und „Executed 0 tests“ passen nicht auf das Muster.
if [ "$rc" -ne 0 ] || [ "$before" != 1/1/1 ] || [ "$after" != 0/0/0 ] \
     || ! grep -qE "Executed 1 test, with 0 failures" "$TEST_OUT" || grep -qE "Executed 0 tests|tests? skipped" "$TEST_OUT"; then
  echo "FEHLSCHLAG (xcodebuild $rc, erwartet vorher 1/1/1, nachher 0/0/0, genau 1 Test ohne Fehlschlag und ohne Überspringen)" >> "$LOG"; FAILED=1
else
  echo "OK: 403 für die App, Konto blieb angemeldet, „Konto löschen“ gelang, Datenbank ohne Konto" >> "$LOG"
fi
echo "== Ende $(date '+%Y-%m-%d %H:%M:%S %Z') FAILED=$FAILED" >> "$LOG"
echo "BLOCKED_HEAD=$HEAD_SHA FAILED=$FAILED LOG=$LOG"
exit "$FAILED"
