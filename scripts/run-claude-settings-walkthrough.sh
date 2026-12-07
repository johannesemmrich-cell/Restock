#!/usr/bin/env bash
# Durchlauf Einstellungsabschnitt Claude (#290, AC-13, Test T16) gegen den Testmodus des Dienstes.
# Baut einmal (build-for-testing) aus dem COMMITTETEN Stand und fährt je Fall einen frischen
# server/scripts/dev-up.sh (Wegwerf-Datenbank, eine Sitzung), prüft /app/ping vor und nach dem Test
# und legt die Aufnahmen des echten Laufs (XCTAttachment + SHOTS-Ordner) unter <Zielordner> ab.
# Bricht ab, wenn App-, Test- oder Dienst-Code uncommittet ist: der Beleg muss zum Commit passen.
# Aufruf: scripts/run-claude-settings-walkthrough.sh [Zielordner] [Simulator-Name]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/artifacts/feat-290-claude-einstellungen/durchlauf}"
SIM_NAME="${2:-Restock-Validate-272}"
LOG="$OUT/lauf-protokoll.txt"

if [ -n "$(git status --porcelain -- SmartCart RestockUITests Restock.xcodeproj server)" ]; then
  echo "Abbruch: uncommittete Änderungen an App-, Test- oder Dienst-Code; Durchlauf nur auf committetem Stand." >&2
  git status --porcelain -- SmartCart RestockUITests Restock.xcodeproj server >&2
  exit 3
