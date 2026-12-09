#!/usr/bin/env bash
# Durchlauf Gerät melden und Weckruf (#295, AC-5/AC-6, A8-T30 bis A8-T32) gegen den Testmodus des Dienstes.
# Wegwerf-Simulator (nie Hennings Abnahme-Simulator), Build aus dem COMMITTETEN Stand, server/scripts/dev-up.sh mit
# Wegwerf-Datenbank. Je Erscheinungsbild (hell, dunkel): App mit Debug-Dienst, Debug-Sitzung und
# -claudeDebugWakeAfterSeconds starten, Gerätezeile lesen, App per Einstellungen-App in den Hintergrund schicken,
# per echtem MCP-Aufruf add_items einen Auftrag ablegen, abwarten, bis der Weckruf ihn abholt und ausführt (Ergebnis done,
# Protokoll „wake-up ended: woken“, App dabei im Hintergrund), dann App nach vorn holen und Bild machen.
# Zum Schluss Abmelden über den bestehenden UI-Durchlauf (#290, Fall logout): danach keine Gerätezeile, Sitzung beendet.
# Aufruf: scripts/run-claude-weckruf-walkthrough.sh [Zielordner]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/artifacts/feat-295-geraet-weckruf/durchlauf}"
LOG="$OUT/lauf-protokoll.txt"
BUNDLE=com.johannesemmrich.Restock
WAKE_AFTER=50
PSQL=/opt/homebrew/opt/postgresql@18/bin/psql

if [ -n "$(git status --porcelain -- SmartCart RestockUITests Restock.xcodeproj server scripts/run-claude-weckruf-walkthrough.sh)" ]; then
  echo "Abbruch: uncommittete Änderungen an App-, Test-, Dienst-Code oder diesem Skript; Durchlauf nur auf committetem Stand." >&2
  exit 3
fi
HEAD_SHA="$(git rev-parse HEAD)"

LOCKS=(/tmp/heavy-build.lock /tmp/loose-ends-testlauf.lock)
TAKEN=()
SVC_PID=""
SVC_LOG=""
UDID=""
cleanup() {
  [ -n "$SVC_PID" ] && { kill -TERM "$SVC_PID" 2>/dev/null || true; wait "$SVC_PID" 2>/dev/null || true; }
  [ -n "$SVC_LOG" ] && rm -f "$SVC_LOG"
  if [ -n "$UDID" ]; then
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
  fi
  for l in "${TAKEN[@]:-}"; do [ -n "$l" ] && rm -rf "$l"; done
}
trap cleanup EXIT INT TERM
for l in "${LOCKS[@]}"; do
  until mkdir "$l" 2>/dev/null; do sleep 20; done
  echo "restock-weckruf-walkthrough $$" > "$l/owner"; TAKEN+=("$l")
done

