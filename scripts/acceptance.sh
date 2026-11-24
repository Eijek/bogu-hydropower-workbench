#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/hwm-acceptance.XXXXXX")
backend_pid=
frontend_pid=
cleanup() {
  if [[ -n "$frontend_pid" ]]; then kill "$frontend_pid" 2>/dev/null || true; fi
  if [[ -n "$backend_pid" ]]; then kill "$backend_pid" 2>/dev/null || true; fi
  rm -rf -- "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

export HWM_DB="$scratch/acceptance.db"
export HWM_API_TARGET="http://127.0.0.1:8001"
export HWM_TEST_URL="http://127.0.0.1:5174"

(
  cd "$project_dir/backend"
  .venv/bin/alembic upgrade head
  .venv/bin/python -m hwm.seed --history-only
  exec .venv/bin/python -m uvicorn hwm.main:app --host 127.0.0.1 --port 8001
) >"$scratch/backend.log" 2>&1 &
backend_pid=$!
(
  cd "$project_dir/frontend"
  exec node node_modules/vite/bin/vite.js --host 127.0.0.1 --port 5174 --strictPort
) >"$scratch/frontend.log" 2>&1 &
frontend_pid=$!

ready=false
for _ in {1..30}; do
  if kill -0 "$backend_pid" "$frontend_pid" 2>/dev/null && curl -fsS "$HWM_TEST_URL/api/v1/equipment/HWM-01" >/dev/null 2>&1; then
    ready=true
    break
  fi
  sleep 1
done
if [[ "$ready" != true ]]; then
  cat "$scratch/backend.log" "$scratch/frontend.log" >&2
  exit 1
fi
cd "$project_dir/frontend"
npm run test:e2e
