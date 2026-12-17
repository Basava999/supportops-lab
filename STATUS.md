# Lab Status

Last verified: **2026-12-17 (UTC)** on Windows Docker Desktop (`docker 29.7.2`, WSL2 kernel `6.6.87.2-microsoft-standard-WSL2`, `k3d v5.9.0`, `kubectl v1.36.1`).

## Summary Counts

| Status | Count | Scenarios |
|--------|-------|-----------|
| **VERIFIED** | **11 / 12** | `01`, `02`, `03`, `04`, `05`, `06`, `07`, `08`, `09`, `10`, `12` |
| **UNVERIFIED** | **1 / 12** | `11` (Mode B AWS — no AWS credentials in build environment) |
| **NOT BUILT** | **0 / 12** | — |

Every `VERIFIED` scenario passed the full automated acceptance cycle (`verify PASS -> inject -> verify FAIL -> evidence -> fix -> verify PASS`, recorded as `RESULT: CYCLE OK` in `evidence/cycle.txt`).

## Scenario Status

| # | Scenario | Mode | Status | Verified (UTC) | Evidence | Notes |
|---|----------|------|--------|----------------|----------|-------|
| 01 | Firewall blocks app port | A (B variant: `aws-variant.md`) | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/01-firewall-blocked-port/evidence/cycle.txt), [`diagnosis.txt`](scenarios/01-firewall-blocked-port/evidence/diagnosis.txt) | Mode A verified (`iptables` `DROP`). Mode B SG variant in `aws-variant.md` is `UNVERIFIED`. |
| 02 | DNS misconfiguration | A | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/02-dns-misconfiguration/evidence/cycle.txt), [`diagnosis.txt`](scenarios/02-dns-misconfiguration/evidence/diagnosis.txt) | Wrong `A` record (`172.30.2.99`) and `86400`s TTL in CoreDNS. |
| 03 | Expired / mismatched TLS cert | A | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/03-expired-mismatched-tls-cert/evidence/cycle.txt), [`diagnosis.txt`](scenarios/03-expired-mismatched-tls-cert/evidence/diagnosis.txt), [`mismatch.txt`](scenarios/03-expired-mismatched-tls-cert/evidence/mismatch.txt) | Both `expired` (`-30` days) and `mismatch` (`legacy.example.com`) variants tested live. |
| 04 | VPN tunnel up, traffic not routed | A (`vpn` profile) | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/04-vpn-tunnel-no-routing/evidence/cycle.txt), [`diagnosis.txt`](scenarios/04-vpn-tunnel-no-routing/evidence/diagnosis.txt) | Kernel WireGuard verified in Mode A via `scripts/vpn.sh`. |
| 05 | Packet loss / high latency | A | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/05-packet-loss-high-latency/evidence/cycle.txt), [`diagnosis.txt`](scenarios/05-packet-loss-high-latency/evidence/diagnosis.txt) | `tc netem loss 20% delay 200ms 30ms` on dynamically detected `172.30.2.x` NICs. |
| 06 | Load balancer with failing backend | A | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/06-lb-failing-backend/evidence/cycle.txt), [`diagnosis.txt`](scenarios/06-lb-failing-backend/evidence/diagnosis.txt) | Wrong `DB_PASSWORD` on `api2`; `/whoami` 200 while `/items` ~50% 500. |
| 07 | Disk full / inode exhaustion | A | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/07-disk-full-inode-exhaustion/evidence/cycle.txt), [`diagnosis.txt`](scenarios/07-disk-full-inode-exhaustion/evidence/diagnosis.txt) | `api1` deleted-but-open 32 MiB file (`lsof +L1`); `api2` 2046 empty files (`df -i`). |
| 08 | High CPU / memory leak / OOM | A | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/08-high-cpu-memory-oom/evidence/cycle.txt), [`diagnosis.txt`](scenarios/08-high-cpu-memory-oom/evidence/diagnosis.txt) | `api1` `stress-ng` (`99.31%` CPU); `api2` cgroup OOM kill (`dmesg`) + `82.64%` leak. |
| 09 | Pod CrashLoopBackOff | A (`k3d`) | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/09-k8s-crashloopbackoff/evidence/cycle.txt), [`diagnosis.txt`](scenarios/09-k8s-crashloopbackoff/evidence/diagnosis.txt) | `DB_PORT="five432"` in ConfigMap `api-config`; `kubectl logs --previous`. |
| 10 | Service / Ingress misrouting | A (`k3d`) | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/10-k8s-service-ingress-misrouting/evidence/cycle.txt), [`diagnosis.txt`](scenarios/10-k8s-service-ingress-misrouting/evidence/diagnosis.txt) | `svc/api` selector mismatch (`app=supportops-api-v2`); Traefik `503`. |
| 11 | IAM access denied to S3 | B (`terraform`) | **UNVERIFIED** | — | [`evidence/README.md`](scenarios/11-iam-s3-access-denied/evidence/README.md) | `terraform fmt` + `validate` passed; live AWS run awaiting owner credentials. |
| 12 | OIDC login failure | A (`auth` profile) | **VERIFIED** | 2026-12-17 | [`cycle.txt`](scenarios/12-oidc-login-failure/evidence/cycle.txt), [`diagnosis.txt`](scenarios/12-oidc-login-failure/evidence/diagnosis.txt) | Keycloak `invalid_redirect_uri` + `-15m` API clock skew (`libfaketime`). |
