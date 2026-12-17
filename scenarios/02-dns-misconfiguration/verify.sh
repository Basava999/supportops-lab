#!/usr/bin/env bash
# Scenario 02 verify: db.lab.internal resolves to 172.30.2.20 with TTL <= 300,
# and /health returns 200. Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
ip=$(tb 'dig @172.30.2.53 +short db.lab.internal' 2>/dev/null || true)
# shellcheck disable=SC2016
ttl=$(tb 'dig @172.30.2.53 +noall +answer db.lab.internal | awk "{print \$2}"' 2>/dev/null || true)

if [[ $ip == "172.30.2.20" ]]; then ok "db.lab.internal -> $ip"
else bad "db.lab.internal -> '${ip:-empty}' (expected 172.30.2.20)"; rc=1; fi

if [[ $ttl =~ ^[0-9]+$ && $ttl -le 300 ]]; then ok "db.lab.internal TTL=${ttl}s (<= 300s)"
else bad "db.lab.internal TTL='${ttl:-unknown}' (expected <= 300s)"; rc=1; fi

code=$(tb 'curl -s -o /dev/null -w "%{http_code}" --max-time 5 --cacert /certs/ca.crt https://app.lab.internal/health' || true)
if [[ $code == 200 ]]; then ok "https://app.lab.internal/health -> $code"
else bad "https://app.lab.internal/health -> $code"; rc=1; fi
exit "$rc"
