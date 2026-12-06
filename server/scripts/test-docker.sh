#!/usr/bin/env bash
# Typprüfung und Tests auf dem Server ohne lokales Node 26/Postgres: postgres:18.7 und node:26-slim in einem Docker-Netz.
set -euo pipefail

server_dir="$(cd "$(dirname "$0")/.." && pwd)"
repo_dir="$(cd "$server_dir/.." && pwd)"
suffix="$$-$(date +%s)"
network="restock-server-test-$suffix"
db="restock-server-pg-$suffix"
file_list="$(mktemp)"

cleanup() {
  docker rm -f "$db" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null 2>&1 || true
  rm -f "$file_list"
}
trap cleanup EXIT

# Das Worktree-.git ist im Container unbrauchbar: die Dateiliste kommt vom Host.
git -C "$repo_dir" ls-files -z --cached --others --exclude-standard > "$file_list"

docker network create "$network" >/dev/null
docker run -d --name "$db" --network "$network" -e POSTGRES_PASSWORD=postgres postgres:18.7 >/dev/null
for _ in $(seq 1 60); do
  docker exec "$db" pg_isready -U postgres >/dev/null 2>&1 && break
  sleep 1
done
docker exec "$db" pg_isready -U postgres >/dev/null

docker run --rm --network "$network" --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -v "$repo_dir:/repo" -v "$file_list:/tmp/repo-files:ro" -w /repo/server \
  -e "DATABASE_URL=postgres://postgres:postgres@$db:5432/postgres" -e REPO_FILE_LIST=/tmp/repo-files \
  node:26-slim bash -c 'if [ -f package-lock.json ]; then npm ci --no-audit --no-fund; else npm install --no-audit --no-fund; fi && npm run typecheck && npm test'
