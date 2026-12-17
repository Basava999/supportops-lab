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

- Measured ICMP RTT to `api1` increased from `< 1ms` to `201.7ms` average with `10%` loss (`20` pings) and `6.7%` loss (`mtr`).
- HTTPS `/whoami` TTFB ranged from `0.19s` to `1.16s`, and `/health` probes timed out at `5.00s` (`499` / `503`) when packet drops triggered TCP retransmissions.
- Duration in the verified lab cycle: 51 seconds (`13:25:10Z` fault active to `13:26:01Z` verified fixed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 13:25:05Z–13:25:08Z | Baseline verification passed (`0%` loss, `avg=0ms`, `/health` in `0.016s`). |
| 13:25:09Z–13:25:10Z | `tc qdisc replace ... root netem loss 20% delay 200ms 30ms` applied to `api1` (`eth1`) and `api2` (`eth0`). |
| 13:25:10Z–13:25:19Z | `verify.sh` confirmed `netem` present, `189ms` avg RTT, and `/health` timeout at `5.002s`. |
| 13:25:20Z–13:25:59Z | Diagnosis ran `curl` timings, `ping`, `mtr`, `iperf3`, `tc qdisc show`, and correlated `nginx` vs `api1` logs. |
| 13:25:59Z–13:26:00Z | `tc qdisc del dev <iface> root` removed `netem` on `api1` and `api2`. |
| 13:26:01Z–13:26:05Z | Service verified healthy (`0%` loss, `avg=0ms`, `/health -> 200` in `0.015s`). |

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
