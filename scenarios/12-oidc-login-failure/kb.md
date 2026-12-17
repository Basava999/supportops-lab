# KB-1012: OIDC login fails (redirect_uri mismatch) or API returns 401 on fresh JWT

**Applies to:** Keycloak (`supportops` realm), SupportOps API `/me`, OIDC / JWT validation

## Symptoms

- Browser/client redirect to Keycloak `/protocol/openid-connect/auth` fails with `400 Bad Request` and `Invalid parameter: redirect_uri`.
- Keycloak logs show `type="LOGIN_ERROR" ... error="invalid_redirect_uri"`.
- Calling `GET /me` with a freshly issued token returns `401 Unauthorized`: `token rejected: token not yet valid (iat/nbf in the future for this server's clock)`.

## Cause

Either the OIDC client's registered `redirectUris` in Keycloak does not match the `redirect_uri` sent by the application, or the resource server's system clock lags behind the identity provider's clock so `iat`/`nbf` appear to be in the future.

## Resolution

1. **For `invalid_redirect_uri` (`400`):** check Keycloak logs for the exact `redirect_uri` requested and update the client's `redirectUris`:

   ```bash
   docker logs --since 2m supportops-keycloak | grep -iE "redirect_uri|LOGIN_ERROR"
   # Update client redirectUris in Keycloak Admin or kcadm.sh to include https://app.lab.internal/callback
   ```

2. **For `token not yet valid` (`401`):** decode the JWT claims (`iat`, `nbf`, `exp`) and compare UTC clocks on both the API container and Keycloak:

   ```bash
   jwt-decode <access_token>
   docker exec supportops-api1 date -u
   docker exec supportops-keycloak date -u
   ```

3. Sync the host/container clock via NTP (in the lab, recreate `api1`/`api2` without `compose/docker-compose.skew.yml`).

## Verification

```bash
curl -s -o /dev/null -w "%{http_code}\n" "http://keycloak.lab.internal:8080/realms/supportops/protocol/openid-connect/auth?client_id=supportops-app&response_type=code&scope=openid&redirect_uri=https://app.lab.internal/callback"
curl -fsS --cacert /certs/ca.crt -H "Authorization: Bearer <token>" https://app.lab.internal/me
```

Expected: `200` on `/auth` and `200` with `{"replica":...,"user":"alice"}` on `/me`.

## Prevention

- Store realm/client configuration in version control (`compose/keycloak/realm-supportops.json`) and verify NTP sync across all hosts.
- Allow a modest leeway (`OIDC_LEEWAY_SECONDS=30`) for small jitter, never large enough to mask broken NTP.

## Monitoring

- **Mode A alert/gap noted:** `EndpointProbeFailed` monitors `/health` (unauthenticated), so it does not detect `/me` `401` spikes or Keycloak `400` login errors. Monitor `4xx` rates on `/me` (`http_requests_total{path="/me",status="401"}`) and `node_timex_offset_seconds` in production.

## Related articles

- [KB-1003: HTTPS clients fail with expired or mismatched TLS certificate](../03-expired-mismatched-tls-cert/kb.md)
- [KB-1002: API returns 503 due to DNS misconfiguration](../02-dns-misconfiguration/kb.md)
