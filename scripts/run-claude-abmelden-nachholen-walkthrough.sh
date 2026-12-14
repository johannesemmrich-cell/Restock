#!/usr/bin/env bash
# Durchlauf F353-T14 (#353, AC-1/AC-11/AC-12): Abmelden, während der Dienst nicht erreichbar ist, wird bei der Rückkehr
# in den Vordergrund nachgeholt. Wegwerf-Simulator (nie Hennings Abnahme-Simulator), Build aus dem COMMITTETEN Stand,
# server/scripts/dev-up.sh mit Wegwerf-Datenbank. Die App spricht den Dienst über ein TCP-Relais auf 127.0.0.1 an;
# „Dienst gestoppt“ heißt: Relais aus (Verbindung abgelehnt), Dienst und Datenbank laufen weiter und bleiben prüfbar.
# Ablauf (UI-Durchlauf #290, Fall logout-offline, Abstimmung über Signaldateien im Bilderordner):
#   App startet mit Debug-Dienst und Debug-Sitzung, meldet das Gerät (eine Gerätezeile) → Relais aus, `service-down` →
#   App meldet ab (Request scheitert) und geht in den Hintergrund, `signed-out` → Gerätezeile und Sitzung noch da →
#   Relais an, `service-up` → App kommt nach vorn und holt das Abmelden nach → keine Gerätezeile, Sitzung beendet.
# Aufruf: scripts/run-claude-abmelden-nachholen-walkthrough.sh [Zielordner]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/artifacts/fix-353-abmelden-offline/durchlauf}"
LOG="$OUT/lauf-protokoll.txt"
BUNDLE=com.johannesemmrich.Restock
PSQL=/opt/homebrew/opt/postgresql@18/bin/psql

if [ -n "$(git status --porcelain -- SmartCart RestockUITests Restock.xcodeproj server scripts/run-claude-abmelden-nachholen-walkthrough.sh)" ]; then
  echo "Abbruch: uncommittete Änderungen an App-, Test-, Dienst-Code oder diesem Skript; Durchlauf nur auf committetem Stand." >&2
  exit 3
fi
HEAD_SHA="$(git rev-parse HEAD)"

LOCKS=(/tmp/heavy-build.lock /tmp/loose-ends-testlauf.lock)
TAKEN=()
SVC_PID=""
SVC_LOG=""
RELAY_PID=""
UDID=""
SHOTS=""
cleanup() {
  [ -n "$RELAY_PID" ] && { kill -TERM "$RELAY_PID" 2>/dev/null || true; wait "$RELAY_PID" 2>/dev/null || true; }
  [ -n "$SVC_PID" ] && { kill -TERM "$SVC_PID" 2>/dev/null || true; wait "$SVC_PID" 2>/dev/null || true; }
  [ -n "$SVC_LOG" ] && rm -f "$SVC_LOG"
  [ -n "$SHOTS" ] && rm -rf "$SHOTS"
  if [ -n "$UDID" ]; then
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
  fi
  for l in "${TAKEN[@]:-}"; do [ -n "$l" ] && rm -rf "$l"; done
}
trap cleanup EXIT INT TERM
for l in "${LOCKS[@]}"; do
  until mkdir "$l" 2>/dev/null; do sleep 20; done
  echo "restock-abmelden-nachholen-walkthrough $$" > "$l/owner"; TAKEN+=("$l")
done

