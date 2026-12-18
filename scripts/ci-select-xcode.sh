#!/bin/bash
# Issue #358: wählt fest Xcode 27.2 (höchste Fassung 27.2.<Zahl>) und schreibt DEVELOPER_DIR nach $GITHUB_ENV.
# Kein Rückfall auf andere Versionen, Beta oder RC: fehlt 27.2, endet der Lauf rot.
# XCODE_APPS_DIR ersetzt /Applications in scripts/test_ci_xcode_select.py. Lauffähig mit bash 3.2 (macOS).
# Zum Nachziehen der Version: docs/testflight-setup.md, Abschnitt „Xcode-Version der CI“.
set -euo pipefail

WANTED="27.2"
APPS="${XCODE_APPS_DIR:-/Applications}"
PATTERN="^Xcode_${WANTED//./\\.}(\.([0-9]+))?\.app$"

BEST=""
BEST_PATCH=-2
PRESENT=""
for path in "$APPS"/Xcode*; do
  [ -d "$path" ] || continue  # auch: kein Treffer des Musters, Verweis ins Leere
  name="${path##*/}"
  PRESENT="${PRESENT:+$PRESENT, }$name"
  [[ "$name" =~ $PATTERN ]] || continue
  patch="${BASH_REMATCH[2]:-}"
  # 10# verhindert, dass führende Nullen als Oktalzahl gelten; ohne Zahl zählt der Ordner am niedrigsten.
  if [ -n "$patch" ]; then patch=$((10#$patch)); else patch=-1; fi
  if [ "$patch" -gt "$BEST_PATCH" ]; then
    BEST="$path"
    BEST_PATCH="$patch"
  fi
done

if [ -z "$BEST" ]; then
  echo "::error::Xcode $WANTED nicht gefunden in $APPS; vorhanden: ${PRESENT:-keine Xcode-Ordner}"
  exit 1
fi
echo "Using $BEST"
echo "DEVELOPER_DIR=$BEST/Contents/Developer" >> "$GITHUB_ENV"
