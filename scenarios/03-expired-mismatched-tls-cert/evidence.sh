#!/usr/bin/env bash
# Scenario 03 evidence: curl -v TLS error -> curl -k (app ok) -> openssl s_client/x509 -> blackbox metric.
# Accepts optional output filename (defaults to diagnosis.txt).
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
name=${1:-diagnosis.txt}
f=$(evidence_file "$HERE" "$name")

# Give Prometheus + blackbox (10s scrape interval) time to observe the bad cert.
sleep 12

capture_tb "$f" "1. Strict HTTPS request (what the customer sees)" \
  'curl -sv --max-time 5 --cacert /certs/ca.crt https://app.lab.internal/health 2>&1 | grep -E "^\* (Connected|SSL|ALPN|Server certificate|subject|start date|expire date|issuer|SSL certificate|curl:)|HTTP/"'

capture_tb "$f" "2. Bypass verification (-k) to confirm backend health" \
  'curl -sk -w "\nhttp=%{http_code}\n" --max-time 5 https://app.lab.internal/health'

capture_tb "$f" "3. Inspect server certificate chain and verification result via openssl s_client" \
  'echo | openssl s_client -connect app.lab.internal:443 -servername app.lab.internal -CAfile /certs/ca.crt -verify_hostname app.lab.internal 2>&1 | grep -E "(CONNECTED|depth=|verify |Verify return code|subject=|issuer=|Verification error)"'

capture_tb "$f" "4. Parse certificate subject, dates and SANs vs current UTC clock" \
  'date -u; echo | openssl s_client -connect app.lab.internal:443 -servername app.lab.internal 2>/dev/null | openssl x509 -noout -subject -issuer -dates -ext subjectAltName'

capture_host "$f" "5. Prometheus blackbox probe_success and TLS days-to-expiry" \
  bash -c '
    unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY
    echo "--- probe_success ---"
    curl -fsS -G --data-urlencode "query=probe_success{job=\"blackbox-http\"}" http://127.0.0.1:9090/api/v1/query
    echo
    echo "--- tls_days_to_expiry ---"
    curl -fsS -G --data-urlencode "query=(probe_ssl_earliest_cert_expiry{job=\"blackbox-tls\"}-time())/86400" http://127.0.0.1:9090/api/v1/query
    echo
  '

log "Evidence written to $f"
