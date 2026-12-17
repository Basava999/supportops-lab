# KB-1002: API returns 503 due to DNS misconfiguration for db.lab.internal

**Applies to:** SupportOps API (`api1`, `api2`), CoreDNS (`lab.internal`), Linux DNS resolvers

## Symptoms

- `GET /health` returns `503 Service Unavailable` with `"error":"connection timeout expired"` while `GET /whoami` returns `200 OK`.
- `nc -zv 172.30.2.20 5432` succeeds, but `nc -zv db.lab.internal 5432` hangs or connects to the wrong IP.

## Cause

The authoritative DNS zone for `lab.internal` points `db.lab.internal` to the wrong IP address (or carries an overly long TTL that keeps stale records cached).

## Resolution

1. Check `/etc/resolv.conf` on the failing host to find the active nameserver (`172.30.2.53` via Docker's `127.0.0.11`).
2. Query the authoritative DNS server directly with `dig` and verify the `ANSWER` IP and TTL:

   ```bash
   dig @172.30.2.53 db.lab.internal A
   ```

3. Update `db IN A <correct-ip>` in the zone file, keep TTL low (e.g. `60`s), and increment the SOA serial so CoreDNS reloads it.

## Verification

```bash
dig @172.30.2.53 +noall +answer db.lab.internal
curl -fsS --cacert /certs/ca.crt https://app.lab.internal/health
```

Expected: `db.lab.internal. 60 IN A 172.30.2.20` and HTTP `200` `{"status":"ok","db":"ok",...}`.

## Prevention

- Store DNS zone files in version control and validate record targets and TTL bounds before deploying.
- Lower TTLs well ahead of planned database migrations (`60`s rather than `86400`s).

## Monitoring

- **`EndpointProbeFailed`** (`probe_success{job="blackbox-http"} == 0` for 1m): detects `/health` returning `503`.
- **`High5xxRate`** (`> 5%` 5xx for 2m): detects `/items` returning `500` and `/health` returning `503` across replicas.

## Related articles

- [KB-1001: API returns 504 after firewall change](../01-firewall-blocked-port/kb.md)
- [KB-1006: Intermittent 500 errors behind load balancer](../06-lb-failing-backend/kb.md)
