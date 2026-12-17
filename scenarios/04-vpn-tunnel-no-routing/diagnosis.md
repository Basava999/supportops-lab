# Diagnosis log: WireGuard VPN tunnel UP, remote LAN traffic not routed

Ticket: SUP-1004. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Verify tunnel state and `AllowedIPs` with `wg show`

- **Hypothesis:** The WireGuard handshake is healthy, so the failure is either in peer `AllowedIPs` (cryptokey routing) or in the kernel routing table.
- **Command:** `docker exec supportops-vpn-a wg show` and `docker exec supportops-vpn-b wg show`
- **Output (excerpt):**

  ```text
  --- vpn-a ---
  peer: uMf542PtMEBmcKN5tylldK4tyKOSEpRrpoWzeAfs+CA=
    endpoint: 172.30.10.20:51820
    allowed ips: 10.99.0.2/32
    latest handshake: 16 seconds ago
    transfer: 1.80 KiB received, 1.89 KiB sent

  --- vpn-b ---
  peer: k0rYOBq4d5rIYgqBM93Iez0biK3JFnIDIORHFJB0ORw=
    endpoint: 172.30.10.10:51820
    allowed ips: 10.99.0.1/32, 10.200.1.0/24
    latest handshake: 16 seconds ago
  ```

- **Conclusion:** Tunnel handshake is active (`16 seconds ago`), but `vpn-a`'s `allowed ips` lists only `10.99.0.2/32` and omits Site B's subnet `10.200.2.0/24`.

## Step 2: Contrast tunnel IP ping vs remote LAN ping

- **Command:** `ping -c 3 -W 2 10.99.0.2` and `ping -c 3 -W 2 -I 10.200.1.1 10.200.2.1`
- **Output (excerpt):**

  ```text
  --- 10.99.0.2 ping statistics ---
  3 packets transmitted, 3 received, 0% packet loss, time 2052ms
  rtt min/avg/max/mdev = 0.429/0.584/0.869/0.201 ms
  --- remote LAN ---
  3 packets transmitted, 0 received, 100% packet loss, time 2056ms
  ```

- **Conclusion:** The WireGuard tunnel data plane (`10.99.0.1 <-> 10.99.0.2`) works cleanly (`0.584ms` RTT), while `10.200.1.1 -> 10.200.2.1` suffers `100%` loss.

## Step 3: Inspect kernel routing table and `ip route get`

- **Command:** `ip route` and `ip route get 10.200.2.1 from 10.200.1.1` on `vpn-a`
- **Output (excerpt):**

  ```text
  default via 172.30.10.1 dev eth0
  10.99.0.0/24 dev wg0 proto kernel scope link src 10.99.0.1
  10.200.1.0/24 dev lan0 proto kernel scope link src 10.200.1.1
  172.30.10.0/24 dev eth0 proto kernel scope link src 172.30.10.10
  --- route get ---
  10.200.2.1 from 10.200.1.1 via 172.30.10.1 dev eth0 uid 0
  ```

- **Conclusion:** There is no route for `10.200.2.0/24 dev wg0`, so the kernel sends `10.200.2.1` packets out the default gateway (`172.30.10.1 dev eth0`) unencrypted instead of into `wg0` (`tcpdump -i wg0` confirms no remote-LAN traffic enters `wg0`). Even if a route existed, WireGuard would drop `10.200.2.0/24` packets without `10.200.2.0/24` in `AllowedIPs`.

## Conclusion

Site-to-site LAN traffic failed despite an active WireGuard handshake because `vpn-a` was missing `10.200.2.0/24` in both the peer's `AllowedIPs` (cryptokey routing table) and the Linux kernel routing table (`dev wg0`). See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
