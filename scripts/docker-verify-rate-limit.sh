#!/usr/bin/env bash
# Live smoke: third request should return 429 (run after docker-enable-rate-limit.sh).
set -euo pipefail

BASE="${BASE:-http://localhost:3000}"
for i in 1 2 3; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "${BASE}/projects.json")
  echo "request ${i}: HTTP ${code}"
  if [ "$i" -eq 3 ] && [ "$code" != "429" ]; then
    echo "expected 429 on request 3" >&2
    exit 1
  fi
done
echo "rate limit smoke OK"
