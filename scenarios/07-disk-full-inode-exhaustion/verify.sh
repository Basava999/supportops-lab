#!/usr/bin/env bash
# Scenario 07 verify: /data blocks and inodes < 80% on both replicas, and POST /items
# returns 201 on api1, api2, and through nginx. Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
for c in supportops-api1 supportops-api2; do
  b_pct=$(docker exec "$c" df -P /data | awk 'NR==2 {gsub("%","",$5); print $5}')
  i_pct=$(docker exec "$c" df -Pi /data | awk 'NR==2 {gsub("%","",$5); print $5}')
  if [[ ${b_pct:-100} -lt 80 && ${i_pct:-100} -lt 80 ]]; then
    ok "$c /data blocks=${b_pct}% inodes=${i_pct}%"
  else
    bad "$c /data exhausted (blocks=${b_pct}% inodes=${i_pct}%)"
    rc=1
  fi
done

for target in http://api1.lab.internal:8000 http://api2.lab.internal:8000 https://app.lab.internal; do
  code=$(tb "curl -s -o /dev/null -w '%{http_code}' --max-time 5 --cacert /certs/ca.crt -H 'Content-Type: application/json' -d '{\"name\":\"verify07\",\"note\":\"ok\"}' $target/items" || true)
  if [[ $code == 201 ]]; then ok "POST $target/items -> $code"
  else bad "POST $target/items -> ${code:-000}"; rc=1; fi
done
exit "$rc"
