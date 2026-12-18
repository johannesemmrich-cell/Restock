#!/bin/bash
# Issue #358: wählt das verfügbare „iPhone 17“ auf iOS 27.2 und schreibt udid nach $GITHUB_OUTPUT.
# Auf dem Image gibt es zwei iOS-27.2-Laufzeiten, eine davon nur mit iPhone Duo; deshalb zählt der exakte Name.
# Keine andere iOS-Version: fehlt das Gerät, endet der Lauf rot.
# SIMCTL_JSON (Datei) ersetzt die simctl-Ausgabe in scripts/test_ci_xcode_select.py. Lauffähig mit bash 3.2.
set -euo pipefail

DEVICE="iPhone 17"
RUNTIME="iOS-27-2"

if [ -n "${SIMCTL_JSON:-}" ]; then
  DEVICES=$(cat "$SIMCTL_JSON")
else
  DEVICES=$(xcrun simctl list -j devices available)
fi

MATCH=$(jq -r --arg name "$DEVICE" --arg rt "$RUNTIME" '
  [.devices | to_entries[] | .key as $key
   | select($key | test("\\.SimRuntime\\." + $rt + "(-|$)"))
   | .value[] | select(.isAvailable and .name == $name) | "\(.udid) \($key)"][0] // empty' <<< "$DEVICES")

if [ -z "$MATCH" ]; then
  echo "::error::Kein verfügbares $DEVICE auf $RUNTIME gefunden"
  echo "Vorhandene iOS-Laufzeiten und Geräte:"
  jq -r '.devices | to_entries[] | select(.key | test("\\.SimRuntime\\.iOS-"))
    | "  \(.key): \([.value[] | .name + (if .isAvailable then "" else " (nicht verfügbar)" end)] | join(", "))"' <<< "$DEVICES"
  exit 1
fi
UDID="${MATCH%% *}"
echo "Using $DEVICE ($UDID) on runtime ${MATCH#* }"
echo "udid=$UDID" >> "$GITHUB_OUTPUT"
