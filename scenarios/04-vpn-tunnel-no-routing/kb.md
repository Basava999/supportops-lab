# KB-1004: Site-to-site VPN tunnel is UP, but remote subnet traffic is not routed

**Applies to:** WireGuard site-to-site VPN (`wg0`), Linux routing (`ip route`)

## Symptoms

- `wg show` reports a fresh `latest handshake` and active transfer counters.
- Pinging the tunnel peer IP (`10.99.0.2`) succeeds, but traffic between the remote LAN subnets (`10.200.1.1 -> 10.200.2.1`) times out with `100% packet loss`.
- `ip route get 10.200.2.1` shows the packet leaving `eth0` (default gateway) instead of `wg0`.

## Cause

WireGuard separates interface tunnel state from cryptokey routing (`AllowedIPs`) and Linux kernel routes (`ip route`). When a remote subnet CIDR is missing from either `AllowedIPs` or `ip route`, the tunnel stays UP while remote subnet traffic is routed out the WAN interface or silently dropped by WireGuard.

## Resolution

1. Inspect `wg show` on both peers and compare `allowed ips` with the expected remote LAN CIDRs:

   ```bash
   wg show
   ```

2. Check which route and interface the kernel selects for the remote subnet:

   ```bash
   ip route
   ip route get 10.200.2.1 from 10.200.1.1
   ```

3. Restore the missing CIDR in both WireGuard `allowed-ips` and the kernel routing table:

   ```bash
   wg set wg0 peer <peer-public-key> allowed-ips 10.99.0.2/32,10.200.2.0/24
   ip route replace 10.200.2.0/24 dev wg0
   ```

## Verification

```bash
wg show wg0
ping -c 3 -I 10.200.1.1 10.200.2.1
```

Expected: `allowed ips` includes `10.200.2.0/24` and `ping` returns `0% packet loss`.

## Prevention

- Use `wg-quick` or automation that derives kernel routes directly from `AllowedIPs`.
- Alert on cross-subnet reachability rather than only tunnel handshake timestamps.

## Monitoring

- **Mode A Compose gap noted:** The optional `vpn` profile containers sit on an isolated `vpn_wan` network and are not scraped by `blackbox-exporter`. In production, add an ICMP/TCP blackbox probe across the remote LAN CIDR (`EndpointProbeFailed` equivalent).

## Related articles

- [KB-1005: Slow API responses and timeouts caused by packet loss or network delay](../05-packet-loss-high-latency/kb.md)
- [KB-1001: API returns 504 after firewall change](../01-firewall-blocked-port/kb.md)
