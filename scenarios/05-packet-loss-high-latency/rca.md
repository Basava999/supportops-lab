# RCA: Elevated latency and packet loss caused by tc netem qdisc on API interfaces

| Field | Value |
|-------|-------|
| Ticket | SUP-1005 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

Client requests to `https://app.lab.internal` experienced ~200ms–1.1s+ delays and intermittent timeouts because a `tc netem` queueing discipline (`loss 20% delay 200ms 30ms`) was active on the `172.30.2.x` network interface of both `api1` and `api2`. Deleting the root `netem` qdisc on both interfaces restored sub-millisecond RTT and `~15ms` HTTPS responses.

## Impact

- Measured ICMP RTT to `api1` increased from `< 1ms` to `202.4ms` average with `40%` loss (`20` pings) and `6.7%` loss (`mtr`).
- HTTPS `/whoami` TTFB ranged from `0.20s` to `1.65s`, and `/health` probes hit `3.21s` (`verify.sh`) or timed out at `5.00s` (`499` in nginx logs) when packet drops triggered TCP retransmissions.
- Duration in the verified lab cycle: 44 seconds (`15:23:18Z` fault verified to `15:24:02Z` fixed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 15:23:05Z–15:23:09Z | Baseline verification passed (`0%` loss, `avg=0ms`, `/health` in `0.016s`). |
| 15:23:09Z–15:23:10Z | `tc qdisc replace ... root netem loss 20% delay 200ms 30ms` applied to `api1` (`eth0`) and `api2` (`eth1`). |
| 15:23:11Z–15:23:18Z | `verify.sh` confirmed `netem` present, `192ms` avg RTT, and `/health` taking `3.207s`. |
| 15:23:18Z–15:24:00Z | Diagnosis ran `curl` timings, `ping`, `mtr`, `iperf3`, `tc qdisc show`, and correlated `nginx` vs `api1` logs. |
| 15:24:01Z–15:24:02Z | `tc qdisc del dev <iface> root` removed `netem` on `api1` and `api2`. |
| 15:24:02Z–15:24:06Z | Service verified healthy (`0%` loss, `avg=0ms`, `/health -> 200` in `0.015s`). |

## Root cause

A leftover traffic-shaping queueing discipline (`netem`) on each API container's application-network interface delayed outbound packets by `200ms +/- 30ms` and dropped `20%` of packets.

## Contributing factors

- Application-side latency histograms (`http_request_duration_seconds`, ~`1ms`) measure handler execution inside Python and do not include network transport delay or TCP retransmits.
- Container interface ordering differs per container (`eth1` on `api1` vs `eth0` on `api2`), making manual interface checks easy to mis-target if `eth0` is assumed.

## Resolution

Detected the `172.30.2.x` interface on each replica and ran `tc qdisc del dev <iface> root`, returning both interfaces to `qdisc noqueue`.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Rely on end-to-end synthetic probes (`ProbeSlow`) rather than app-internal latency alone | Detect | SRE |
| Audit or reset `tc qdisc` after chaos/network-emulation tests | Prevent | Platform Ops |

## Lessons learned

- When app logs report `1ms` duration while `nginx` logs report `200ms–5s` `upstream_time`, look immediately at the network path (`ping`, `mtr`, `tc qdisc show`).
- Never assume container interface names (`eth0` vs `eth1`); match by subnet/IP.
