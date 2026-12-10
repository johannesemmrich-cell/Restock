#!/usr/bin/env bash
# Pflicht-Durchlauf #342 (F342-T6, AC-6): nach „Konto löschen“ bzw. 401 und neuer Anmeldung im selben Lauf geht die
# unveränderte Abschrift an den Dienst. Je Fall (delete, unauthorized) ein frischer server/scripts/dev-up.sh (Wegwerf-
# Datenbank); vor dem Test legt das Skript ein zweites Konto mit Sitzung an (Ersatz für die Apple-Anmeldung, die im
# Simulator nicht geht), danach prüft es per Datenbank, dass die Abschrift beim zweiten Konto liegt.
# Seit #347 (F347-T14) prüft derselbe Test dabei die lokale Liste „von Claude angelegt“ im Ledger der App-Gruppe.
# Nur auf committetem Stand; nimmt die Rechnersperren; eigener Wegwerf-Simulator, am Ende gelöscht.
# Aufruf: scripts/run-claude-resignin-live.sh [Zielordner] [Simulator-Name]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/artifacts/fix-342-neu-anmelden-sendet/durchlauf}"
SIM_NAME="${2:-Restock-Resignin-342}"
LOG="$OUT/lauf-protokoll.txt"
if [ -n "$(git status --porcelain -- SmartCart RestockTests Restock.xcodeproj server scripts/run-claude-resignin-live.sh)" ]; then
  echo "Abbruch: uncommittete Änderungen an App-, Test- oder Dienst-Code; Durchlauf nur auf committetem Stand." >&2
  exit 3
fi
command -v psql >/dev/null || { echo "psql fehlt (brew install postgresql@18)" >&2; exit 2; }
HEAD_SHA="$(git rev-parse HEAD)"
LOCKS=(/tmp/heavy-build.lock /tmp/loose-ends-testlauf.lock)
TAKEN=()
SVC_PID=""
SVC_LOG=""
UDID=""
cleanup() {
  [ -n "$SVC_PID" ] && { kill -TERM "$SVC_PID" 2>/dev/null || true; wait "$SVC_PID" 2>/dev/null || true; }
  [ -n "$UDID" ] && { xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true; xcrun simctl delete "$UDID" >/dev/null 2>&1 || true; }
  for l in "${TAKEN[@]:-}"; do [ -n "$l" ] && rm -rf "$l"; done
}
trap cleanup EXIT INT TERM
for l in "${LOCKS[@]}"; do
  until mkdir "$l" 2>/dev/null; do sleep 20; done
  echo "restock-resignin-live $$" > "$l/owner"; TAKEN+=("$l")
done
UDID="$(xcrun simctl create "$SIM_NAME" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro \
  "$(xcrun simctl list runtimes available | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9]+-[0-9]+$' | tail -1)")"
mkdir -p "$OUT"
DD=build/dd-claude-resignin
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
{
  echo "== Durchlauf #342 $(date '+%Y-%m-%d %H:%M:%S %Z') HEAD $HEAD_SHA (App-, Test-, Dienst-Code sauber committet)"
  echo "Simulator $SIM_NAME ($UDID), Wegwerf"
} > "$LOG"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcodebuild build-for-testing -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath "$DD" 2>&1 | grep -E "error:|TEST BUILD (SUCCEEDED|FAILED)" | tee -a "$LOG"

start_service() {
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
}

stop_service() {
  kill -TERM "$SVC_PID" 2>/dev/null || true
  wait "$SVC_PID" 2>/dev/null || true
  SVC_PID=""
  rm -f "$SVC_LOG"
}

sql() { psql "$DB" -v ON_ERROR_STOP=1 -qtA -c "$1"; }
# Abschriften je Testkonto: <apple_sub>=<Konto vorhanden>/<Abschriften>/<Artikel in der Abschrift>
counts() {
  local sub
  for sub in dev.fixture.simulator dev.resignin.second; do
    printf '%s=%s/%s/%s ' "$sub" \
      "$(sql "SELECT count(*) FROM accounts WHERE apple_sub = '$sub'")" \
      "$(sql "SELECT count(*) FROM transcripts t JOIN accounts a ON a.id = t.account_id WHERE a.apple_sub = '$sub'")" \
      "$(sql "SELECT coalesce(max(jsonb_array_length(t.doc->'items')), 0) FROM transcripts t JOIN accounts a ON a.id = t.account_id WHERE a.apple_sub = '$sub'")"
  done
}

FAILED=0
for flow in delete unauthorized; do
  start_service
  echo "--- Fall $flow $(date '+%H:%M:%S')" >> "$LOG"
  # Zweites Konto mit Sitzung: 32 Zufallsbytes als base64url, gespeichert nur der SHA-256 (wie createSession).
  second="$(openssl rand 32 | base64 | tr '+/' '-_' | tr -d '=\n')"
  hash="$(printf '%s' "$second" | shasum -a 256 | cut -d' ' -f1)"
  sql "WITH a AS (INSERT INTO accounts (apple_sub) VALUES ('dev.resignin.second') RETURNING id)
       INSERT INTO sessions (token_hash, account_id) SELECT decode('$hash', 'hex'), id FROM a" >/dev/null
  live_state="$(dirname "$STATE")/resignin-state"
  ( umask 077; { grep -E '^(SERVICE_URL|SESSION_TOKEN)=' "$STATE"; echo "SECOND_SESSION_TOKEN=$second"; } > "$live_state" )
  echo "vorher: $(counts)" >> "$LOG"
  set +e
  TEST_RUNNER_RESTOCK_CLAUDE_RESIGNIN_STATE="$live_state" TEST_RUNNER_RESTOCK_CLAUDE_RESIGNIN_CASE="$flow" \
  xcodebuild test-without-building -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
    -derivedDataPath "$DD" \
    -only-testing:RestockTests/TranscriptResignInLiveTests 2>&1 \
    | grep -E "F347-T14|Executed [0-9]+ test|skipped|error:|failed|TEST EXECUTE" | sort -u >> "$LOG"
  rc=${PIPESTATUS[0]}
  set -e
  after="$(counts)"
  echo "nachher: $after" >> "$LOG"
  expected_first="1/1/2"; [ "$flow" = delete ] && expected_first="0/0/0"
  if [ "$rc" -ne 0 ] || ! grep -q "dev.fixture.simulator=$expected_first " <<< "$after" \
       || ! grep -q "dev.resignin.second=1/1/2 " <<< "$after"; then
    echo "FEHLSCHLAG $flow (xcodebuild $rc, erwartet erstes Konto $expected_first, zweites 1/1/2)" >> "$LOG"; FAILED=1
  else
    echo "OK $flow: Abschrift liegt nach neuer Anmeldung beim zweiten Konto, Liste unverändert (2 Artikel)" >> "$LOG"
  fi
  stop_service
done
echo "== Ende $(date '+%Y-%m-%d %H:%M:%S %Z') FAILED=$FAILED" >> "$LOG"
echo "RESIGNIN_HEAD=$HEAD_SHA FAILED=$FAILED LOG=$LOG"
exit "$FAILED"