RUNTIME="$(xcrun simctl list runtimes | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-27-2$' | head -1)"
UDID="$(xcrun simctl create "Restock-Weckruf-$$" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$RUNTIME")"
mkdir -p "$OUT"
rm -f "$OUT"/*.png
{
  echo "== Durchlauf #295 $(date '+%Y-%m-%d %H:%M:%S %Z') HEAD $HEAD_SHA (App-, Test-, Dienst-Code sauber committet)"
  echo "Wegwerf-Simulator Restock-Weckruf-$$ ($UDID), $RUNTIME"
} > "$LOG"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null

DD=build/dd-weckruf-walkthrough
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcodebuild build-for-testing -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath "$DD" 2>&1 | grep -E "error:|TEST BUILD (SUCCEEDED|FAILED)" | tee -a "$LOG"
xcrun simctl install "$UDID" "$DD/Build/Products/Debug-iphonesimulator/Restock.app"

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
[ -n "$STATE" ] || { echo "dev-up lieferte keinen Stand" >&2; exit 1; }
grep -E '^Selbstprüfung' "$SVC_LOG" >> "$LOG"
field() { grep "^$1=" "$STATE" | cut -d= -f2-; }
SERVICE_URL="$(field SERVICE_URL)"; TOKEN="$(field SESSION_TOKEN)"; MCP="$(field MCP_TOKEN)"; DB="$(field DATABASE_URL)"

sql() { "$PSQL" -At "$DB" -c "$1"; }
ping_status() { curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" "$SERVICE_URL/app/ping" || true; }
# Antwort eines MCP-Aufrufs (JSON oder SSE) als JSON-Text des ersten Inhalts.
mcp_call() {
  curl -s -X POST "$SERVICE_URL/mcp" -H 'content-type: application/json' -H 'accept: application/json, text/event-stream' \
    -H "authorization: Bearer $MCP" -d "$1" \
  | python3 -c 'import json,sys
raw=sys.stdin.read()
body=next((l[5:].strip() for l in raw.splitlines() if l.startswith("data:")), raw)
msg=json.loads(body)
content=msg.get("result", {}).get("content") or []
print(content[0]["text"] if content else json.dumps(msg))'
}
device_rows() { sql "select count(*) || ' Zeile(n), ' || coalesce(string_agg(environment || ', Token ' || length(token) || ' Hex', '; '), '-') from device_tokens"; }
app_log() {
  xcrun simctl spawn "$UDID" log show --style compact --info --start "$1" \
    --predicate 'subsystem == "com.johannesemmrich.Restock" AND (category == "push-wake-up" OR category == "device-registration")' \
    | grep -E 'wake-up ended|registration' || true
}
foreground_app() {
  xcrun simctl spawn "$UDID" launchctl print "gui/501" 2>/dev/null | grep -c "UIKitApplication:$BUNDLE" || true
}

mcp_call '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"durchlauf-295","version":"1"}}}' >/dev/null

FAILED=0
check() { if [ "$1" = "$2" ]; then echo "OK   $3: $1" >> "$LOG"; else echo "FEHL $3: $1 (erwartet $2)" >> "$LOG"; FAILED=1; fi; }

walk() {
  local appearance="$1" probe="Weckruf-Probe $1"
  echo "--- Weckruf $appearance $(date '+%H:%M:%S')" >> "$LOG"
  xcrun simctl ui "$UDID" appearance "$appearance"
  local start; start="$(date '+%Y-%m-%d %H:%M:%S')"
  xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -hasCompletedOnboarding YES \
    -claudeDebugServiceForUITests "$SERVICE_URL" -claudeDebugSessionForUITests "$TOKEN" \
    -claudeDebugWakeAfterSeconds "$WAKE_AFTER" >/dev/null
  local t0=$SECONDS
  for _ in $(seq 1 60); do [ "$(sql 'select count(*) from device_tokens')" = 1 ] && break; sleep 1; done
  echo "Gerätezeile nach Start: $(device_rows)" >> "$LOG"
  check "$(sql "select count(*) from device_tokens where environment = 'sandbox'")" 1 "A8-T30 genau eine Gerätezeile (sandbox) nach Anmelden"
  # Hintergrund erst 12 s vor dem Auslöser: die Hintergrund-Frist von iOS reicht etwa 30 s, danach suspendiert die App.
  while [ $((SECONDS - t0)) -lt $((WAKE_AFTER - 12)) ]; do sleep 1; done
  xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null
  sleep 3
  local bg=$((SECONDS - t0))
  echo "App in den Hintergrund (Einstellungen-App vorn) nach $bg s, Auslöser fällig nach $WAKE_AFTER s" >> "$LOG"
  check "$([ "$bg" -lt "$WAKE_AFTER" ] && [ "$bg" -ge $((WAKE_AFTER - 20)) ] && echo ja || echo nein)" ja "App liegt 8 bis 20 s vor dem Auslöser im Hintergrund"
  local before; before="$(sql "select count(*) from orders where result is null")"
  check "$before" 0 "kein offener Auftrag vor dem Ablegen"
  local placed; placed="$(mcp_call "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"add_items\",\"arguments\":{\"lines\":[\"$probe\"]}}}")"
  local order; order="$(printf '%s' "$placed" | python3 -c 'import json,sys; print(json.loads(sys.stdin.read()).get("orderID",""))')"
  echo "add_items über /mcp nach $((SECONDS - t0)) s: orderID ${order:-fehlt}" >> "$LOG"
  local outcome=""
  for _ in $(seq 1 $((WAKE_AFTER + 40))); do
    outcome="$(sql "select coalesce(result->>'outcome', 'offen') from orders where id = '$order'")"
    [ "$outcome" = done ] && break
    sleep 1
  done
  echo "Ergebnis beim Dienst nach $((SECONDS - t0)) s: $outcome" >> "$LOG"
  echo "Ergebnis-Dokument: $(sql "select result::text from orders where id = '$order'" | head -c 400)" >> "$LOG"
  check "$outcome" done "A8-T31 Auftrag per Weckruf abgeholt und ausgeführt"
  local wakelog; wakelog="$(app_log "$start")"
  echo "App-Protokoll (vor dem Zurückholen):" >> "$LOG"; printf '%s\n' "$wakelog" | sed 's/^/  /' >> "$LOG"
  check "$(printf '%s' "$wakelog" | grep -c 'wake-up ended: woken' || true)" 1 "Protokollzeile „wake-up ended: woken“ im Hintergrund"
  xcrun simctl launch "$UDID" "$BUNDLE" >/dev/null
  sleep 4
  xcrun simctl io "$UDID" screenshot "$OUT/weckruf-$appearance.png" >/dev/null 2>&1
  echo "Bild: weckruf-$appearance.png" >> "$LOG"
}

# Kalter Erststart (Simulator frisch, Gerätetoken neu) dauert bis 45 s: einmal vorwärmen, damit beide Gänge gleich laufen.
xcrun simctl launch "$UDID" "$BUNDLE" -hasCompletedOnboarding YES >/dev/null
sleep 30
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
walk light
walk dark
xcrun simctl ui "$UDID" appearance light
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true

echo "--- Abmelden (UI-Durchlauf #290, Fall logout) $(date '+%H:%M:%S')" >> "$LOG"
shots="$(mktemp -d)"
set +e
TEST_RUNNER_RESTOCK_CLAUDE_UI_SERVICE="$SERVICE_URL" TEST_RUNNER_RESTOCK_CLAUDE_UI_TOKEN="$TOKEN" \
TEST_RUNNER_RESTOCK_CLAUDE_UI_CASE=logout TEST_RUNNER_RESTOCK_CLAUDE_UI_SHOTS="$shots" \
xcodebuild test-without-building -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" -derivedDataPath "$DD" \
  -only-testing:RestockUITests/ClaudeSettingsUITests/testWalkthroughAgainstLocalService 2>&1 \
  | grep -E "Executed [0-9]+ test|skipped|error:|failed" | sort -u >> "$LOG"
rc=${PIPESTATUS[0]}
set -e
[ "$rc" -eq 0 ] || { echo "FEHL UI-Durchlauf Abmelden (xcodebuild $rc)" >> "$LOG"; FAILED=1; }
for pair in logout-before=abmelden-vorher-hell logout-after=abmelden-nachher-hell; do
  [ -f "$shots/claude-${pair%%=*}.png" ] && cp "$shots/claude-${pair%%=*}.png" "$OUT/${pair#*=}.png"
done
rm -rf "$shots"
echo "Gerätezeilen nach Abmelden: $(device_rows)" >> "$LOG"
check "$(sql 'select count(*) from device_tokens')" 0 "A8-T30 keine Gerätezeile nach Abmelden"
check "$(ping_status)" 401 "Sitzung nach Abmelden beendet (/app/ping)"

echo "== Ende $(date '+%Y-%m-%d %H:%M:%S %Z') FAILED=$FAILED" >> "$LOG"
echo "WALKTHROUGH_HEAD=$HEAD_SHA FAILED=$FAILED LOG=$LOG"
exit "$FAILED"
