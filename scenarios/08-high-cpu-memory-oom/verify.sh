#!/usr/bin/env bash
# Scenario 08 verify: no stress-ng running on api1, api2 RestartCount == 0,
# api2 cgroup memory usage < 70% of limit, and /health returns 200.
# Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
if docker exec supportops-api1 pgrep -f "[s]tress-ng" >/dev/null 2>&1; then
  bad "stress-ng is still running in api1"
  rc=1
else
  ok "no stress-ng process running in api1"
fi

restarts=$(docker inspect supportops-api2 --format '{{.RestartCount}}')
if [[ $restarts == "0" ]]; then ok "api2 RestartCount=0"
else bad "api2 RestartCount=$restarts (expected 0)"; rc=1; fi

mem_ratio=$(tb 'curl -fsS http://172.30.3.22:8000/metrics' 2>/dev/null | awk '
  /^app_memory_usage_bytes / {u=$2}
  /^app_memory_limit_bytes / {l=$2}
  END { if (l > 0) printf "%.2f", u/l; else print "0.00" }')
if awk "BEGIN {exit !($mem_ratio < 0.70)}"; then
  ok "api2 memory ratio=${mem_ratio} (< 0.70)"
else
  bad "api2 memory ratio=${mem_ratio} (>= 0.70)"
  rc=1
fi

code=$(tb 'curl -s -o /dev/null -w "%{http_code}" --max-time 5 --cacert /certs/ca.crt https://app.lab.internal/health' || true)
if [[ $code == 200 ]]; then ok "https://app.lab.internal/health -> $code"
else bad "https://app.lab.internal/health -> ${code:-000}"; rc=1; fi
exit "$rc"
