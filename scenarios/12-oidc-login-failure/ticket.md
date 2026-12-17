# Ticket SUP-1012: OIDC login redirects fail and API rejects valid bearer tokens

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1012 |
| Severity | Sev 1 (users cannot sign in or call authenticated endpoints) |
| Customer | Cobalt Payments (fictional) |
| Environment | Keycloak (`keycloak.lab.internal:8080`, realm `supportops`), API `/me` |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Maya, Identity Engineer |

## Reported symptom

"Users trying to sign in via OIDC get an `Invalid parameter: redirect_uri` error from
Keycloak before login even begins. In addition, users who already hold a fresh token
get `401 Unauthorized` (`token rejected`) from `https://app.lab.internal/me`, even though
the token hasn't expired."

## Business impact

All authenticated user logins and `/me` API calls fail.

## What the customer already tried

- Confirmed Keycloak discovery endpoint (`/.well-known/openid-configuration`) returns `200 OK`.
- Confirmed `alice` credentials still work at the token endpoint.

## Requested outcome

Fix both the OIDC redirect URI error at Keycloak and the `401` token rejection on the API,
and verify end-to-end authentication succeeds.

## Severity rationale

Authentication is broken across both login flow and token verification with no workaround.
