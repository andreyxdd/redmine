#!/usr/bin/env bash
# Enable REST API + rate limiting in the running app container (same DB as server).
set -euo pipefail

MAX="${MAX:-2}"
PERIOD="${PERIOD:-60}"

docker compose exec app bundle exec rails runner "
  Setting.rest_api_enabled = '1'
  Setting.api_rate_limit_enabled = '1'
  Setting.api_rate_limit_max = ${MAX}
  Setting.api_rate_limit_period = ${PERIOD}
  puts \"rest_api_enabled=#{Setting.rest_api_enabled?} rate_limit max=${MAX} period=${PERIOD}\"
"
