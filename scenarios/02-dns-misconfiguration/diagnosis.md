# Diagnosis log: DNS misconfiguration for db.lab.internal

Ticket: SUP-1002. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Compare stateless vs database-backed endpoints

- **Hypothesis:** Only endpoints that connect to `db.lab.internal` are failing.
- **Command:** `curl` `/whoami` and `/health` through `https://app.lab.internal`
- **Output (excerpt):**

  ```text
  < HTTP/1.1 200 OK
  {"replica":"api2","hostname":"api2","time_utc":"2026-12-17T15:22:12+00:00"}
  ---
  {"status":"degraded","db":"error","error":"connection timeout expired","replica":"api1"}
  http=503
  ```

- **Conclusion:** nginx and the API replicas are up, and `/health` fails specifically when connecting to the database (`connection timeout expired`).

## Step 2: Check API logs

- **Hypothesis:** API logs will confirm which DB hostname and error occurred.
- **Command:** `docker logs --since 2m supportops-api1 | grep -E "health check failed|error"`
- **Output (excerpt):**

  ```text
  {"ts": "2026-12-17T15:22:10.647+00:00", "level": "ERROR", "replica": "api1", "msg": "health check failed", "error": "connection timeout expired", "db_host": "db.lab.internal"}
  ```

- **Conclusion:** The app is attempting to reach `db.lab.internal` and timing out.

## Step 3: Compare connection by hostname vs direct PostgreSQL IP

- **Hypothesis:** If connecting directly by IP succeeds while connecting by hostname fails, the issue is DNS resolution rather than PostgreSQL or routing.
- **Command:** `nc -zv -w 3 db.lab.internal 5432; nc -zv -w 3 172.30.2.20 5432`
- **Output (excerpt):**

  ```text
  nc: connect to db.lab.internal (172.30.2.99) port 5432 (tcp) timed out: Operation now in progress
  Connection to 172.30.2.20 5432 port [tcp/postgresql] succeeded!
  ```

- **Conclusion:** Confirmed DNS fault: `db.lab.internal` resolved to `172.30.2.99` instead of PostgreSQL's real IP `172.30.2.20`.

## Step 4: Inspect `/etc/resolv.conf`, `nslookup`, `dig`, and CoreDNS logs

- **Hypothesis:** CoreDNS (`172.30.2.53`) is serving a stale or incorrect `A` record with a high TTL.
- **Command:** `cat /etc/resolv.conf`, `nslookup db.lab.internal 172.30.2.53`, `dig @172.30.2.53 db.lab.internal A`, `dig @172.30.2.53 lab.internal SOA +noall +answer`, and `docker logs --since 2m supportops-dns`
- **Output (excerpt):**

  ```text
  # /etc/resolv.conf: ExtServers: [172.30.2.53]
  db.lab.internal.        86400   IN      A       172.30.2.99
  lab.internal.           60      IN      SOA     ns.lab.internal. hostmaster.lab.internal. 1797520924 3600 600 604800 60
  [INFO] 172.30.2.11:37275 - 16533 "A IN db.lab.internal. udp 33 false 512" NOERROR qr,aa,rd 105 0.000174208s
  ```

- **Conclusion:** CoreDNS (`172.30.2.53`) is authoritative (`aa`) and returning `172.30.2.99` with an `86400`s (24-hour) TTL, whereas `supportops-postgres` is at `172.30.2.20`.

## Conclusion

CoreDNS served a misconfigured `A` record for `db.lab.internal` (`172.30.2.99` with an `86400`s TTL instead of `172.30.2.20` with a `60`s TTL), causing every database-backed API request to time out. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
