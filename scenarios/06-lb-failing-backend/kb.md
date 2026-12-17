# KB-1006: Intermittent HTTP 500 errors behind load balancer due to one failing backend

**Applies to:** nginx load balancer, SupportOps API (`api1`, `api2`)

## Symptoms

- Roughly 50% of requests to `https://app.lab.internal/items` fail with `500 Internal Server Error`, while others succeed with `200 OK`.
- `/whoami` succeeds `100%` of the time across both replicas.
- `X-Upstream` header or nginx access logs show all `500` responses come from a single upstream IP (e.g. `172.30.2.12:8000`).

## Cause

One backend replica is unhealthy at the application/dependency layer (for example, wrong `DB_PASSWORD`), returning HTTP `500`/`503` while remaining TCP-reachable. Because open-source nginx only performs passive checks (`error timeout`), it continues routing half of traffic to the degraded replica.

## Resolution

1. Identify which upstream is returning `500` by looping requests with `-D -` or checking nginx logs:

   ```bash
   for i in $(seq 1 10); do
     curl -sD - -o /dev/null --cacert /certs/ca.crt https://app.lab.internal/items | tr -d '\r' | awk 'tolower($0) ~ /^http\/|^x-upstream:/ {printf "%s ", $0} END {print ""}'
   done
   ```

2. Bypass the load balancer and query `/health` directly on each replica, then inspect the failing replica's logs:

   ```bash
   curl -s http://api2.lab.internal:8000/health
   docker logs --tail 20 supportops-api2
   ```

3. Fix the configuration/secret drift on the failing replica (in the lab, recreate `api2` with the valid `.env` password) and confirm `/health` returns `200`.

## Verification

```bash
for i in $(seq 1 10); do curl -s -o /dev/null -w "%{http_code}\n" --cacert /certs/ca.crt https://app.lab.internal/items; done
```

Expected: 10 consecutive `200` responses and both `api1` and `api2` returned by `/whoami`.

## Prevention

- Use a shared secret source across all replicas and validate `/health` (deep dependency check) before placing a replica in service.
- Where supported by the load balancer, configure active HTTP `/health` checks to drain failing backends automatically.

## Monitoring

- **`High5xxRate`** (`> 5%` 5xx per `replica` for 2m): isolates the exact failing replica (`replica="api2"`).
- **`EndpointProbeFailed`** (`probe_success{job="blackbox-http"} == 0` for 1m): fires intermittently or continuously when probes hit the broken replica's `/health` (`503`).

## Related articles

- [KB-1002: API returns 503 due to DNS misconfiguration](../02-dns-misconfiguration/kb.md)
- [KB-1010: Kubernetes Service or Ingress returns 503](../10-k8s-service-ingress-misrouting/kb.md)
