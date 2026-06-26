#!/usr/bin/env bash
set -euo pipefail
cp config/database.yml.docker config/database.yml
bundle exec rake db:migrate RAILS_ENV="${RAILS_ENV:-test}"
exec "$@"
