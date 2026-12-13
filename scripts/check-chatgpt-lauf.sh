#!/usr/bin/env bash
# Prüfskript für den ersten echten ChatGPT-Lauf (Issue #376, Spec docs/specs/services/chatgpt-lauf-pruefen.md).
# Belegt am Dienst je Schritt „ja“ oder „nein“ mit Zeit: Dienststand, Angemeldet, Zugriffsprotokoll, Gelesen, Eingetragen,
# In der App angekommen. Liest nur: über ssh rennwienix, Datenbank ausschließlich mit SELECT, nginx-Zugriffsprotokoll.
# Liest keine Geheimnisdateien und gibt weder Token noch Kontokennungen noch ganze Datensätze aus.
# Aufruf: scripts/check-chatgpt-lauf.sh SEIT [TESTNAME]
#   SEIT      Zeitpunkt in UTC, z. B. 2026-12-13T07:00:00Z (Pflicht, damit Altzeilen nicht als Beleg gelten)
#   TESTNAME  Name des Testartikels, Standard „ChatGPT-Test 376“
# Exit 0: alle sechs Schritte ja; 1: mindestens ein Schritt nein; 2: falscher Aufruf; 3: Fehler von SSH, Docker oder Datenbank.
set -euo pipefail
export LC_ALL=C

SEIT="${1:-}"
TESTNAME="${2:-ChatGPT-Test 376}"
CLIENT="https://chatgpt.com/oauth/client.json"
LOGFILE="/var/log/nginx/access.log"

if [ -z "$SEIT" ]; then
  echo "Aufruf: $0 SEIT [TESTNAME]   (SEIT in UTC, z. B. 2026-12-13T07:00:00Z)" >&2
  exit 2
