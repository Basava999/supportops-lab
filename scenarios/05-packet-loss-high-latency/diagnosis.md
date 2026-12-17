# Diagnosis log: Packet loss and high latency on API interfaces

Ticket: SUP-1005. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Measure client-facing request timings

- **Hypothesis:** End-to-end latency is elevated even on trivial requests like `/whoami`.
- **Command:** `curl` loop measuring `time_connect`, `time_starttransfer`, `time_total` on `https://app.lab.internal/whoami`
- **Output (excerpt):**

  ```text
  req=1 code=200 connect=0.001453s ttfb=1.646668s total=1.646762s
  req=2 code=200 connect=0.003767s ttfb=0.408344s total=0.408424s
  req=3 code=200 connect=0.001465s ttfb=0.219531s total=0.219779s
  ```

- **Conclusion:** TCP connect to nginx (`connect=~1.5ms`) is fast, while time-to-first-byte (`ttfb=0.20s–1.65s`) is slow and variable, isolating the delay to the nginx-to-API hop or the API itself.

## Step 2: Compare ICMP ping to api1 vs a healthy baseline host on the same subnet

- **Hypothesis:** If ICMP to `api1` shows high RTT and packet loss while `db.lab.internal` on `172.30.2.0/24` is fast, the fault is network-level on the API containers.
- **Command:** `ping -c 20 -i 0.2 -W 2 api1.lab.internal` and `ping -c 5 -i 0.2 -W 2 db.lab.internal`
- **Output (excerpt):**

  ```text
  --- api1.lab.internal ping statistics ---
  20 packets transmitted, 12 received, 40% packet loss, time 3833ms
  rtt min/avg/max/mdev = 171.103/202.366/227.320/19.129 ms, pipe 2
  --- db.lab.internal ping statistics ---
  5 packets transmitted, 5 received, 0% packet loss, time 810ms
  rtt min/avg/max/mdev = 0.074/0.137/0.292/0.078 ms
  ```

- **Conclusion:** `api1` has `~202ms` average RTT and `40%` loss in this sample, while `db.lab.internal` on the same bridge has `0.137ms` RTT and `0%` loss. This rules out the bridge/host network as a whole and narrows it to the API endpoints.

## Step 3: Check hop-by-hop loss and latency with `mtr` and throughput with `iperf3`

- **Command:** `mtr -r -c 15 -n api1.lab.internal` and `iperf3 -c 172.30.2.11 -t 5`
- **Output (excerpt):**

  ```text
  HOST: toolbox                     Loss%   Snt   Last   Avg  Best  Wrst StDev
    1.|-- 172.30.2.11                6.7%    15  213.2 209.7 187.5 228.3  11.8

  [  5]   0.00-5.01   sec  74.0 MBytes   124 Mbits/sec    1             sender
  [  5]   0.00-7.60   sec  74.0 MBytes  81.7 Mbits/sec                  receiver
  ```

- **Conclusion:** `mtr` confirms direct-hop delay (`209.7ms` avg) and loss (`6.7%` over 15 probes) on `172.30.2.11`. `iperf3` shows TCP throughput of `124 Mbits/sec` (sender, `1` retransmit) / `81.7 Mbits/sec` (receiver), throttled well below normal bridge speeds by the ~200ms RTT BDP limit.

## Step 4: Compare nginx `upstream_time` vs API app logs and check `tc qdisc`

- **Hypothesis:** Linux traffic control (`tc netem`) is shaping/dropping packets on the API containers' `172.30.2.x` interface.
- **Command:** `docker logs supportops-nginx`, `docker logs supportops-api1`, and `docker exec <c> tc qdisc show`
- **Output (excerpt):**

  ```text
  # nginx:
  {"time":"2026-12-17T15:23:22+00:00","request":"GET /whoami HTTP/1.1","status":200,"upstream":"172.30.2.11:8000","request_time":0.902,"upstream_time":"0.902"}
  # api1 app log:
  {"ts": "2026-12-17T15:23:20.864+00:00", "level": "INFO", "replica": "api1", "msg": "request", "method": "GET", "path": "/whoami", "status": 200, "duration_ms": 0.7}
  # tc qdisc show:
  --- supportops-api1 ---
  qdisc netem 8004: dev eth0 root refcnt 9 limit 1000 delay 200ms  30ms loss 20% seed 8502105101303527073
  --- supportops-api2 ---
  qdisc netem 8005: dev eth1 root refcnt 9 limit 1000 delay 200ms  30ms loss 20% seed 13484571226828502190
  ```

- **Conclusion:** App processing took `0.7ms`, while nginx waited `0.902s` (and up to `5.001s` with `499` client timeouts on dropped packets). `tc qdisc show` confirms `netem delay 200ms 30ms loss 20%` on both replicas' `172.30.2.x` interfaces (`eth0` on `api1`, `eth1` on `api2`).

## Conclusion

A `tc netem` queueing discipline (`delay 200ms 30ms loss 20%`) on the `app`-network interface of both `api1` and `api2` injected ~200ms latency and packet loss, explaining why app-internal timings looked normal (`~0.7ms`) while client requests stalled. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
