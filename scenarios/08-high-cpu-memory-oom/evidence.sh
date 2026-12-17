#!/usr/bin/env bash
# Scenario 08 evidence: docker stats -> top/vmstat/ps -> docker inspect RestartCount -> dmesg OOM -> Prometheus cgroup ratio.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

capture_host "$f" "1. Container CPU and memory snapshot (docker stats --no-stream)" \
  docker stats --no-stream supportops-api1 supportops-api2

capture_host "$f" "2. Process and VM stats inside api1 (top, vmstat, ps by CPU)" \
  bash -c 'docker exec supportops-api1 top -b -n 1 | head -n 18; echo "--- vmstat ---"; docker exec supportops-api1 vmstat 1 3; echo "--- ps ---"; docker exec supportops-api1 ps aux --sort=-%cpu | head -n 8'

capture_host "$f" "3. Memory-heavy processes and RestartCount on api2" \
  bash -c 'docker exec supportops-api2 ps aux --sort=-%mem | head -n 8; echo "--- docker inspect ---"; docker inspect supportops-api2 --format "RestartCount={{.RestartCount}} Status={{.State.Status}} OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}"'

capture_host "$f" "4. Kernel OOM killer evidence (dmesg)" \
  docker run --rm --privileged "$TOOLBOX_IMAGE" bash -c "dmesg | grep -iE 'oom|killed process|out of memory' | tail -n 15"

# Wait one scrape interval so Prometheus sees the 180 MiB allocation on api2.
sleep 11
capture_host "$f" "5. Prometheus app_memory_usage_bytes / app_memory_limit_bytes (Grafana panel query)" \
  bash -c '
    unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY
    curl -fsS -G --data-urlencode "query=app_memory_usage_bytes / app_memory_limit_bytes" http://127.0.0.1:9090/api/v1/query
    echo
  '

log "Evidence written to $f"
