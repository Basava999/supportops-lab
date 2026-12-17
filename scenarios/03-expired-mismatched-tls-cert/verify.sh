#!/usr/bin/env bash
# Scenario 03 verify: strict TLS curl succeeds, openssl s_client returns
# Verify return code: 0 (ok), and cert is valid for more than 14 days.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
code=$(tb 'curl -s -o /dev/null -w "%{http_code}" --max-time 5 --cacert /certs/ca.crt https://app.lab.internal/health' || true)
if [[ $code == 200 ]]; then ok "curl with CA verification -> HTTP $code"
else bad "curl with CA verification failed (HTTP ${code:-000})"; rc=1; fi

if tb 'echo | openssl s_client -connect app.lab.internal:443 -servername app.lab.internal -CAfile /certs/ca.crt -verify_hostname app.lab.internal -verify_return_error >/dev/null 2>&1'; then
  ok "openssl s_client verify_return_error + hostname check passed"
else
  bad "openssl s_client verification failed"
  rc=1
fi

if tb 'echo | openssl s_client -connect app.lab.internal:443 -servername app.lab.internal 2>/dev/null | openssl x509 -noout -checkend 1209600 >/dev/null 2>&1'; then
  ok "certificate valid for > 14 days"
else
  bad "certificate expires within 14 days or is already expired"
  rc=1
fi
exit "$rc"