fi
HEAD_SHA="$(git rev-parse HEAD)"
UDID="$(xcrun simctl list devices available | grep -E "^ *${SIM_NAME} \(" | head -1 | grep -oE '[0-9A-F-]{36}')"
[ -n "$UDID" ] || { echo "Simulator $SIM_NAME fehlt" >&2; exit 2; }

LOCKS=(/tmp/heavy-build.lock /tmp/loose-ends-testlauf.lock)
TAKEN=()
SVC_PID=""
SVC_LOG=""
cleanup() {
  [ -n "$SVC_PID" ] && { kill -TERM "$SVC_PID" 2>/dev/null || true; wait "$SVC_PID" 2>/dev/null || true; }
  xcrun simctl ui "$UDID" appearance light >/dev/null 2>&1 || true
  for l in "${TAKEN[@]:-}"; do [ -n "$l" ] && rm -rf "$l"; done
}
trap cleanup EXIT INT TERM
for l in "${LOCKS[@]}"; do
  until mkdir "$l" 2>/dev/null; do sleep 20; done
  echo "restock-claude-walkthrough $$" > "$l/owner"; TAKEN+=("$l")
done

mkdir -p "$OUT"
rm -f "$OUT"/*.png
DD=build/dd-claude-walkthrough
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
{
  echo "== Durchlauf #290 $(date '+%Y-%m-%d %H:%M:%S %Z') HEAD $HEAD_SHA (App-, Test-, Dienst-Code sauber committet)"
  echo "Simulator $SIM_NAME ($UDID)"
} > "$LOG"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcodebuild build-for-testing -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath "$DD" 2>&1 | grep -E "error:|TEST BUILD (SUCCEEDED|FAILED)" | tee -a "$LOG"

ping_status() { curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $1" "$2/app/ping" || true; }

start_service() {
  SVC_LOG="$(mktemp)"
  server/scripts/dev-up.sh >"$SVC_LOG" 2>&1 &
  SVC_PID=$!
  local state=""
  for _ in $(seq 1 120); do
    state="$(grep -m1 '^STATE=' "$SVC_LOG" | cut -d= -f2- || true)"
    [ -n "$state" ] && [ -f "$state" ] && break
    kill -0 "$SVC_PID" 2>/dev/null || { cat "$SVC_LOG" >&2; exit 1; }
    sleep 0.5
  done
  [ -n "$state" ] || { echo "dev-up lieferte keinen Stand" >&2; cat "$SVC_LOG" >&2; exit 1; }
  grep -E '^Selbstprüfung' "$SVC_LOG" >> "$LOG"
  SERVICE_URL="$(grep '^SERVICE_URL=' "$state" | cut -d= -f2-)"
  TOKEN="$(grep '^SESSION_TOKEN=' "$state" | cut -d= -f2-)"
}

stop_service() {
  kill -TERM "$SVC_PID" 2>/dev/null || true
  wait "$SVC_PID" 2>/dev/null || true
  SVC_PID=""
  rm -f "$SVC_LOG"
}

# Name:Fall:Erscheinungsbild:größte Schrift:englisch:Abbildung Aufnahme→Datei
CASES=(
  "a-fehler-hell:error:light:0:0:error=a-fehler-hell"
  "a-fehler-dunkel:error:dark:0:0:error=a-fehler-dunkel"
  "b-verbunden-hell:connected:light:0:0:connected=b-verbunden-hell"
  "b-verbunden-dunkel:connected:dark:0:0:connected=b-verbunden-dunkel"
  "b-verbunden-groesste-schrift-hell:connected:light:1:0:connected=b-verbunden-groesste-schrift-hell"
  "b-verbunden-englisch-hell:connected:light:0:1:connected=b-verbunden-englisch-hell"
  "c-abmelden-hell:logout:light:0:0:logout-before=c-abmelden-vorher-hell,logout-after=c-abmelden-nachher-hell"
  "c-abmelden-dunkel:logout:dark:0:0:logout-before=c-abmelden-vorher-dunkel,logout-after=c-abmelden-nachher-dunkel"
  "d-loeschen-hell:delete:light:0:0:delete-dialog=d-loeschen-rueckfrage-hell,delete-after=d-loeschen-nachher-hell"
  "d-loeschen-dunkel:delete:dark:0:0:delete-dialog=d-loeschen-rueckfrage-dunkel,delete-after=d-loeschen-nachher-dunkel"
)

FAILED=0
for entry in "${CASES[@]}"; do
  IFS=: read -r name walk appearance xxxl en mapping <<< "$entry"
  shots="$(mktemp -d)"
  xcrun simctl ui "$UDID" appearance "$appearance"
  start_service
  echo "--- $name ($walk, $appearance, xxxl=$xxxl, en=$en) $(date '+%H:%M:%S')" >> "$LOG"
  if [ "$walk" = error ]; then
    echo "POST /auth/apple: $(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{}' "$SERVICE_URL/auth/apple")" >> "$LOG"
  fi
  echo "ping vor Test: $(ping_status "$TOKEN" "$SERVICE_URL")" >> "$LOG"
  set +e
  TEST_RUNNER_RESTOCK_CLAUDE_UI_SERVICE="$SERVICE_URL" TEST_RUNNER_RESTOCK_CLAUDE_UI_TOKEN="$TOKEN" \
  TEST_RUNNER_RESTOCK_CLAUDE_UI_CASE="$walk" TEST_RUNNER_RESTOCK_CLAUDE_UI_SHOTS="$shots" \
  TEST_RUNNER_RESTOCK_CLAUDE_UI_XXXL="$xxxl" TEST_RUNNER_RESTOCK_CLAUDE_UI_EN="$en" \
  xcodebuild test-without-building -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
    -derivedDataPath "$DD" \
    -only-testing:RestockUITests/ClaudeSettingsUITests/testWalkthroughAgainstLocalService 2>&1 \
    | grep -E "Executed [0-9]+ test|skipped|error:|failed" | sort -u >> "$LOG"
  rc=${PIPESTATUS[0]}
  set -e
  echo "ping nach Test: $(ping_status "$TOKEN" "$SERVICE_URL")" >> "$LOG"
  stop_service
  [ "$rc" -eq 0 ] || { echo "FEHLSCHLAG $name (xcodebuild $rc)" >> "$LOG"; FAILED=1; }
  IFS=, read -r -a pairs <<< "$mapping"
  for pair in "${pairs[@]}"; do
    src="$shots/claude-${pair%%=*}.png"
    if [ -f "$src" ]; then cp "$src" "$OUT/${pair#*=}.png"; else echo "Bild fehlt: ${pair%%=*}" >> "$LOG"; FAILED=1; fi
  done
  rm -rf "$shots"
done
echo "== Ende $(date '+%Y-%m-%d %H:%M:%S %Z') FAILED=$FAILED" >> "$LOG"
echo "WALKTHROUGH_HEAD=$HEAD_SHA FAILED=$FAILED LOG=$LOG"
exit "$FAILED"
