# Diagnosis log: Firewall blocks API port 8000

Ticket: SUP-1001. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Reproduce the customer symptom

- **Hypothesis:** End-to-end requests through nginx are failing at the upstream hop rather than at TLS or DNS.
- **Command:** `curl -sv --max-time 15 --cacert /certs/ca.crt https://app.lab.internal/health`
- **Output (excerpt):**

  ```text
  * Connected to app.lab.internal (172.30.1.10) port 443
  * SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / X25519 / RSASSA-PSS
  < HTTP/1.1 504 Gateway Time-out
  < X-Upstream: 172.30.2.12:8000, 172.30.2.11:8000
  ```

- **Conclusion:** DNS (`172.30.1.10`) and TLS succeeded. nginx tried both upstreams (`172.30.2.12:8000` and `172.30.2.11:8000`) and returned `504` (subsequent immediate requests hit `502` once nginx marked both upstreams failed for `fail_timeout=10s`).

## Step 2: Check nginx error logs

- **Hypothesis:** nginx will show whether the upstreams refused the connection or timed out.
- **Command:** `docker logs --since 2m supportops-nginx | grep -E "upstream timed out|no live upstreams"`
- **Output (excerpt):**

  ```text
  2026/12/17 15:21:33 [error] 30#30: *21 upstream timed out (110: Operation timed out) while connecting to upstream, client: 172.30.1.100, server: app.lab.internal, request: "GET /health HTTP/1.1", upstream: "http://172.30.2.12:8000/health", host: "app.lab.internal"
  2026/12/17 15:21:35 [error] 30#30: *21 upstream timed out (110: Operation timed out) while connecting to upstream, client: 172.30.1.100, server: app.lab.internal, request: "GET /health HTTP/1.1", upstream: "http://172.30.2.11:8000/health", host: "app.lab.internal"
  2026/12/17 15:21:35 [error] 30#30: *24 no live upstreams while connecting to upstream, client: 172.30.1.100, server: app.lab.internal, request: "GET /health HTTP/1.1", upstream: "http://api_backend/health", host: "app.lab.internal"
  ```

- **Conclusion:** `110: Operation timed out` while connecting (not `111: Connection refused`), pointing to silent packet drops or a dead host rather than a stopped listener.

## Step 3: Verify L3 reachability (ICMP) and TCP port reachability

- **Hypothesis:** Confirm whether the hosts are reachable at L3 and whether other ports on the same subnet work.
- **Command:** `ping -c 3 -W 2 api1.lab.internal` and `nc -zv -w 3` against `api1:8000`, `api2:8000`, and `db:5432`
- **Output (excerpt):**

  ```text
  3 packets transmitted, 3 received, 0% packet loss, time 2024ms
  nc: connect to api1.lab.internal (172.30.2.11) port 8000 (tcp) timed out: Operation now in progress
  nc: connect to api2.lab.internal (172.30.2.12) port 8000 (tcp) timed out: Operation now in progress
  Connection to db.lab.internal (172.30.2.20) 5432 port [tcp/postgresql] succeeded!
  ```

- **Conclusion:** L3 routing on `172.30.2.0/24` is healthy (0% ICMP loss, `db:5432` succeeds), isolating the problem specifically to TCP port `8000` on `api1` and `api2`.

## Step 4: Verify the API process is listening and healthy locally

- **Hypothesis:** Maybe the app bound only to `127.0.0.1` instead of `0.0.0.0`, or crashed.
- **Command:** `docker exec supportops-api1 ss -tlnp` and `docker exec supportops-api1 curl -s http://127.0.0.1:8000/whoami`
- **Output (excerpt):**

  ```text
  LISTEN 0      2048         0.0.0.0:8000       0.0.0.0:*    users:(("uvicorn",pid=1,fd=6))
  {"replica":"api1","hostname":"api1","time_utc":"2026-12-17T15:21:45+00:00"}
  ```

- **Conclusion:** Ruled out app crash and loopback-only binding. `uvicorn` is listening on `0.0.0.0:8000` and responds over `lo`. This also explains why `docker ps` still reported both replicas `(healthy)`.

## Step 5: Packet capture on api1 during a TCP connect attempt

- **Hypothesis:** If packets reach `api1`'s interface without a reply, a host firewall on `api1` is dropping them.
- **Command:** `tcpdump -nn -i any -c 6 'tcp port 8000 and host 172.30.2.100'` while running `nc -z -w 3 172.30.2.11 8000`
- **Output (excerpt):**

  ```text
  15:21:48.034972 eth0  In  IP 172.30.2.100.43142 > 172.30.2.11.8000: Flags [S], seq 4164833346, win 64240, options [mss 1460,sackOK,TS val 454906488 ecr 0,nop,wscale 7], length 0
  15:21:49.056793 eth0  In  IP 172.30.2.100.43142 > 172.30.2.11.8000: Flags [S], seq 4164833346, win 64240, options [mss 1460,sackOK,TS val 454907510 ecr 0,nop,wscale 7], length 0
  15:21:50.081018 eth0  In  IP 172.30.2.100.43142 > 172.30.2.11.8000: Flags [S], seq 4164833346, win 64240, options [mss 1460,sackOK,TS val 454908534 ecr 0,nop,wscale 7], length 0
  ```

- **Conclusion:** SYN packets arrive on `eth0`, and zero SYN-ACK or RST packets leave. A host-level firewall rule on `api1` is dropping inbound port `8000`.

## Step 6: Inspect iptables rules and packet counters

- **Hypothesis:** An `iptables` `DROP` rule exists on `INPUT` for `dpt:8000` with incrementing packet counters.
- **Command:** `iptables -L INPUT -n -v --line-numbers` in `supportops-api1` and `supportops-api2`
- **Output (excerpt):**

  ```text
  Chain INPUT (policy ACCEPT 99 packets, 9306 bytes)
  num   pkts bytes target     prot opt in     out     source               destination
  1       85  5020 DROP       6    --  !lo    *       0.0.0.0/0            0.0.0.0/0            tcp dpt:8000 /* SUP-1001 hardening */
  ```

  (On `api2`, rule 1 showed `57 pkts 3380 bytes`.)
- **Conclusion:** Confirmed. Rule `#1` in the `INPUT` chain on both replicas silently drops non-loopback TCP traffic to port `8000`.

## Conclusion

A host `iptables` `DROP` rule (`! -i lo -p tcp --dport 8000`) on both `api1` and `api2` silently blocked inbound traffic from nginx while allowing loopback Docker health checks to continue passing. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