RUNTIME="$(xcrun simctl list runtimes | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-27-2$' | head -1)"
UDID="$(xcrun simctl create "Restock-Abmelden-$$" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$RUNTIME")"
mkdir -p "$OUT"
rm -f "$OUT"/*.png
{
  echo "== Durchlauf #353 F353-T14 $(date '+%Y-%m-%d %H:%M:%S %Z') HEAD $HEAD_SHA (App-, Test-, Dienst-Code sauber committet)"
  echo "Wegwerf-Simulator Restock-Abmelden-$$ ($UDID), $RUNTIME"
} > "$LOG"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null

DD=build/dd-abmelden-nachholen-walkthrough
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
SERVICE_PORT="$(field PORT)"; TOKEN="$(field SESSION_TOKEN)"; DB="$(field DATABASE_URL)"
SERVICE_URL="$(field SERVICE_URL)"
RELAY_PORT="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
RELAY_URL="http://127.0.0.1:$RELAY_PORT"

# Das Relais: jede Verbindung auf RELAY_PORT geht an den Dienst; ohne Relais lehnt 127.0.0.1:RELAY_PORT ab.
relay_up() {
  python3 -I -c '
import socket, sys, threading
listen, target = int(sys.argv[1]), int(sys.argv[2])
def pipe(a, b):
    try:
        while (data := a.recv(65536)):
            b.sendall(data)
    except OSError:
        pass
    finally:
        for s in (a, b):
            try: s.shutdown(socket.SHUT_RDWR)
            except OSError: pass
server = socket.socket(); server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
server.bind(("127.0.0.1", listen)); server.listen(64)
while True:
    client, _ = server.accept()
    upstream = socket.create_connection(("127.0.0.1", target))
    for a, b in ((client, upstream), (upstream, client)):
        threading.Thread(target=pipe, args=(a, b), daemon=True).start()
' "$RELAY_PORT" "$SERVICE_PORT" &
  RELAY_PID=$!
  for _ in $(seq 1 20); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' "$RELAY_URL/health" || true)" = 200 ] && return 0
    sleep 0.25
  done
  echo "Relais nicht erreichbar" >&2; exit 1
}
relay_down() {
  kill -TERM "$RELAY_PID" 2>/dev/null || true
  wait "$RELAY_PID" 2>/dev/null || true
  RELAY_PID=""
}

sql() { "$PSQL" -At "$DB" -c "$1"; }
ping_status() { curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" "$SERVICE_URL/app/ping" || true; }
device_rows() { sql "select count(*) || ' Zeile(n), ' || coalesce(string_agg(environment || ', Token ' || length(token) || ' Hex', '; '), '-') from device_tokens"; }
app_log() {
  xcrun simctl spawn "$UDID" log show --style compact --info --start "$1" \
    --predicate 'subsystem == "com.johannesemmrich.Restock" AND category == "account"' \
    | grep -E 'logout|pending' || true
}
await_file() { for _ in $(seq 1 360); do [ -f "$1" ] && return 0; sleep 0.5; done; return 1; }

FAILED=0
check() { if [ "$1" = "$2" ]; then echo "OK   $3: $1" >> "$LOG"; else echo "FEHL $3: $1 (erwartet $2)" >> "$LOG"; FAILED=1; fi; }

# Kalter Erststart (Simulator frisch) dauert bis 45 s: einmal vorwärmen.
xcrun simctl launch "$UDID" "$BUNDLE" -hasCompletedOnboarding YES >/dev/null
sleep 30
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true

relay_up
SHOTS="$(mktemp -d)"
START="$(date '+%Y-%m-%d %H:%M:%S')"
echo "--- Abmelden ohne Dienst (UI-Durchlauf #290, Fall logout-offline) $(date '+%H:%M:%S'), Relais $RELAY_URL" >> "$LOG"
set +e
TEST_RUNNER_RESTOCK_CLAUDE_UI_SERVICE="$RELAY_URL" TEST_RUNNER_RESTOCK_CLAUDE_UI_TOKEN="$TOKEN" \
TEST_RUNNER_RESTOCK_CLAUDE_UI_CASE=logout-offline TEST_RUNNER_RESTOCK_CLAUDE_UI_SHOTS="$SHOTS" \
xcodebuild test-without-building -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" -derivedDataPath "$DD" \
  -only-testing:RestockUITests/ClaudeSettingsUITests/testWalkthroughAgainstLocalService >"$SHOTS/xcodebuild.txt" 2>&1 &
UI_PID=$!
set -e

for _ in $(seq 1 120); do [ "$(sql 'select count(*) from device_tokens')" = 1 ] && break; sleep 1; done
echo "Gerätezeile nach Start: $(device_rows)" >> "$LOG"
check "$(sql 'select count(*) from device_tokens')" 1 "genau eine Gerätezeile nach Anmelden"

relay_down
check "$(curl -s -o /dev/null -w '%{http_code}' "$RELAY_URL/health" || true)" 000 "Dienst für die App nicht erreichbar"
touch "$SHOTS/service-down"
if await_file "$SHOTS/signed-out"; then
  sleep 3
  echo "Nach Abmelden ohne Dienst: $(device_rows)" >> "$LOG"
  check "$(sql 'select count(*) from device_tokens')" 1 "Gerätezeile bleibt, solange der Dienst fehlt"
  check "$(ping_status)" 204 "Sitzung beim Dienst noch offen, solange der Dienst fehlt"
else
  echo "FEHL kein Signal signed-out vom UI-Durchlauf" >> "$LOG"; FAILED=1
fi

relay_up
touch "$SHOTS/service-up"
for _ in $(seq 1 60); do [ "$(sql 'select count(*) from device_tokens')" = 0 ] && break; sleep 1; done
set +e
wait "$UI_PID"
rc=$?
set -e
grep -E "Executed [0-9]+ test|skipped|error:|failed" "$SHOTS/xcodebuild.txt" | sort -u >> "$LOG" || true
[ "$rc" -eq 0 ] || { echo "FEHL UI-Durchlauf Abmelden ohne Dienst (xcodebuild $rc)" >> "$LOG"; FAILED=1; }
for pair in logout-offline-after-signout=abmelden-ohne-dienst logout-offline-foreground=abmelden-nachgeholt; do
  [ -f "$SHOTS/claude-${pair%%=*}.png" ] && cp "$SHOTS/claude-${pair%%=*}.png" "$OUT/${pair#*=}.png"
done
echo "App-Protokoll (Kategorie account):" >> "$LOG"; app_log "$START" | sed 's/^/  /' >> "$LOG"
echo "Gerätezeilen nach Rückkehr in den Vordergrund: $(device_rows)" >> "$LOG"
check "$(sql 'select count(*) from device_tokens')" 0 "F353-T14 keine Gerätezeile nach Nachholen"
check "$(ping_status)" 401 "F353-T14 Sitzung nach Nachholen beendet (/app/ping)"

echo "== Ende $(date '+%Y-%m-%d %H:%M:%S %Z') FAILED=$FAILED" >> "$LOG"
echo "WALKTHROUGH_HEAD=$HEAD_SHA FAILED=$FAILED LOG=$LOG"
exit "$FAILED"
