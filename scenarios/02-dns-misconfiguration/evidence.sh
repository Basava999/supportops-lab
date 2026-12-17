#!/usr/bin/env bash
# Scenario 02 evidence: symptom -> API logs -> IP vs hostname -> resolv.conf -> nslookup/dig -> CoreDNS logs.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

capture_tb "$f" "1. Compare /whoami (no DB) vs /health (uses DB)" \
  'curl -sv --max-time 5 --cacert /certs/ca.crt https://app.lab.internal/whoami 2>&1 | grep -E "^(< HTTP|\{\"replica\")"; echo "---"; curl -s -w "\nhttp=%{http_code}\n" --max-time 5 --cacert /certs/ca.crt https://app.lab.internal/health'

capture_host "$f" "2. API logs (why /health failed)" \
  bash -c 'docker logs --since 2m supportops-api1 2>&1 | grep -E "health check failed|error" | tail -n 5'

capture_tb "$f" "3. Connect by hostname vs direct Postgres IP" \
  'nc -zv -w 3 db.lab.internal 5432; nc -zv -w 3 172.30.2.20 5432'

capture_host "$f" "4. Resolver config inside api1 and toolbox" \
  bash -c 'echo "--- api1 /etc/resolv.conf ---"; docker exec supportops-api1 cat /etc/resolv.conf; echo "--- toolbox /etc/resolv.conf ---"; docker exec supportops-toolbox cat /etc/resolv.conf'

capture_tb "$f" "5. nslookup against CoreDNS (172.30.2.53)" \
  'nslookup db.lab.internal 172.30.2.53'

capture_tb "$f" "6. dig A record and SOA (note bad IP and 86400s TTL)" \
  'dig @172.30.2.53 db.lab.internal A; echo "---"; dig @172.30.2.53 lab.internal SOA +noall +answer'

capture_host "$f" "7. CoreDNS query logs" \
  bash -c 'docker logs --since 2m supportops-dns 2>&1 | tail -n 15'

capture_host "$f" "8. Actual Postgres container IP on supportops-app" \
  docker inspect supportops-postgres --format "{{range \$k,\$v := .NetworkSettings.Networks}}{{\$k}}={{\$v.IPAddress}} {{end}}"

log "Evidence written to $f"
