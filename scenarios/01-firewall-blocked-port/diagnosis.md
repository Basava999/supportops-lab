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
  < X-Upstream: 172.30.2.11:8000, 172.30.2.12:8000
  http=504 total=4.009995s
  ```

- **Conclusion:** DNS (`172.30.1.10`) and TLS succeeded. nginx tried both upstreams (`172.30.2.11:8000` and `172.30.2.12:8000`), hit the 2s `proxy_connect_timeout` twice (~4.01s total), and returned `504`.

## Step 2: Check nginx error logs

- **Hypothesis:** nginx will show whether the upstreams refused the connection or timed out.
- **Command:** `docker logs --since 2m supportops-nginx | grep -E "upstream timed out|no live upstreams"`
- **Output (excerpt):**

  ```text
  2026/12/17 13:22:15 [error] 31#31: *69 upstream timed out (110: Operation timed out) while connecting to upstream, client: 172.30.1.100, server: app.lab.internal, request: "GET /health HTTP/1.1", upstream: "http://172.30.2.11:8000/health", host: "app.lab.internal"
  2026/12/17 13:22:17 [error] 31#31: *69 upstream timed out (110: Operation timed out) while connecting to upstream, client: 172.30.1.100, server: app.lab.internal, request: "GET /health HTTP/1.1", upstream: "http://172.30.2.12:8000/health", host: "app.lab.internal"
  ```

- **Conclusion:** `110: Operation timed out` while connecting (not `111: Connection refused`), pointing to silent packet drops or a dead host rather than a stopped listener.

## Step 3: Verify L3 reachability (ICMP) and TCP port reachability

- **Hypothesis:** Confirm whether the hosts are reachable at L3 and whether other ports on the same subnet work.
- **Command:** `ping -c 3 -W 2 api1.lab.internal` and `nc -zv -w 3` against `api1:8000`, `api2:8000`, and `db:5432`
- **Output (excerpt):**

  ```text
  3 packets transmitted, 3 received, 0% packet loss, time 2004ms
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
  {"replica":"api1","hostname":"api1","time_utc":"2026-12-17T13:22:30+00:00"}
  ```

- **Conclusion:** Ruled out app crash and loopback-only binding. `uvicorn` is listening on `0.0.0.0:8000` and responds over `lo`. This also explains why `docker ps` still reported both replicas `(healthy)`.

## Step 5: Packet capture on api1 during a TCP connect attempt

- **Hypothesis:** If packets reach `api1`'s interface without a reply, a host firewall on `api1` is dropping them.
- **Command:** `tcpdump -nn -i any -c 6 'tcp port 8000 and host 172.30.2.100'` while running `nc -z -w 3 172.30.2.11 8000`
- **Output (excerpt):**

  ```text
  13:22:33.753176 eth1  In  IP 172.30.2.100.48394 > 172.30.2.11.8000: Flags [S], seq 121379478, win 64240, options [mss 1460,sackOK,TS val 447751630 ecr 0,nop,wscale 7], length 0
  13:22:34.785352 eth1  In  IP 172.30.2.100.48394 > 172.30.2.11.8000: Flags [S], seq 121379478, win 64240, options [mss 1460,sackOK,TS val 447752662 ecr 0,nop,wscale 7], length 0
  13:22:35.813106 eth1  In  IP 172.30.2.100.48394 > 172.30.2.11.8000: Flags [S], seq 121379478, win 64240, options [mss 1460,sackOK,TS val 447753690 ecr 0,nop,wscale 7], length 0
  ```

- **Conclusion:** SYN packets arrive on `eth1`, and zero SYN-ACK or RST packets leave. A host-level firewall rule on `api1` is dropping inbound port `8000`.

## Step 6: Inspect iptables rules and packet counters

- **Hypothesis:** An `iptables` `DROP` rule exists on `INPUT` for `dpt:8000` with incrementing packet counters.
- **Command:** `iptables -L INPUT -n -v --line-numbers` in `supportops-api1` and `supportops-api2`
- **Output (excerpt):**

  ```text
  Chain INPUT (policy ACCEPT 127 packets, 12016 bytes)
  num   pkts bytes target     prot opt in     out     source               destination
  1       85  5020 DROP       6    --  !lo    *       0.0.0.0/0            0.0.0.0/0            tcp dpt:8000 /* SUP-1001 hardening */
  ```

  (On `api2`, rule 1 showed `83 pkts 4900 bytes`.)
- **Conclusion:** Confirmed. Rule `#1` in the `INPUT` chain on both replicas silently drops non-loopback TCP traffic to port `8000`.

## Conclusion

A host `iptables` `DROP` rule (`! -i lo -p tcp --dport 8000`) on both `api1` and `api2` silently blocked inbound traffic from nginx while allowing loopback Docker health checks to continue passing. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
