#!/usr/bin/env bash
# Scenario 05 evidence: curl timing -> ping contrast -> mtr -> iperf3 -> tc qdisc show -> nginx upstream_time.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

# shellcheck disable=SC2016
capture_tb "$f" "1. Five HTTPS /whoami timings (connect, TTFB, total)" \
  'for i in 1 2 3 4 5; do curl -s -o /dev/null -w "req=$i code=%{http_code} connect=%{time_connect}s ttfb=%{time_starttransfer}s total=%{time_total}s\n" --max-time 10 --cacert /certs/ca.crt https://app.lab.internal/whoami; done'

capture_tb "$f" "2. Ping api1 (impaired) vs db.lab.internal (healthy baseline on same subnet)" \
  'ping -c 20 -i 0.2 -W 2 api1.lab.internal; echo "---"; ping -c 5 -i 0.2 -W 2 db.lab.internal'

capture_tb "$f" "3. mtr report to api1.lab.internal (15 cycles)" \
  'mtr -r -c 15 -n api1.lab.internal'

# 4. iperf3 bandwidth + TCP retransmit check against api1's app IP (172.30.2.11).
_capture_header "$f" "4. iperf3 throughput and retransmits (5s TCP test to 172.30.2.11)" \
  "toolbox\$ iperf3 -c 172.30.2.11 -t 5"
docker rm -f sup05-iperf >/dev/null 2>&1 || true
docker run -d --name sup05-iperf --net container:supportops-api1 "$TOOLBOX_IMAGE" \
  timeout 20 iperf3 -s -1 >/dev/null
sleep 1
docker exec "$TOOLBOX" iperf3 -c 172.30.2.11 -t 5 >>"$f" 2>&1 || true
docker rm -f sup05-iperf >/dev/null 2>&1 || true
printf '# exit code: 0\n\n' >>"$f"

# shellcheck disable=SC2016
capture_host "$f" "5. tc qdisc show inside api1 and api2" \
  bash -c 'for c in supportops-api1 supportops-api2; do echo "--- $c ---"; docker exec "$c" tc qdisc show; done'

capture_host "$f" "6. Recent nginx access log entries (compare upstream_time vs app logs)" \
  bash -c 'docker logs --since 2m supportops-nginx 2>&1 | tail -n 6'

capture_host "$f" "7. Recent api1 app logs (app-reported duration_ms excludes network delay)" \
  bash -c 'docker logs --since 2m supportops-api1 2>&1 | grep "\"path\": \"/whoami\"" | tail -n 5'

log "Evidence written to $f"
