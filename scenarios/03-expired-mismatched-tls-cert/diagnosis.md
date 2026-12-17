# Diagnosis log: Expired and mismatched TLS certificates

Ticket: SUP-1003. Output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt) (expired cert) and [`evidence/mismatch.txt`](evidence/mismatch.txt) (wrong CN/SAN variant).

## Step 1: Reproduce the strict TLS error and test with `-k`

- **Hypothesis:** The TLS handshake or certificate check is failing at nginx while the backend API is healthy.
- **Command:** `curl -sv --cacert /certs/ca.crt https://app.lab.internal/health` and `curl -sk https://app.lab.internal/health`
- **Output (excerpt from `diagnosis.txt`):**

  ```text
  * Connected to app.lab.internal (172.30.1.10) port 443
  * SSL certificate problem: certificate has expired
  --- with -k ---
  {"status":"ok","db":"ok","replica":"api1"}
  http=200
  ```

- **Conclusion:** Backend API and DB are healthy (`200` with `-k`). Strict TLS fails with `certificate has expired`. (In the wrong-CN/SAN variant in `mismatch.txt`, `curl` reports `SSL: no alternative certificate subject name matches target host name 'app.lab.internal'`.)

## Step 2: Inspect the certificate chain and SANs with `openssl s_client` and `x509`

- **Command:** `openssl s_client -connect app.lab.internal:443 -servername app.lab.internal -CAfile /certs/ca.crt -verify_hostname app.lab.internal` and `openssl x509 -noout -subject -issuer -dates -ext subjectAltName`
- **Output (excerpt from `diagnosis.txt`):**

  ```text
  verify error:num=10:certificate has expired
  Verify return code: 10 (certificate has expired)
  Thu Dec 17 13:26:31 UTC 2026
  subject=CN = app.lab.internal, O = SupportOps Lab
  issuer=O = SupportOps Lab, CN = SupportOps Lab Root CA
  notBefore=Nov 17 13:26:16 2025 GMT
  notAfter=Nov 17 13:26:16 2026 GMT
  ```

- **Output (excerpt from `mismatch.txt`):**

  ```text
  verify error:num=62:hostname mismatch
  Verify return code: 62 (hostname mismatch)
  subject=CN = legacy.example.com, O = SupportOps Lab
  X509v3 Subject Alternative Name:
      DNS:legacy.example.com
  ```

- **Conclusion:** In the primary case, `notAfter=Nov 17 13:26:16 2026 GMT` is 30 days in the past relative to `Dec 17 13:26:31 UTC 2026`. In the mismatch variant, the cert was issued for `legacy.example.com` without `DNS:app.lab.internal` in `subjectAltName`.

## Step 3: Check Prometheus blackbox metrics

- **Command:** Query `probe_success{job="blackbox-http"}` and `(probe_ssl_earliest_cert_expiry{job="blackbox-tls"}-time())/86400`
- **Output (excerpt from `diagnosis.txt`):**

  ```text
  probe_success{job="blackbox-http"} = "0"
  tls_days_to_expiry = "-30.00018291666552"
  ```

- **Conclusion:** Blackbox HTTP probe (`probe_success=0`) failed, and `blackbox-tls` reported `-30.0` days to expiry (already expired 30 days ago).

## Conclusion

nginx was serving a certificate whose `notAfter` date had passed 30 days prior (or, in the mismatch variant, lacked `DNS:app.lab.internal` in SANs), causing all strict TLS clients to abort the connection. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt), [`evidence/mismatch.txt`](evidence/mismatch.txt), and [`evidence/cycle.txt`](evidence/cycle.txt).
