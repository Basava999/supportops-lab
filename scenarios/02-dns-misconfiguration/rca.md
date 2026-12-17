# RCA: Service outage caused by incorrect DNS A record and excessive TTL for db.lab.internal

| Field | Value |
|-------|-------|
| Ticket | SUP-1002 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

Database-backed endpoints (`/health`, `/items`) failed with `503` and `500` because the authoritative CoreDNS zone for `lab.internal` pointed `db.lab.internal` to `172.30.2.99` (unallocated) with an `86400`s TTL instead of `172.30.2.20` with a `60`s TTL. Restoring the zone record with a bumped SOA serial resolved the outage within CoreDNS's 5-second reload window.

## Impact

- 100% of `/health` checks returned `503 Service Unavailable` and `/items` calls failed with `500`.
- Stateless endpoints (`/whoami`) continued returning `200 OK`.
- Duration in the verified lab cycle: 15 seconds (`15:22:08Z` fault active to `15:22:23Z` fixed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 15:22:02Z–15:22:03Z | Baseline verification passed (`db.lab.internal -> 172.30.2.20`, TTL `60`s, `/health -> 200`). |
| 15:22:03Z–15:22:08Z | Zone file updated with `db 86400 IN A 172.30.2.99`; CoreDNS reloaded. |
| 15:22:08Z–15:22:11Z | `verify.sh` confirmed bad IP (`172.30.2.99`), excessive TTL (`86400`s), and `/health -> 503`. |
| 15:22:11Z–15:22:19Z | Diagnosis isolated DNS using `nc` (IP vs name), `/etc/resolv.conf`, `nslookup`, `dig`, and CoreDNS logs. |
| 15:22:19Z–15:22:23Z | Clean zone restored with bumped SOA serial (`1797520939`); CoreDNS reloaded `172.30.2.20`. |
| 15:22:23Z–15:22:24Z | Service verified healthy (`200 OK`). |

## Root cause

The `db` `A` record in `/zones/lab.internal.db` was updated to an incorrect IP (`172.30.2.99`) and given a 24-hour TTL (`86400`s).

## Contributing factors

- No automated post-edit zone validation (`named-checkzone` or `dig` assertion against the live container IP) ran after the zone edit.
- Raising the TTL to `86400`s risks prolonging outages in caching resolvers or applications that cache DNS responses.

## Resolution

Restored `/zones/lab.internal.db` with `db IN A 172.30.2.20`, default `$TTL 60`, and a new SOA serial (`1797513843`) so CoreDNS automatically reloaded the zone.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Validate zone records against expected service IPs and enforce TTL <= 300s before reloading DNS | Prevent | Platform Ops |
| Alert on `EndpointProbeFailed` and `High5xxRate` for immediate detection of DB-layer DNS failures | Detect | SRE |

## Lessons learned

- Testing connectivity by raw IP (`nc -zv 172.30.2.20 5432`) alongside hostname (`nc -zv db.lab.internal 5432`) immediately separates DNS failures from database or firewall outages.
- Always bump the SOA serial when editing zone files so `reload` plugins and secondary servers pick up the change.
