#!/usr/bin/env bash
# Pflicht-Durchlauf #311 (#311-T15, AC-11): Der echte Sender der App schickt dem Dienst zwei Bestände, die er früher abwies:
# „kopien“ (zwei Kopien eines geteilten Ladens mit gleichen Artikelkennungen, ein Artikel mit .distantPast; früher 400) und
# „gross“ (3000 Artikel; früher 413). Danach prüft das Skript die Abschrift in der Datenbank und was Claude über /mcp liest.
# Je Fall ein frischer server/scripts/dev-up.sh (Wegwerf-Datenbank). Nur auf committetem Stand; nimmt die Rechnersperren;
# eigener Wegwerf-Simulator, am Ende gelöscht.
# Aufruf: scripts/run-claude-limits-live.sh [Zielordner] [Simulator-Name]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/artifacts/fix-311-abschrift-grenzen/durchlauf}"
SIM_NAME="${2:-Restock-Limits-311}"
LOG="$OUT/lauf-protokoll.txt"
if [ -n "$(git status --porcelain -- SmartCart RestockTests Restock.xcodeproj server scripts/run-claude-limits-live.sh)" ]; then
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
  echo "restock-limits-live $$" > "$l/owner"; TAKEN+=("$l")
done
UDID="$(xcrun simctl create "$SIM_NAME" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro \
  "$(xcrun simctl list runtimes available | grep -oE 'com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9]+-[0-9]+$' | tail -1)")"
mkdir -p "$OUT"
DD=build/dd-claude-limits
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
{
  echo "== Durchlauf #311 $(date '+%Y-%m-%d %H:%M:%S %Z') HEAD $HEAD_SHA (App-, Test-, Dienst-Code sauber committet)"
  echo "Simulator $SIM_NAME ($UDID), Wegwerf"
} > "$LOG"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcodebuild build-for-testing -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
  -derivedDataPath "$DD" 2>&1 | grep -E "error:|TEST BUILD (SUCCEEDED|FAILED)" | tee -a "$LOG"

field() { grep "^$1=" "$STATE" | cut -d= -f2-; }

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
  DB="$(field DATABASE_URL)"; SERVICE_URL="$(field SERVICE_URL)"; MCP="$(field MCP_TOKEN)"
}

stop_service() {
  kill -TERM "$SVC_PID" 2>/dev/null || true
  wait "$SVC_PID" 2>/dev/null || true
  SVC_PID=""
  rm -f "$SVC_LOG"
}

sql() { psql "$DB" -v ON_ERROR_STOP=1 -qtA -c "$1"; }
# Ein Werkzeugaufruf über /mcp; $2 ist ein Python-Ausdruck über die Antwort d.
tool() {
  curl -s -X POST "$SERVICE_URL/mcp" -H 'content-type: application/json' -H 'accept: application/json, text/event-stream' \
    -H "authorization: Bearer $MCP" \
    -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"$1\",\"arguments\":{}}}" \
  | python3 -I -c 'import json, sys
raw = sys.stdin.read()
body = next((l[5:].strip() for l in raw.splitlines() if l.startswith("data:")), raw)
d = json.loads(json.loads(body)["result"]["content"][0]["text"])
print(eval(sys.argv[1], {"d": d, "len": len}))' "$2" || echo "keine Antwort"
}

FAILED=0
check() { if [ "$1" = "$2" ]; then echo "OK   $3: $1" >> "$LOG"; else echo "FEHL $3: $1 (erwartet $2)" >> "$LOG"; FAILED=1; fi; }

for flow in kopien gross; do
  start_service
  echo "--- Fall $flow $(date '+%H:%M:%S')" >> "$LOG"
  set +e
  TEST_RUNNER_RESTOCK_CLAUDE_LIMITS_STATE="$STATE" TEST_RUNNER_RESTOCK_CLAUDE_LIMITS_CASE="$flow" \
  xcodebuild test-without-building -scheme Restock -project Restock.xcodeproj -destination "id=$UDID" \
    -derivedDataPath "$DD" \
    -only-testing:RestockTests/TranscriptLimitsLiveTests 2>&1 \
    | grep -E "311-T15|Executed [0-9]+ test|skipped|error:|failed|TEST EXECUTE" | sort -u >> "$LOG"
  rc=${PIPESTATUS[0]}
  set -e
  check "$rc" 0 "$flow: der Sender meldet done (Dienst antwortet 204)"
  check "$(sql 'SELECT count(*) FROM transcripts')" 1 "$flow: Abschrift in der Datenbank"
  if [ "$flow" = kopien ]; then
    check "$(sql "SELECT coalesce(max(jsonb_array_length(doc->'items')), 0) FROM transcripts")" 4 "kopien: vier verschiedene Artikel"
    check "$(tool overview '[d.get("openTotal"), d.get("truncated")]')" "[4, False]" "kopien: overview openTotal, truncated"
  else
    echo "Artikel in der Abschrift: $(sql "SELECT coalesce(max(jsonb_array_length(doc->'items')), 0) FROM transcripts"), Byte: $(sql "SELECT coalesce(max(octet_length(doc::text)), 0) FROM transcripts") (jsonb-Schreibweise)" >> "$LOG"
    check "$(tool overview '[d.get("openTotal"), d.get("truncated")]')" "[3000, True]" "gross: overview openTotal, truncated"
    check "$(tool list_items '[d.get("total"), d.get("truncated"), len(d.get("items", []))]')" "[3000, True, 200]" "gross: list_items total, truncated, Zeilen"
  fi
  stop_service
done
echo "== Ende $(date '+%Y-%m-%d %H:%M:%S %Z') FAILED=$FAILED" >> "$LOG"
echo "LIMITS_HEAD=$HEAD_SHA FAILED=$FAILED LOG=$LOG"
exit "$FAILED"
