# RCA: OIDC login and token validation failures (redirect URI mismatch and clock skew)

| Field | Value |
|-------|-------|
| Ticket | SUP-1012 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

OIDC authentication failed in two stages: Keycloak rejected `/auth` redirects (`400 invalid_redirect_uri`) because client `supportops-app` listed `https://old.lab.internal/callback`, and the API rejected fresh bearer tokens (`401 token not yet valid (iat)`) because `api1`/`api2` clocks were skewed `-15` minutes behind UTC. Restoring the callback URL and removing the clock skew restored authentication.

## Impact

- 100% of OIDC login redirects and `/me` authenticated API calls failed.
- Unauthenticated endpoints (`/health`, `/whoami`) were unaffected.
- Duration in the verified lab cycle: 12 seconds (`13:50:57Z` fault active to `13:51:09Z` fixed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 13:50:46Z–13:50:48Z | Baseline verification passed (`200` on `/auth` and `/me` for `alice`). |
| 13:50:48Z–13:50:57Z | Keycloak `redirectUris` changed to `https://old.lab.internal/callback`; `api1`/`api2` recreated with `-15m` clock skew (`libfaketime`). |
| 13:50:57Z–13:50:58Z | `verify.sh` confirmed `/auth -> 400` and `/me -> 401` (`token not yet valid (iat)`). |
| 13:50:58Z–13:51:01Z | Diagnosis captured `400` redirect trace, Keycloak `invalid_redirect_uri` log, `jwt-decode` claims, `401` response, and 15-minute `date -u` drift. |
| 13:51:01Z–13:51:09Z | Restored `https://app.lab.internal/callback` in Keycloak and recreated `api1`/`api2` synced to true UTC. |
| 13:51:09Z–13:51:10Z | Service verified healthy (`200` on `/auth` and `/me`). |

## Root cause

1. Client `supportops-app` in Keycloak had a stale `redirectUris` entry (`https://old.lab.internal/callback`).
2. `api1` and `api2` ran with a 15-minute clock offset behind Keycloak (`1797514560` vs `1797515459`) while `OIDC_LEEWAY_SECONDS` was `0`.

## Contributing factors

- Client redirect URI changes were not verified against a live `/auth` smoke check.
- `OIDC_LEEWAY_SECONDS=0` leaves zero tolerance for minor NTP drift, though a 15-minute drift exceeds any safe leeway (`30–60s`) and requires NTP remediation.

## Resolution

Updated `redirectUris` on `supportops-app` to `["https://app.lab.internal/callback"]` and recreated `api1`/`api2` without the `docker-compose.skew.yml` clock override.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Enforce NTP/chrony sync monitoring across all compute hosts (`node_timex_offset_seconds`) | Detect & Prevent | Platform Ops |
| Validate Keycloak client `redirectUris` in exported realm config via CI | Prevent | Security |
| Configure a small JWT clock leeway (`30`s) for sub-minute jitter while alerting on larger drift | Mitigate | Application |

## Lessons learned

- Decoding a failing JWT (`iat`, `nbf`, `exp`) and comparing it against `date -u` on both the IdP and resource server immediately exposes clock skew.
- When `/auth` fails with `400`, check the IdP event logs (`error="invalid_redirect_uri"`) rather than only API logs, because the request never reaches the API.