fi
if ! [[ "$SEIT" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
  echo "SEIT muss UTC im Format JJJJ-MM-TTThh:mm:ssZ sein." >&2
  exit 2
fi
if ! [[ "$TESTNAME" =~ ^[A-Za-z0-9\ .-]+$ ]]; then
  echo "TESTNAME darf nur Buchstaben, Ziffern, Leerzeichen, Bindestrich und Punkt enthalten." >&2
  exit 2
fi

fehler() {
  echo "FEHLER (nicht nein): $1" >&2
  exit 3
}

# Eine SELECT-Abfrage in der Datenbank des Dienstes; Zeiten in UTC, Ausgabe ohne Kopf, Felder mit |.
db() {
  ssh rennwienix "docker exec -e PGTZ=UTC restock-db psql -U restock -d restock -v ON_ERROR_STOP=1 -Atc $(printf '%q' "$1")" 2>/dev/null
}

ERSTER=""
ergebnis() { # Nummer, Name, ja|nein, Text
  echo "Schritt $1 $2: $3${4:+ ($4)}"
  if [ "$3" != "ja" ] && [ -z "$ERSTER" ]; then ERSTER="$1 ($2)"; fi
}

echo "== Prüfung ChatGPT-Lauf seit $SEIT, Testname „$TESTNAME“ (Zeiten in UTC, Prüfung $(date -u '+%Y-%m-%dT%H:%M:%SZ'))"

# 1 Dienststand
if ! INSPECT="$(ssh rennwienix "docker inspect -f '{{.State.Running}} {{.Config.Image}}' restock-server" 2>/dev/null)"; then
  fehler "SSH oder Docker (docker inspect restock-server)"
fi
if ! HEALTH="$(ssh rennwienix "curl -s -m 20 -w '\n%{http_code}' https://restock.henemm.com/health" 2>/dev/null)"; then
  fehler "SSH oder Abruf von /health"
fi
LAEUFT="${INSPECT%% *}"
IMAGE="${INSPECT#* }"
CODE="$(printf '%s\n' "$HEALTH" | tail -n 1)"
MIGRATED="$(printf '%s\n' "$HEALTH" | grep -oE '"migrated":[a-z]+' | head -n 1 || true)"
STAND="Container läuft: $LAEUFT, Image $IMAGE, /health $CODE ${MIGRATED:-migrated unbekannt}"
if [ "$LAEUFT" = "true" ] && [ "$CODE" = "200" ]; then
  ergebnis 1 "Dienststand" ja "$STAND"
else
  ergebnis 1 "Dienststand" nein "$STAND"
fi

# 2 Angemeldet: nur Modell, Anzahl, erste und letzte Zeit
if ! ANMELDUNG="$(db "SELECT model, count(*), date_trunc('second', min(created_at)), date_trunc('second', max(created_at))
  FROM oauth_records WHERE payload->>'clientId' = '$CLIENT' AND created_at >= '$SEIT'::timestamptz
  GROUP BY model ORDER BY model")"; then
  fehler "SSH, Docker oder Datenbank (oauth_records)"
fi
if [ -n "$ANMELDUNG" ]; then
  ergebnis 2 "Angemeldet" ja "Einträge für ChatGPT"
  printf '%s\n' "$ANMELDUNG" | awk -F'|' '{ printf "  %s: %s, erste %s, letzte %s\n", $1, $2, $3, $4 }'
else
  ergebnis 2 "Angemeldet" nein "keine Anmeldedaten von ChatGPT seit $SEIT"
fi

# 3 Zugriffsprotokoll: nur Zeit, Methode, Pfad ohne Query, Status
if ! ROH="$(ssh rennwienix "grep -iE 'chatgpt|openai' $LOGFILE || [ \$? -eq 1 ]" 2>/dev/null)"; then
  fehler "SSH oder Lesen des Zugriffsprotokolls"
fi
ZUGRIFFE="$(printf '%s\n' "$ROH" | awk -v seit="$SEIT" '
  BEGIN { split("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", m, " "); for (i = 1; i <= 12; i++) mon[m[i]] = sprintf("%02d", i) }
  NF >= 9 {
    t = $4; gsub(/^\[/, "", t)
    split(t, a, /[\/:]/)
    if (!(a[2] in mon)) next
    zeit = a[3] "-" mon[a[2]] "-" a[1] "T" a[4] ":" a[5] ":" a[6] "Z"
    if (zeit < seit) next
    methode = $6; gsub(/"/, "", methode)
    pfad = $7; gsub(/\?.*/, "", pfad)
    if (pfad !~ /^\/(\.well-known\/oauth-|oauth\/|mcp($|\/))/) next
    versatz = $5; gsub(/\]/, "", versatz)
    print zeit (versatz == "+0000" ? "" : " (Protokollzeit " versatz ")"), methode, pfad, $9
  }')"
if [ -n "$ZUGRIFFE" ]; then
  ergebnis 3 "Zugriffsprotokoll" ja "$(printf '%s\n' "$ZUGRIFFE" | wc -l | tr -d ' ') Zugriffe von ChatGPT/OpenAI"
  printf '%s\n' "$ZUGRIFFE" | sed 's/^/  /'
else
  ergebnis 3 "Zugriffsprotokoll" nein "keine Zugriffe von ChatGPT/OpenAI auf Anmeldung oder /mcp seit $SEIT"
fi
if printf '%s\n' "$ZUGRIFFE" | awk 'NF >= 4 && (($(NF-1) ~ /^\/oauth\/auth/ && $NF == "400") || ($(NF-1) ~ /regist/ && $NF == "404")) { f = 1 } END { exit !f }'; then
  echo "  Hinweis: ChatGPT nutzt eine nicht zugelassene Anmeldeart (callback_id oder DCR)"
fi
if printf '%s\n' "$ZUGRIFFE" | awk 'NF >= 4 && $(NF-1) ~ /^\/oauth\/token/ && $NF == "400" { f = 1 } END { exit !f }'; then
  echo "  Hinweis: Client-Authentisierung (private_key_jwt?) am Token-Weg abgewiesen"
fi

# 4 Gelesen: POST /mcp mit 200
GELESEN="$(printf '%s\n' "$ZUGRIFFE" | awk 'NF >= 4 && $(NF-2) == "POST" && $(NF-1) == "/mcp" && $NF == "200"' || true)"
if [ -n "$GELESEN" ]; then
  ergebnis 4 "Gelesen" ja "$(printf '%s\n' "$GELESEN" | wc -l | tr -d ' ') POST /mcp mit 200, erster $(printf '%s\n' "$GELESEN" | head -n 1 | cut -d' ' -f1)"
else
  ergebnis 4 "Gelesen" nein "kein POST /mcp mit 200 von ChatGPT"
fi
echo "  Hinweis: Werkzeugname wird nicht protokolliert; Hennings Bericht ergänzt den Beleg."

# 5 Eingetragen: nur die Zeitangaben und outcome je Auftrag
WO="kind = 'add_items' AND doc::text ILIKE '%$TESTNAME%' AND created_at >= '$SEIT'::timestamptz"
if ! AUFTRAEGE="$(db "SELECT date_trunc('second', created_at), date_trunc('second', claimed_at), date_trunc('second', reported_at),
  coalesce(result->>'outcome', '') FROM orders WHERE $WO ORDER BY created_at")"; then
  fehler "SSH, Docker oder Datenbank (orders)"
fi
if [ -z "$AUFTRAEGE" ]; then
  ergebnis 5 "Eingetragen" nein "kein Auftrag mit „$TESTNAME“ seit $SEIT"
else
  if printf '%s\n' "$AUFTRAEGE" | awk -F'|' '$4 == "done" { f = 1 } END { exit !f }'; then
    ergebnis 5 "Eingetragen" ja "Auftrag erledigt"
  elif printf '%s\n' "$AUFTRAEGE" | awk -F'|' '$2 == "" { f = 1 } END { exit !f }'; then
    ergebnis 5 "Eingetragen" nein "liegt bereit, App hat ihn noch nicht abgeholt"
  elif printf '%s\n' "$AUFTRAEGE" | awk -F'|' '$4 == "" { f = 1 } END { exit !f }'; then
    ergebnis 5 "Eingetragen" nein "abgeholt, ohne Ergebnis"
  else
    ergebnis 5 "Eingetragen" nein "von der App abgelehnt"
  fi
  printf '%s\n' "$AUFTRAEGE" | awk -F'|' '{ printf "  angelegt %s, abgeholt %s, gemeldet %s, Ergebnis %s\n",
    $1, ($2 == "" ? "-" : $2), ($3 == "" ? "-" : $3), ($4 == "" ? "-" : $4) }'
fi

# 6 In der App angekommen: neue Abschrift nach der Meldung des Auftrags, mit dem Testnamen
if ! ABSCHRIFT="$(db "SELECT date_trunc('second', generated_at) FROM transcripts
  WHERE doc::text ILIKE '%$TESTNAME%'
  AND generated_at > (SELECT max(reported_at) FROM orders WHERE $WO AND result->>'outcome' = 'done')
  ORDER BY generated_at DESC LIMIT 1")"; then
  fehler "SSH, Docker oder Datenbank (transcripts)"
fi
if [ -n "$ABSCHRIFT" ]; then
  ergebnis 6 "In der App angekommen" ja "Abschrift vom $ABSCHRIFT"
else
  ergebnis 6 "In der App angekommen" nein "keine neuere Abschrift mit „$TESTNAME“"
fi

if [ -n "$ERSTER" ]; then
  echo "Erster fehlender Schritt: $ERSTER"
  exit 1
fi
echo "Alle sechs Schritte: ja"
exit 0
