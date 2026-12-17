# KB-1001: API returns 504 Gateway Timeout after firewall or security group change

**Applies to:** SupportOps API (`api1`, `api2`), nginx load balancer, Linux `iptables` / cloud Security Groups

## Symptoms

- Clients receive `504 Gateway Time-out` from `https://app.lab.internal`.
- `nginx` error log shows `upstream timed out (110: Operation timed out) while connecting to upstream`.
- `ping` to backend servers succeeds, `ss -tlnp` shows `uvicorn` listening on `0.0.0.0:8000`, and `docker ps` shows `(healthy)`.
- `nc -zv <backend> 8000` times out (no `Connection refused`).

## Cause

An inbound firewall rule (`iptables` `DROP`) or missing cloud Security Group ingress rule silently drops TCP SYN packets on port `8000` arriving from outside the host, while loopback (`127.0.0.1`) health checks continue to pass.

## Resolution

1. Confirm whether packets reach the backend and whether a `DROP` rule counter is incrementing:

   ```bash
   iptables -L INPUT -n -v --line-numbers
   ```

2. Remove the unintended `DROP` rule on port `8000` (or add the missing Security Group ingress rule from the load balancer):

   ```bash
   iptables -D INPUT <rule-number>
   ```

3. If restricted access is desired, allow the load-balancer subnet explicitly before any drop rule:

   ```bash
   iptables -I INPUT -s 172.30.2.0/24 -p tcp --dport 8000 -j ACCEPT
   ```

## Verification

From the toolbox or load balancer, confirm TCP handshake and HTTPS response:

```bash
nc -zv -w 3 api1.lab.internal 8000
curl -fsS --cacert /certs/ca.crt https://app.lab.internal/health
```

Expected: `Connection to api1.lab.internal ... succeeded!` and `{"status":"ok","db":"ok",...}`.

## Prevention

- Manage firewall and Security Group rules through reviewed code (Terraform / configuration management) rather than manual host edits.
- Never validate a firewall change using only `127.0.0.1` health checks; always run an end-to-end check from the load balancer tier.

## Monitoring

- **`EndpointProbeFailed`** (`probe_success{job="blackbox-http"} == 0` for 1m): catches this immediately because `blackbox-exporter` probes `https://app.lab.internal/health` over the network.
- **`InstanceDown`** (`up == 0` for 1m): also fires if a firewall rule blocks Prometheus from scraping `/metrics` on port `8000`.

## Related articles

- [AWS Security Group variant (`aws-variant.md`)](aws-variant.md)
- [KB-1006: Intermittent 500 errors behind load balancer](../06-lb-failing-backend/kb.md)
