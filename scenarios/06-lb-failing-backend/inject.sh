#!/usr/bin/env bash
# Scenario 06 fault: recreate api2 with a wrong DB_PASSWORD.
# api2 stays UP and answers /whoami with 200, so TCP/port checks pass,
# while /health returns 503 and /items returns 500.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Recreating api2 with wrong DB_PASSWORD (simulates partial config drift)"
API2_DB_PASSWORD=wrong-password-sup1006 dc up -d --no-deps --force-recreate api2

for _ in $(seq 1 20); do
  if tb 'curl -fsS --max-time 2 http://api2.lab.internal:8000/whoami >/dev/null 2>&1'; then
    log "Fault active: api2 is up (/whoami 200) and failing DB calls (/health 503, /items 500)"
    exit 0
  fi
  sleep 1
done
log "api2 did not come up in 20s"
exit 1
