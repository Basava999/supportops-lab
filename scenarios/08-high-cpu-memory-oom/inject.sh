#!/usr/bin/env bash
# Scenario 08 fault:
#   api1: saturate its 1.0-CPU quota with stress-ng
#   api2: trigger a real cgroup OOM kill via /debug/leak, wait for Docker's
#         restart policy to bring api2 back, then leak 180 MiB so memory sits
#         above 80% of the 256 MiB limit for inspection and Prometheus alerts.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Starting CPU load (stress-ng --cpu 2) inside api1"
docker exec -d supportops-api1 stress-ng --temp-path /tmp --cpu 2 --timeout 300s

log "Triggering OOM kill on api2 via /debug/leak"
for i in $(seq 1 10); do
  if ! tb 'curl -fsS --max-time 5 -X POST "http://api2.lab.internal:8000/debug/leak?mb=60"' >/dev/null 2>&1; then
    log "api2 dropped connection on leak call #$i (OOM killed)"
    break
  fi
  sleep 1
done

log "Waiting for Docker to restart api2 (RestartCount >= 1)..."
for _ in $(seq 1 25); do
  rc_cnt=$(docker inspect supportops-api2 --format '{{.RestartCount}}' 2>/dev/null || echo 0)
  if [[ $rc_cnt -ge 1 ]] && tb 'curl -fsS --max-time 2 http://api2.lab.internal:8000/whoami >/dev/null 2>&1'; then
    break
  fi
  sleep 1
done

log "Leaking 170 MiB in chunks on restarted api2 so memory stays near 256 MiB limit without a second OOM"
for mb in 50 50 50 20; do
  tb "curl -fsS --max-time 5 -X POST \"http://api2.lab.internal:8000/debug/leak?mb=$mb\"" >/dev/null
done
log "Fault active."
