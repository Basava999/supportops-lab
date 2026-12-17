# RCA: 504 Gateway Timeout caused by host firewall rule blocking TCP port 8000

| Field | Value |
|-------|-------|
| Ticket | SUP-1001 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

All external requests to `https://app.lab.internal` failed with `504 Gateway Time-out` because an `iptables` `DROP` rule on TCP port `8000` was applied to non-loopback interfaces on both `api1` and `api2`. Removing the `DROP` rule on both replicas immediately restored `200 OK` responses.

## Impact

- 100% of external client requests through nginx failed with `504 Gateway Time-out` (followed by `502` once nginx marked both upstreams failed during `fail_timeout=10s`).
- Duration in the verified lab cycle: 43 seconds (`15:21:19Z` fault active to `15:22:02Z` verified fixed).
- Internal container health checks continued passing because they targeted `127.0.0.1:8000` over `lo`.

## Timeline (UTC)

| Time | Event |
|------|-------|
| 15:21:17Z–15:21:18Z | Baseline verification passed (`200 OK` on `/health`). |
| 15:21:18Z–15:21:19Z | Firewall rule (`! -i lo -p tcp --dport 8000 -j DROP`) added on `api1` and `api2`. |
| 15:21:19Z–15:21:30Z | `verify.sh` detected port `8000` unreachable and `504` on `/health`. |
| 15:21:31Z–15:21:59Z | Diagnosis captured `nginx` timeout logs, `tcpdump` SYN retransmits, and `iptables` counters (`85` / `57` dropped packets). |
| 15:21:59Z–15:22:00Z | `DROP` rule removed from `INPUT` chain on `api1` and `api2`. |
| 15:22:01Z–15:22:02Z | Service verified healthy (`200 OK`). |

## Root cause

A host firewall change added `iptables -A INPUT ! -i lo -p tcp --dport 8000 -j DROP` on both backend replicas, silently dropping all TCP SYNs arriving from the load balancer (`172.30.2.10`) and diagnostic hosts (`172.30.2.100`).

## Contributing factors

- Container-local health checks tested `127.0.0.1:8000` over loopback (`lo`), so `docker ps` reported both replicas as `(healthy)` even while external traffic timed out.
- Hardening was applied directly to the backend port without an explicit allow rule for the load-balancer subnet (`172.30.2.0/24`) or an external end-to-end synthetic check.

## Resolution

Deleted the offending `INPUT` rule `#1` (`tcp dpt:8000`) from both `supportops-api1` and `supportops-api2` via `iptables -D INPUT 1` (implemented idempotently in `fix.sh`), then verified TCP connectivity and `https://app.lab.internal/health` returning `200 OK`.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Require an external synthetic probe (`blackbox-exporter`) check in change validation, not only loopback container health checks | Detect | Platform Ops |
| Restrict backend port `8000` to the load-balancer IP/subnet (`-s 172.30.2.10/32` or security group reference) via reviewed IaC rather than ad-hoc host rules | Prevent | Security & Platform |
| Alert on `EndpointProbeFailed` so silent upstream timeouts page immediately | Detect | SRE |

## Lessons learned

- `Connection timed out` plus `0%` ICMP loss and an active `0.0.0.0:8000` listener points directly to a silent firewall `DROP` rule; checking `tcpdump` and `iptables -L -n -v` counters confirms it in seconds.
- Localhost health checks do not validate the network path used by customers.
