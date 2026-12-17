#!/usr/bin/env bash
# Scenario 01 evidence: run the diagnosis path and save real output.
# Order follows diagnosis.md: symptom -> path -> listener -> packets -> firewall.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

capture_tb "$f" "1. Reproduce the customer symptom" \
  'curl -sv --max-time 15 --cacert /certs/ca.crt https://app.lab.internal/health 2>&1 | grep -E "^(< HTTP|< X-Upstream|\* Connected|\* SSL connection)|504|Gateway"; echo "elapsed check:"; curl -s -o /dev/null -w "http=%{http_code} total=%{time_total}s\n" --max-time 15 --cacert /certs/ca.crt https://app.lab.internal/health'

capture_host "$f" "2. nginx error log (what the load balancer saw)" \
  bash -c 'docker logs --since 2m supportops-nginx 2>&1 | grep -E "upstream timed out|no live upstreams" | tail -n 4'

capture_tb "$f" "3. Is the host reachable at all? (ICMP)" 'ping -c 3 -W 2 api1.lab.internal'

capture_tb "$f" "4. Is the port reachable? (TCP connect test, plus a contrast port on the same subnet)" \
  'nc -zv -w 3 api1.lab.internal 8000; nc -zv -w 3 api2.lab.internal 8000; nc -zv -w 3 db.lab.internal 5432'

capture_host "$f" "5. Is the app listening? (inside api1)" docker exec supportops-api1 ss -tlnp

capture_host "$f" "6. Does the app answer locally? (inside api1, bypassing the network)" \
  bash -c 'docker exec supportops-api1 curl -s --max-time 3 http://127.0.0.1:8000/whoami; echo'

# 7. Packet capture: start tcpdump in api1's namespace, then send one SYN from the toolbox.
_capture_header "$f" "7. Packet capture on api1 while the toolbox connects" \
  "netns(supportops-api1)\$ tcpdump -nn -i any -c 6 'tcp port 8000 and host 172.30.2.100'   (while toolbox runs: nc -z -w 3 172.30.2.11 8000)"
docker rm -f sup01-tcpdump >/dev/null 2>&1 || true
docker run -d --name sup01-tcpdump --net container:supportops-api1 --cap-add NET_ADMIN --cap-add NET_RAW \
  "$TOOLBOX_IMAGE" timeout 12 tcpdump -nn -i any -c 6 'tcp port 8000 and host 172.30.2.100' >/dev/null
sleep 2
tb 'nc -z -w 3 172.30.2.11 8000' >/dev/null 2>&1 || true
docker wait sup01-tcpdump >/dev/null 2>&1 || true
docker logs sup01-tcpdump >>"$f" 2>&1
docker rm -f sup01-tcpdump >/dev/null 2>&1 || true
printf '# exit code: n/a (capture)\n\n' >>"$f"

capture_netns "$f" "8. Firewall rules and counters on api1" supportops-api1 'iptables -L INPUT -n -v --line-numbers'
capture_netns "$f" "9. Firewall rules and counters on api2" supportops-api2 'iptables -L INPUT -n -v --line-numbers'

capture_host "$f" "10. Container health as Docker sees it" \
  docker ps --filter name=supportops-api --format 'table {{.Names}}\t{{.Status}}'

log "Evidence written to $f"
