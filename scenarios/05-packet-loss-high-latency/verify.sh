#!/usr/bin/env bash
# Scenario 05 verify: no netem qdisc active, 0% ping loss with avg RTT < 50ms,
# and HTTPS /health completes in under 0.5s. Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
for c in supportops-api1 supportops-api2; do
  iface=$(docker exec "$c" ip -4 -o addr show | awk '$4 ~ /^172\.30\.2\./ {print $2; exit}')
  if docker exec "$c" tc qdisc show dev "$iface" | grep -q netem; then
    bad "$c dev $iface still has netem qdisc active"
    rc=1
  else
    ok "$c dev $iface has no netem qdisc"
  fi
done

ping_out=$(tb 'ping -c 10 -i 0.2 -W 2 api1.lab.internal' 2>&1 || true)
if echo "$ping_out" | grep -q '0% packet loss'; then
  avg_ms=$(echo "$ping_out" | awk -F'/' '/rtt|round-trip/ {printf "%.0f", $5}')
  if [[ -n $avg_ms && $avg_ms -lt 50 ]]; then
    ok "ping api1.lab.internal: 0% loss, avg=${avg_ms}ms"
  else
    bad "ping avg RTT too high (${avg_ms:-unknown}ms)"
    rc=1
  fi
else
  bad "ping api1.lab.internal reported packet loss"
  rc=1
fi

total=$(tb 'curl -s -o /dev/null -w "%{http_code}:%{time_total}" --max-time 5 --cacert /certs/ca.crt https://app.lab.internal/health' || true)
code=${total%%:*}
sec=${total#*:}
if [[ $code == 200 ]] && awk "BEGIN {exit !($sec < 0.5)}"; then
  ok "https://app.lab.internal/health -> $code in ${sec}s"
else
  bad "https://app.lab.internal/health -> $total (expected 200 in < 0.5s)"
  rc=1
fi
exit "$rc"
