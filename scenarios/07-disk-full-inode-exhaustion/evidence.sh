#!/usr/bin/env bash
# Scenario 07 evidence: POST 507 failure -> API logs -> df -h -> df -i -> du -sh -> lsof +L1.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

# shellcheck disable=SC2016
capture_tb "$f" "1. Reproduce customer symptom (POST /items twice to hit both replicas)" \
  'for i in 1 2; do curl -s -w "\nhttp=%{http_code}\n" --max-time 5 --cacert /certs/ca.crt -H "Content-Type: application/json" -d "{\"name\":\"order-$i\",\"note\":\"test\"}" https://app.lab.internal/items; done'

# shellcheck disable=SC2016
capture_host "$f" "2. API logs showing audit write failure" \
  bash -c 'for c in supportops-api1 supportops-api2; do echo "--- $c ---"; docker logs --since 2m "$c" 2>&1 | grep "audit write failed" | tail -n 3; done'

# shellcheck disable=SC2016
capture_host "$f" "3. Disk space (df -h /data) vs inode usage (df -i /data) on both replicas" \
  bash -c 'for c in supportops-api1 supportops-api2; do echo "=== $c ==="; docker exec "$c" df -h /data; docker exec "$c" df -i /data; done'

capture_host "$f" "4. Why du -sh disagrees with df -h on api1 (and file count on api2)" \
  bash -c 'echo "--- api1 du -sh /data ---"; docker exec supportops-api1 du -sh /data; docker exec supportops-api1 ls -la /data; echo "--- api2 du -sh /data & file count ---"; docker exec supportops-api2 du -sh /data; docker exec supportops-api2 bash -c "ls /data/spool | wc -l"'

capture_host "$f" "5. Deleted-but-open files on api1 (lsof +L1)" \
  docker exec supportops-api1 lsof +L1 /data

log "Evidence written to $f"
