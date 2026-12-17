# KB-1005: Slow API responses and timeouts caused by packet loss or network delay

**Applies to:** SupportOps API (`api1`, `api2`), Linux networking (`tc netem`)

## Symptoms

- Client requests take hundreds of milliseconds or time out (`5s`), with `nginx` reporting high `upstream_time` or `499`/`503`.
- Application logs (`duration_ms`) and `http_request_duration_seconds` still look fast (~`1ms`).
- `ping` and `mtr` show high RTT and non-zero packet loss to the backend IPs, while other hosts on the same subnet have `< 1ms` RTT and `0%` loss.

## Cause

Packet loss or artificial delay (`tc netem` queueing discipline, physical link degradation, or congested virtual NIC) on the backend's network interface forces TCP retransmissions and adds round-trip delay outside the application process.

## Resolution

1. Measure RTT and loss from the client/proxy tier to the affected backend and a healthy sibling on the same subnet:

   ```bash
   ping -c 20 -i 0.2 api1.lab.internal
   mtr -r -c 15 -n api1.lab.internal
   ```

2. Identify the interface carrying the application subnet (`172.30.2.x`) and inspect active queueing disciplines:

   ```bash
   ip -4 -o addr show
   tc qdisc show
   ```

3. Remove any unintended `netem` qdisc:

   ```bash
   tc qdisc del dev <iface> root
   ```

## Verification

```bash
tc qdisc show dev <iface>
ping -c 10 -i 0.2 api1.lab.internal
curl -s -o /dev/null -w "http=%{http_code} total=%{time_total}s\n" --cacert /certs/ca.crt https://app.lab.internal/health
```

Expected: no `netem` qdisc, `0% packet loss` with avg RTT `< 50ms`, and HTTP `200` in `< 0.5s`.

## Prevention

- Clean up any `tc netem` rules in automated teardown scripts after fault-injection or load testing.
- Detect the interface by IP prefix rather than assuming `eth0` on multi-homed containers.

## Monitoring

- **`ProbeSlow`** (`probe_duration_seconds{job="blackbox-http"} > 1` for 2m): catches end-to-end transport delay and retransmission stalls. Note that app-side **`HighLatency`** (`http_request_duration_seconds`) would **not** catch this because the handler inside Python still finishes in ~`1ms`.

## Related articles

- [KB-1001: API returns 504 after firewall change](../01-firewall-blocked-port/kb.md)
- [KB-1004: VPN tunnel up but traffic not routed](../04-vpn-tunnel-no-routing/kb.md)
