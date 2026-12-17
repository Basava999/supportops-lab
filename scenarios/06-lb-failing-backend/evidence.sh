#!/usr/bin/env bash
# Scenario 06 evidence: curl loop on /items + /whoami -> nginx upstream logs -> direct replica /health -> docker ps + api2 logs.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

# shellcheck disable=SC2016
capture_tb "$f" "1. Loop 10 requests against /items showing HTTP status and X-Upstream header" \
  'for i in $(seq 1 10); do curl -sD - -o /dev/null --max-time 4 --cacert /certs/ca.crt https://app.lab.internal/items | tr -d "\r" | awk "tolower(\$0) ~ /^http\/|^x-upstream:/ {printf \"%s \", \$0} END {print \"\"}"; done'

capture_tb "$f" "2. Loop 6 requests against /whoami (why naive liveness checks pass)" \
  'for i in 1 2 3 4 5 6; do curl -s --max-time 3 --cacert /certs/ca.crt https://app.lab.internal/whoami; echo; done'

capture_host "$f" "3. nginx JSON access log showing upstream and upstream_status" \
  bash -c 'docker logs --since 2m supportops-nginx 2>&1 | grep "/items" | tail -n 10'

capture_tb "$f" "4. Direct /health checks to api1 vs api2 (bypassing nginx)" \
  'echo "--- api1:8000/health ---"; curl -s -w "\nhttp=%{http_code}\n" http://api1.lab.internal:8000/health; echo "--- api2:8000/health ---"; curl -s -w "\nhttp=%{http_code}\n" http://api2.lab.internal:8000/health'

capture_host "$f" "5. Docker container status (api2 marked unhealthy by Docker, ignored by nginx)" \
  docker ps --filter name=supportops-api --format 'table {{.Names}}\t{{.Status}}'

capture_host "$f" "6. api2 application logs showing authentication failure" \
  bash -c 'docker logs --tail 10 supportops-api2 2>&1'

log "Evidence written to $f"
