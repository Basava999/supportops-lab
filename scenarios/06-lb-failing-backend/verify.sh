#!/usr/bin/env bash
# Scenario 06 verify: 10/10 requests to /items return 200, and /whoami reaches both
# api1 and api2. Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
fails=0
for i in $(seq 1 10); do
  code=$(tb 'curl -s -o /dev/null -w "%{http_code}" --max-time 4 --cacert /certs/ca.crt https://app.lab.internal/items' || true)
  if [[ $code != 200 ]]; then
    fails=$((fails + 1))
  fi
done
if [[ $fails -eq 0 ]]; then ok "10/10 GET /items returned 200"
else bad "$fails/10 GET /items failed (non-200)"; rc=1; fi

seen=$(tb 'for i in 1 2 3 4 5 6; do curl -fsS --max-time 3 --cacert /certs/ca.crt https://app.lab.internal/whoami; echo; done' 2>/dev/null || true)
if echo "$seen" | grep -q '"replica":"api1"' && echo "$seen" | grep -q '"replica":"api2"'; then
  ok "both api1 and api2 are serving traffic"
else
  bad "traffic is not reaching both api1 and api2"
  rc=1
fi
exit "$rc"
