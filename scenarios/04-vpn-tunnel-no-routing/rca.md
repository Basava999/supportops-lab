# RCA: Cross-site VPN traffic blackholed despite active WireGuard handshake

| Field | Value |
|-------|-------|
| Ticket | SUP-1004 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

Cross-site traffic from `10.200.1.0/24` (`vpn-a`) to `10.200.2.0/24` (`vpn-b`) failed with 100% packet loss even though the WireGuard tunnel showed a recent handshake and `10.99.0.2` was reachable. `vpn-a` lacked `10.200.2.0/24` in both the WireGuard peer `AllowedIPs` and the Linux kernel route table (`dev wg0`); restoring both resolved the outage.

## Impact

- 100% packet loss for LAN-to-LAN traffic (`10.200.1.1 -> 10.200.2.1`).
- Tunnel-interface traffic (`10.99.0.1 -> 10.99.0.2`) remained operational (`0.584ms` RTT).
- Duration in the verified lab cycle: 22 seconds (`13:43:33Z` fault injected to `13:43:55Z` fixed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 13:43:28Z–13:43:33Z | Baseline verification passed (handshake active, tunnel ping and remote LAN ping passed). |
| 13:43:33Z | `10.200.2.0/24` removed from `vpn-a` `AllowedIPs` and `ip route`. |
| 13:43:33Z–13:43:40Z | `verify.sh` confirmed handshake and `10.99.0.2` ping still passed, while `10.200.2.1` ping failed. |
| 13:43:40Z–13:43:54Z | Diagnosis captured `wg show`, `ping` contrast, `ip route` / `ip route get`, and `tcpdump -i wg0`. |
| 13:43:55Z | Restored `allowed-ips 10.99.0.2/32,10.200.2.0/24` and `ip route replace 10.200.2.0/24 dev wg0`. |
| 13:43:55Z–13:44:00Z | Service verified healthy (`0%` loss on both tunnel and remote LAN). |

## Root cause

`vpn-a` omitted the remote LAN CIDR (`10.200.2.0/24`) from its WireGuard peer `AllowedIPs` and kernel routing table, causing `10.200.2.0/24` packets to egress via `eth0` instead of `wg0`.

## Contributing factors

- WireGuard tunnel health checks that test only `wg show` handshake age or the tunnel endpoint IP (`10.99.0.2`) pass even when remote LAN routing/cryptokey rules are broken.
- Updating `wg set` directly without `wg-quick` does not automatically update kernel routes (`ip route`), requiring both layers to stay aligned.

## Resolution

Updated the `vpn-a` WireGuard peer `allowed-ips` to include `10.200.2.0/24` and added `ip route replace 10.200.2.0/24 dev wg0`.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Monitor end-to-end reachability between remote LAN subnets (`10.200.1.1 -> 10.200.2.1`), not only handshake age | Detect | SRE |
| Manage site-to-site VPN configuration via declarative templates (`wg-quick` / IaC) that sync `AllowedIPs` and routes together | Prevent | Network Ops |

## Lessons learned

- WireGuard requires **both** a kernel route (`ip route ... dev wg0`) **and** matching `AllowedIPs` on the peer; fixing only one leaves traffic dropped.
- `ip route get <dest> from <src>` proves immediately which interface the kernel chose before packets ever reach the tunnel.
