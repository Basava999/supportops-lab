#!/usr/bin/env bash
# Scenario 08 fix: stop stress-ng on api1 and recreate api2 to free leaked memory
# and clear its RestartCount.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Stopping stress-ng in api1 (SIGTERM first so parent reaps workers)"
docker exec supportops-api1 bash -c 'pkill -TERM -f "[s]tress-ng" 2>/dev/null || true'
sleep 1
if docker exec supportops-api1 pgrep -f "[s]tress-ng" >/dev/null 2>&1; then
  log "Recreating api1 to clear remaining/zombie worker processes"
  dc up -d --no-deps --force-recreate api1
fi

log "Recreating api2 to clear leaked memory and restart counter"
dc up -d --no-deps --force-recreate api2

for _ in $(seq 1 20); do
  if tb 'curl -fsS --max-time 2 http://api2.lab.internal:8000/health >/dev/null 2>&1'; then
    log "Fixed: api1 CPU idle and api2 memory healthy"
    exit 0
  fi
  sleep 1
done
log "api2 did not recover within 20s"
exit 1
