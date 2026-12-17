# Ticket SUP-1004: Site-to-site VPN tunnel is UP, but remote LAN traffic fails

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1004 |
| Severity | Sev 2 (cross-site subnet unreachable despite active tunnel) |
| Customer | Northwind Retail (fictional) |
| Environment | WireGuard gateways `vpn-a` (`10.99.0.1`, LAN `10.200.1.0/24`) and `vpn-b` (`10.99.0.2`, LAN `10.200.2.0/24`) |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Liam, Network Operations |

## Reported symptom

"Our site-to-site WireGuard tunnel between Site A (`vpn-a`) and Site B (`vpn-b`) shows
a recent handshake and we can ping the tunnel peer IP `10.99.0.2` from `vpn-a`. However,
hosts on Site A (`10.200.1.1`) cannot reach Site B's subnet (`10.200.2.1`) at all —
packets time out with 100% loss."

## Business impact

Branch-to-datacenter workloads cannot communicate over the private `10.200.x.0/24` subnets.

## What the customer already tried

- Ran `wg show` on `vpn-a` — sees a fresh `latest handshake` and non-zero transfer counters.
- Pinged the remote WireGuard endpoint `10.99.0.2` — replies normally.

## Requested outcome

Identify why LAN-to-LAN traffic (`10.200.1.1` -> `10.200.2.1`) is not traversing `wg0`,
restore routing, and confirm end-to-end reachability.

## Severity rationale

Cross-site subnet traffic is completely blocked with no workaround (Sev 2).
