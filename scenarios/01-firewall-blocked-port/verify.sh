#!/usr/bin/env bash
# Scenario 01 verify: both replicas accept TCP on 8000, and the public URL works.
# Exit 0 = healthy, 1 = fault present.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
for h in api1.lab.internal api2.lab.internal; do
  if tb "nc -z -w 3 $h 8000" >/dev/null 2>&1; then ok "$h:8000 accepts TCP connections"
  else bad "$h:8000 does not accept TCP connections"; rc=1; fi
done
code=$(tb 'curl -s -o /dev/null -w "%{http_code}" --max-time 8 --cacert /certs/ca.crt https://app.lab.internal/health' || true)
if [[ $code == 200 ]]; then ok "https://app.lab.internal/health -> $code"
else bad "https://app.lab.internal/health -> $code"; rc=1; fi
exit "$rc"
