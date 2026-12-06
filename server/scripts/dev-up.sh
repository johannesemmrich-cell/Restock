#!/usr/bin/env bash
# Testmodus für Simulator-Durchläufe auf dem Mac (Muster: loose-ends server/scripts/local-service.sh @ df675ef):
# Wegwerf-Postgres 18 (Homebrew, eigener Datenordner, freier Port, nur TCP auf 127.0.0.1), der Dienst auf 127.0.0.1 ohne
# Apple- und OAuth-Variablen mit PUBLIC_URL=http://127.0.0.1:$PORT, eine Sitzung ohne Apple-Anmeldung über scripts/dev-fixture.ts.
# Schreibt <tmp>/state (DATABASE_URL, PORT, SERVICE_URL, SESSION_TOKEN), gibt STATE=<pfad> aus und läuft bis zu einem Signal;
# danach sind Dienst, Postgres und Ordner entfernt. Nur gegen diese Wegwerf-Datenbank: nie ein Token des echten Dienstes verwenden.
set -euo pipefail
trap 'exit 130' INT
trap 'exit 143' TERM
trap '[ "$(type -t cleanup)" = function ] && cleanup' EXIT

cleanup() {
  if [ -n "${service_pid:-}" ]; then
    kill "$service_pid" 2>/dev/null || true
    wait "$service_pid" 2>/dev/null || true
  fi
  [ -d "${work_dir:-}/pg" ] && { pg_ctl -D "$work_dir/pg" -m fast stop >/dev/null 2>&1 || true; }
  [ -n "${work_dir:-}" ] && rm -rf "$work_dir"
  return 0
}

export PATH="/opt/homebrew/opt/postgresql@18/bin:$PATH"
command -v pg_ctl >/dev/null || { echo "dev-up: Postgres 18 fehlt (brew install postgresql@18)" >&2; exit 1; }
command -v node >/dev/null || { echo "dev-up: Node fehlt" >&2; exit 1; }
server_dir="$(cd "$(dirname "$0")/.." && pwd)"
free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()'; }
work_dir="$(mktemp -d)"
pg_port="$(free_port)"
service_port="${DEV_UP_PORT:-$(free_port)}"

cd "$server_dir"
[ -d node_modules ] || npm ci

initdb -D "$work_dir/pg" -U postgres -A trust >"$work_dir/initdb.log"
# No Unix socket: a temp path is too long for one (103 bytes at most).
pg_ctl -D "$work_dir/pg" -l "$work_dir/postgres.log" \
  -o "-p $pg_port -c unix_socket_directories= -c listen_addresses=127.0.0.1" -w start >/dev/null
echo "Postgres auf 127.0.0.1:$pg_port, Daten in $work_dir"

database_url="postgres://postgres@127.0.0.1:$pg_port/postgres"
service_url="http://127.0.0.1:$service_port"
# Nothing inherited may configure the service otherwise: no Apple, no OAuth, production off; the door is the fixture's own sub only (D2, #282).
for name in $(compgen -e | grep '^APPLE_' || true); do unset "$name"; done
unset OAUTH_COOKIE_KEYS OAUTH_SIGNING_JWK NODE_ENV
DATABASE_URL="$database_url" HOST=127.0.0.1 PORT="$service_port" PUBLIC_URL="$service_url" ALLOWED_APPLE_SUBS="dev.fixture.simulator" \
  node src/main.ts >"$work_dir/service.log" 2>&1 &
service_pid=$!

status_of() { curl -s -o /dev/null -w '%{http_code}' "$@" || true; }
for _ in $(seq 1 60); do
  kill -0 "$service_pid" 2>/dev/null || break
  [ "$(status_of "$service_url/health")" = 200 ] && break
  sleep 0.5
done
if [ "$(status_of "$service_url/health")" != 200 ]; then
  echo "dev-up: Dienst nicht gesund auf $service_url, letzte Logzeilen:" >&2
  tail -n 20 "$work_dir/service.log" >&2
  exit 1
fi

fixture_line="$(DATABASE_URL="$database_url" node scripts/dev-fixture.ts)"
case "$fixture_line" in
  SESSION_TOKEN=?*) ;;
  *) echo "dev-up: dev-fixture hat keine Sitzung geliefert" >&2; exit 1 ;;
esac
printf 'DATABASE_URL=%s\nPORT=%s\nSERVICE_URL=%s\n%s\n' \
  "$database_url" "$service_port" "$service_url" "$fixture_line" >"$work_dir/state"
chmod 600 "$work_dir/state"
session_token="${fixture_line#SESSION_TOKEN=}"

# Self-check over HTTP: 204 with the session, 401 without.
with_token="$(status_of -H "Authorization: Bearer $session_token" "$service_url/app/ping")"
without_token="$(status_of "$service_url/app/ping")"
if [ "$with_token" != 204 ] || [ "$without_token" != 401 ]; then
  echo "dev-up: Selbstprüfung /app/ping fehlgeschlagen (mit Sitzung $with_token, ohne $without_token)" >&2
  exit 1
fi
echo "Selbstprüfung /app/ping: mit Sitzung 204, ohne 401"
echo "Dienst auf $service_url (pid $service_pid), Ende mit Ctrl-C"
echo "STATE=$work_dir/state"
wait "$service_pid"
