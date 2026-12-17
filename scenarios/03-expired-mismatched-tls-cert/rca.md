# RCA: HTTPS outage caused by expired (or mismatched) nginx TLS certificate

| Field | Value |
|-------|-------|
| Ticket | SUP-1003 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

Clients failed to connect to `https://app.lab.internal` because nginx served an expired TLS certificate (`notAfter=Nov 17 13:26:16 2026 GMT`, 30 days past expiry). Replacing the certificate with a freshly issued certificate containing `DNS:app.lab.internal` and `DNS:lb.lab.internal` and reloading nginx restored service.

## Impact

- 100% of TLS-verifying clients failed to establish HTTPS connections (`Verify return code: 10 (certificate has expired)`).
- Duration in the verified lab cycle: 17 seconds (`13:26:17Z` fault verified to `13:26:34Z` fixed verified).
- A second tested variant (`mismatch.txt`) confirmed the same client failure (`Verify return code: 62 (hostname mismatch)`) when SANs omitted `app.lab.internal`.

## Timeline (UTC)

| Time | Event |
|------|-------|
| 13:26:14Z–13:26:15Z | Baseline verification passed (valid cert, > 14 days remaining, HTTP `200`). |
| 13:26:15Z–13:26:16Z | Expired certificate minted (`notAfter=Nov 17 13:26:16 2026 GMT`) and loaded by nginx. |
| 13:26:17Z–13:26:18Z | `verify.sh` confirmed `curl` TLS failure, `openssl` error 10, and `< 14` days remaining. |
| 13:26:18Z–13:26:31Z | Diagnosis captured `curl -sv`, `curl -sk` (`200`), `openssl s_client`/`x509`, and Prometheus blackbox metrics (`-30.0` days). |
| 13:26:32Z–13:26:33Z | Valid 365-day certificate minted (`notAfter=Dec 17 13:26:32 2027 GMT`) and nginx reloaded. |
| 13:26:33Z–13:26:34Z | Service verified healthy (`Verify return code: 0 (ok)`, HTTP `200`). |

## Root cause

nginx served a TLS certificate whose validity window had expired (and, in the mismatch test, a certificate whose SAN did not include `app.lab.internal`).

## Contributing factors

- Certificate replacement had no automated pre-reload check for `notAfter` (> 14 days) and `subjectAltName` match.
- `openssl s_client` checks chain trust and dates but ignores hostname mismatches unless `-verify_hostname` is explicitly passed.

## Resolution

Generated a new 365-day server certificate signed by the Lab Root CA with SANs `DNS:app.lab.internal,DNS:lb.lab.internal` and reloaded nginx (`nginx -s reload`).

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Alert via `TLSCertExpiringSoon` (< 14 days remaining) and `EndpointProbeFailed` | Detect | SRE |
| Validate `openssl x509 -checkend` and SANs before reloading nginx in CI/automation | Prevent | Platform Ops |

## Lessons learned

- Always inspect both `-dates` and `-ext subjectAltName`, and pass `-verify_hostname` when debugging with `openssl s_client`.
- `curl -sk` quickly proves whether the backend behind TLS is healthy while TLS verification is broken.
