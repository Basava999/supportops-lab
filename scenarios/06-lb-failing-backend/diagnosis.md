# Diagnosis log: Load balancer routing to a failing backend

Ticket: SUP-1006. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Reproduce the intermittent 500s with `X-Upstream` headers

- **Hypothesis:** Only one of the two API replicas behind nginx is returning HTTP `500`.
- **Command:** `for i in $(seq 1 10); do curl -sD - -o /dev/null --cacert /certs/ca.crt https://app.lab.internal/items | ...; done`
- **Output (excerpt):**

  ```text
  HTTP/1.1 200 OK X-Upstream: 172.30.2.11:8000
  HTTP/1.1 500 Internal Server Error X-Upstream: 172.30.2.12:8000
  HTTP/1.1 200 OK X-Upstream: 172.30.2.11:8000
  HTTP/1.1 500 Internal Server Error X-Upstream: 172.30.2.12:8000
  ```

- **Conclusion:** Every request sent to `172.30.2.11:8000` (`api1`) returns `200 OK`, and every request sent to `172.30.2.12:8000` (`api2`) returns `500 Internal Server Error`.

## Step 2: Check `/whoami` across both replicas

- **Command:** `for i in 1 2 3 4 5 6; do curl -s --cacert /certs/ca.crt https://app.lab.internal/whoami; echo; done`
- **Output (excerpt):**

  ```text
  {"replica":"api2","hostname":"api2","time_utc":"2026-12-17T15:24:19+00:00"}
  {"replica":"api1","hostname":"api1","time_utc":"2026-12-17T15:24:19+00:00"}
  ```

- **Conclusion:** Both replicas are up and serving `/whoami` (`200 OK`). That explains why a naive process/port check (`ss` or `/whoami`) misses the fault.

## Step 3: Check nginx JSON access logs and direct replica `/health`

- **Command:** `docker logs --since 2m supportops-nginx | grep "/items"` and `curl` directly to `api1:8000/health` and `api2:8000/health`
- **Output (excerpt):**

  ```text
  {"time":"2026-12-17T15:24:19+00:00","remote":"172.30.1.100","host":"app.lab.internal","request":"GET /items HTTP/1.1","status":500,"bytes":27,"upstream":"172.30.2.12:8000","upstream_status":"500","request_time":0.010,"upstream_time":"0.011","ssl_protocol":"TLSv1.3"}
  --- api2:8000/health ---
  {"status":"degraded","db":"error","error":"connection failed: connection to server at \"172.30.2.20\", port 5432 failed: FATAL:  password authentication failed for user \"supportops\"","replica":"api2"}
  http=503
  ```

- **Conclusion:** `api1:8000/health` returns `200`, while `api2:8000/health` returns `503` with `password authentication failed for user "supportops"`.

## Step 4: Check `docker ps` and `api2` application logs

- **Command:** `docker ps --filter name=supportops-api` and `docker logs --tail 10 supportops-api2`
- **Output (excerpt):**

  ```text
  {"ts": "2026-12-17T15:24:19.486+00:00", "level": "ERROR", "replica": "api2", "msg": "list_items failed", "error": "connection failed: connection to server at \"172.30.2.20\", port 5432 failed: FATAL:  password authentication failed for user \"supportops\""}
  ```

- **Conclusion:** `api2` has an invalid `DB_PASSWORD`, while nginx keeps sending 50% of traffic to `api2` because `proxy_next_upstream` only retries on `error timeout` (not `http_500`) and open-source nginx does not poll `/health`.

## Conclusion

Replica `api2` (`172.30.2.12:8000`) was configured with an incorrect `DB_PASSWORD`, causing every database-backed call routed to it to return `500`/`503` while nginx kept it in rotation. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
