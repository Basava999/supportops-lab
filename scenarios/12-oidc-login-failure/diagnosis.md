# Diagnosis log: OIDC redirect URI mismatch and JWT clock skew

Ticket: SUP-1012. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Trace the OIDC `/auth` authorize request and check Keycloak logs (Part A)

- **Hypothesis:** Keycloak rejects the login redirect before presenting the login form because `redirect_uri` is not in the client's allowed list.
- **Command:** `curl -si "http://keycloak.lab.internal:8080/realms/supportops/protocol/openid-connect/auth?...&redirect_uri=https://app.lab.internal/callback"` and `docker logs --since 2m supportops-keycloak`
- **Output (excerpt):**

  ```text
  HTTP/1.1 400 Bad Request
              <p class="instruction">Invalid parameter: redirect_uri</p>
  --- keycloak logs ---
  2026-12-17 15:34:49,002 WARN  [org.keycloak.events] (executor-thread-1) type="LOGIN_ERROR", realmId="5c3ab905-31c1-4b10-b47c-4759000e2ba0", realmName="supportops", clientId="supportops-app", userId="null", ipAddress="172.30.2.100", error="invalid_redirect_uri", redirect_uri="https://app.lab.internal/callback"
  ```

- **Conclusion:** Confirmed Part A: Keycloak returned `400 Bad Request` (`invalid_redirect_uri`) because `supportops-app` no longer listed `https://app.lab.internal/callback` in `redirectUris`.

## Step 2: Decode the fresh JWT and call `GET /me` (Part B)

- **Hypothesis:** Even when a user obtains a valid token directly, the API rejects it because of claim mismatch or clock skew.
- **Command:** `jwt-decode <access_token>` and `curl -si --cacert /certs/ca.crt -H 'Authorization: Bearer <redacted>' https://app.lab.internal/me`
- **Output (excerpt):**

  ```text
  local now : 1797521691  (2026-12-17T15:34:51+00:00)
  iat       : 1797521691  (2026-12-17T15:34:51+00:00)  offset from now: +0s
  exp       : 1797521991  (2026-12-17T15:39:51+00:00)  offset from now: +300s
  --- GET /me ---
  HTTP/1.1 401 Unauthorized
  {"detail":"token rejected: token not yet valid (iat/nbf in the future for this server's clock): The token is not yet valid (iat)"}
  ```

- **Conclusion:** The token's `iss` (`http://keycloak.lab.internal:8080/realms/supportops`), `iat` (`+0s`), and `exp` (`+300s`) match the current UTC time (`15:34:51Z`), yet `api1` rejected it as `iat` in the future.

## Step 3: Compare system clocks and inspect `api1` logs

- **Command:** `date -u` inside `supportops-api1` vs `supportops-keycloak`, plus `docker logs --since 2m supportops-api1 | grep "token rejected"`
- **Output (excerpt):**

  ```text
  --- api1 python time & date ---
  api1 time.time() = 1797520792
  Thu Dec 17 15:19:52 UTC 2026
  --- keycloak date ---
  Thu Dec 17 03:34:53 PM UTC 2026
  --- api1 log ---
  {"ts": "2026-12-17T15:19:49.813+00:00", "level": "WARNING", "replica": "api1", "msg": "token rejected", "reason": "token not yet valid (iat/nbf in the future for this server's clock): The token is not yet valid (iat)", "server_time": 1797520789, "token_iat": 1797521689, "token_exp": 1797521989}
  ```

- **Conclusion:** Confirmed Part B: `api1`'s clock (`15:19:52 UTC` / `1797520792`) lagged 15 minutes behind Keycloak (`15:34:53 UTC`), causing `token_iat` (`1797521689`) to appear 900 seconds in the future with `OIDC_LEEWAY_SECONDS=0`.

## Conclusion

OIDC authentication failed at login due to an outdated `redirectUris` entry (`invalid_redirect_uri`) on Keycloak client `supportops-app`, and at API validation due to a `-15m` clock drift on `api1`/`api2` making fresh JWT `iat` timestamps appear in the future. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
