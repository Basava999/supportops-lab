# KB-1003: HTTPS clients fail with expired or mismatched TLS certificate

**Applies to:** nginx TLS termination (`app.lab.internal`), OpenSSL / `curl`, Prometheus `blackbox-exporter`

## Symptoms

- `curl` fails TLS handshake with `SSL certificate problem: certificate has expired` or `no alternative certificate subject name matches target host name`.
- `curl -k` (skipping certificate verification) still returns `200 OK`.
- `openssl s_client` returns `Verify return code: 10 (certificate has expired)` or `62 (hostname mismatch)`.

## Cause

The TLS certificate served by nginx is past its `notAfter` timestamp or does not list the requested hostname in its `Subject Alternative Name` (`subjectAltName`) extension.

## Resolution

1. Inspect the certificate actually being served over the wire (include `-servername` for SNI and `-verify_hostname` for SAN validation):

   ```bash
   echo | openssl s_client -connect app.lab.internal:443 -servername app.lab.internal -CAfile /certs/ca.crt -verify_hostname app.lab.internal
   echo | openssl s_client -connect app.lab.internal:443 -servername app.lab.internal 2>/dev/null | openssl x509 -noout -subject -issuer -dates -ext subjectAltName
   ```

2. Issue or deploy a valid certificate for `DNS:app.lab.internal,DNS:lb.lab.internal` (in the lab, `gen-certs.sh valid`) and reload nginx:

   ```bash
   docker exec supportops-nginx nginx -s reload
   ```

## Verification

```bash
curl -fsS --cacert /certs/ca.crt https://app.lab.internal/health
echo | openssl s_client -connect app.lab.internal:443 -servername app.lab.internal -CAfile /certs/ca.crt -verify_hostname app.lab.internal -verify_return_error
```

Expected: HTTP `200` and `Verify return code: 0 (ok)`.

## Prevention

- Automate certificate renewal well before the 14-day threshold.
- Add pre-reload validation checking `openssl x509 -checkend 1209600` and expected SANs.

## Monitoring

- **`TLSCertExpiringSoon`** (`(probe_ssl_earliest_cert_expiry{job="blackbox-tls"} - time()) / 86400 < 14` for 1m): catches expiring and expired certificates.
- **`EndpointProbeFailed`** (`probe_success{job="blackbox-http"} == 0` for 1m): catches both expired certificates and CN/SAN mismatches immediately.

## Related articles

- [KB-1012: OIDC login fails due to redirect URI or clock skew](../12-oidc-login-failure/kb.md)
