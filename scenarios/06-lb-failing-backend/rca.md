# RCA: ~50% HTTP 500 errors caused by bad DB_PASSWORD on replica api2

| Field | Value |
|-------|-------|
| Ticket | SUP-1006 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

Roughly half of all requests to `https://app.lab.internal/items` failed with `500 Internal Server Error` because `api2` was deployed with an incorrect `DB_PASSWORD` while `api1` had the valid credential. Recreating `api2` with the matching `.env` credential restored 100% `200 OK` responses.

## Impact

- 5 of 10 `/items` requests failed during verification (`500 Internal Server Error`) whenever nginx round-robined to `api2` (`172.30.2.12:8000`).
- `/whoami` remained `200 OK` across both replicas.
- Duration in the verified lab cycle: 9 seconds (`15:24:15Z` fault active to `15:24:24Z` fixed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 15:24:07Z–15:24:10Z | Baseline verification passed (`10/10` `/items` `200`, both `api1` and `api2` serving). |
| 15:24:11Z–15:24:15Z | `api2` recreated with `API2_DB_PASSWORD=wrong-password-sup1006`. |
| 15:24:15Z–15:24:18Z | `verify.sh` observed `5/10` `/items` failures while both replicas served `/whoami`. |
| 15:24:18Z–15:24:21Z | Diagnosis correlated `X-Upstream`, nginx logs, direct `/health`, and `api2` PostgreSQL auth failure logs. |
| 15:24:21Z–15:24:24Z | `api2` recreated with valid `.env` `POSTGRES_PASSWORD`; `/health` returned `200`. |
| 15:24:24Z–15:24:28Z | Service verified healthy (`10/10` `200`, both replicas serving). |

## Root cause

Configuration drift on `api2` (`DB_PASSWORD` mismatch) caused PostgreSQL to reject authentication from `api2` (`FATAL: password authentication failed for user "supportops"`).

## Contributing factors

- Open-source nginx (`max_fails=3 fail_timeout=10s` with `proxy_next_upstream error timeout`) uses passive TCP/timeout health checks only; HTTP `500` responses do not eject a backend or retry on another replica.
- Process-level checks (`/whoami`, TCP port `8000`) passed on `api2`, masking a dependency-level failure.

## Resolution

Removed the `API2_DB_PASSWORD` override and recreated `supportops-api2` from the shared `.env` secret, restoring valid PostgreSQL authentication.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Gate rollouts on deep `/health` checks (which verify DB connectivity) rather than `/whoami` or TCP-only probes | Prevent | Platform Ops |
| Alert on per-replica `High5xxRate` so one bad replica triggers immediate paging | Detect | SRE |

## Lessons learned

- Always log and inspect `$upstream_addr` and `$upstream_status` (or `X-Upstream`) when errors are intermittent behind a load balancer.
- Passive LB health checks do not automatically remove backends returning HTTP `500`.
