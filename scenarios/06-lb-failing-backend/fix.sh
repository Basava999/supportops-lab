#!/usr/bin/env bash
# Scenario 06 fix: recreate api2 without the overridden DB_PASSWORD so it uses
# the valid POSTGRES_PASSWORD from .env.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

unset API2_DB_PASSWORD
log "Recreating api2 with the valid DB_PASSWORD from .env"
dc up -d --no-deps --force-recreate api2

for _ in $(seq 1 20); do
  if tb 'curl -fsS --max-time 2 http://api2.lab.internal:8000/health >/dev/null 2>&1'; then
    log "Fixed: api2 /health returned 200"
    exit 0
  fi
  sleep 1
done
log "api2 did not recover within 20s"
exit 1
