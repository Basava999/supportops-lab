# supportops-lab

A reproducible cloud support and DevOps troubleshooting lab built to practice and demonstrate real-world incident triage across Linux, TCP/IP, DNS, TLS, WireGuard VPN, load balancing, containers, Kubernetes, IAM, and OIDC. Every incident has deterministic fault injection (`inject.sh`), real diagnostic evidence (`evidence/`), a one-command fix (`fix.sh`), automated verification (`verify.sh`), and customer-ready documentation (`ticket.md`, `diagnosis.md`, `rca.md`, `kb.md`).

**Current verification status:** **11 / 12 scenarios VERIFIED** locally (`01`–`10`, `12`); **1 / 12 UNVERIFIED** (`11`, Mode B AWS — Terraform validated, awaiting AWS credentials); **0 / 12 NOT BUILT**. See [STATUS.md](STATUS.md) for details.

## Architecture

```mermaid
flowchart TB
  subgraph ModeA["Mode A: Local Lab (Docker Compose + k3d)"]
    TB["toolbox (Ubuntu diagnostic shell)"]
    DNS["CoreDNS (lab.internal: 172.30.1/2.53)"]
    LB["nginx (TLS :443 / LB :80)"]
    API1["api1 (FastAPI, 256Mi / 1 CPU)"]
    API2["api2 (FastAPI, 256Mi / 1 CPU)"]
    PG["postgres:16-alpine (db.lab.internal)"]
    KC["keycloak (optional auth profile)"]
    MON["Prometheus + Grafana + node-exporter + cadvisor + blackbox"]
    VPN["vpn-a <-> vpn-b (optional WireGuard wg0)"]
    K3D["k3d k3s cluster (Traefik Ingress -> svc/api -> api/postgres pods)"]

    TB -->|"HTTPS / dig / nc / curl"| LB
    LB -->|"HTTP :8000"| API1
    LB -->|"HTTP :8000"| API2
    API1 --> PG
    API2 --> PG
    API1 -.->|"OIDC JWKS"| KC
    API2 -.->|"OIDC JWKS"| KC
    TB -.-> DNS
    API1 -.-> DNS
    API2 -.-> DNS
    MON -->|"scrape /probe"| LB
    MON -->|"scrape /metrics"| API1
    MON -->|"scrape /metrics"| API2
  end

  subgraph ModeB["Mode B: Optional AWS (Terraform)"]
    VPC["VPC 10.0.0.0/16 (IGW, NACL, no NAT/ALB/RDS)"]
    PUB["Public Subnet 10.0.1.0/24 -> ec2_edge (t3.micro + IAM Role)"]
    PRIV["Private Subnet 10.0.2.0/24 -> ec2_app (t3.micro)"]
    S3["Private S3 Bucket + $5 AWS Budgets Alarm"]
    VPC --> PUB
    VPC --> PRIV
    PUB -->|"port 8000"| PRIV
    PUB -->|"least-privilege S3"| S3
  end
```

## Scenarios

| # | Title | Symptom | Key Tools Used | JD Skill Area | Mode | Status |
|---|-------|---------|--------------|---------------|------|--------|
| 01 | [Firewall blocks app port](scenarios/01-firewall-blocked-port/ticket.md) | `504 Gateway Time-out` despite `ping` working | `curl -v`, `nc -zv`, `tcpdump`, `iptables -L -n -v`, `ss -tlnp` | Network / Security | A (B in `aws-variant.md`) | **VERIFIED** |
| 02 | [DNS misconfiguration](scenarios/02-dns-misconfiguration/ticket.md) | `/health` 503 while `/whoami` 200 and Postgres healthy | `dig`, `nslookup`, `/etc/resolv.conf`, CoreDNS logs | Network | A | **VERIFIED** |
| 03 | [Expired / mismatched TLS cert](scenarios/03-expired-mismatched-tls-cert/ticket.md) | Strict TLS fails while `curl -k` succeeds | `openssl s_client`, `openssl x509`, `curl -sv`, blackbox | Security / Network | A | **VERIFIED** |
| 04 | [VPN tunnel up, traffic not routed](scenarios/04-vpn-tunnel-no-routing/ticket.md) | WireGuard handshake active, remote LAN times out | `wg show`, `ip route`, `ip route get`, `ping`, `tcpdump -i wg0` | Network | A (`vpn`) | **VERIFIED** |
| 05 | [Packet loss / high latency](scenarios/05-packet-loss-high-latency/ticket.md) | Requests take 200ms–5s while app logs show ~1ms | `ping`, `mtr`, `iperf3`, `tc qdisc show`, nginx logs | Network | A | **VERIFIED** |
| 06 | [LB with failing backend](scenarios/06-lb-failing-backend/ticket.md) | ~50% of `/items` calls return `500`, `/whoami` works | `curl` + `X-Upstream`, nginx JSON logs, direct `/health` | Network / PaaS | A | **VERIFIED** |
| 07 | [Disk full / inode exhaustion](scenarios/07-disk-full-inode-exhaustion/ticket.md) | `POST /items` fails with `507` while `du -sh` looks empty | `df -h`, `df -i`, `du -sh`, `lsof +L1` | Compute | A | **VERIFIED** |
| 08 | [High CPU / memory leak / OOM](scenarios/08-high-cpu-memory-oom/ticket.md) | 98% CPU on `api1`, OOM restart (`Exit 137`) on `api2` | `docker stats`, `top`, `vmstat`, `ps`, `dmesg`, Prometheus | Compute | A | **VERIFIED** |
| 09 | [Pod CrashLoopBackOff](scenarios/09-k8s-crashloopbackoff/ticket.md) | New rollout pods fail in `CrashLoopBackOff` | `kubectl get/describe pod`, `kubectl logs --previous`, events | PaaS | A (`k3d`) | **VERIFIED** |
| 10 | [Service / Ingress misrouting](scenarios/10-k8s-service-ingress-misrouting/ticket.md) | Ingress returns `503` while all pods are `1/1 Running` | `kubectl get endpoints`, `describe svc/ingress`, `port-forward` | PaaS / Network | A (`k3d`) | **VERIFIED** |
| 11 | [IAM access denied to S3](scenarios/11-iam-s3-access-denied/ticket.md) | EC2 instance gets `AccessDenied` on `aws s3 ls` | `sts get-caller-identity`, `simulate-principal-policy`, CloudTrail | Security | B (`terraform`) | **UNVERIFIED** |
| 12 | [OIDC login failure](scenarios/12-oidc-login-failure/ticket.md) | `invalid_redirect_uri` 400 and `401 token not yet valid` | `curl` redirect trace, Keycloak logs, `jwt-decode`, `date -u` | Security | A (`auth`) | **VERIFIED** |

## Quickstart

### Prerequisites

- Docker Desktop / Docker Engine with Compose v2 (`docker compose version`)
- `bash` (Linux/macOS, or Git Bash on Windows) and `make` (optional; every Makefile target maps 1-to-1 to `scripts/*.sh`)
- Optional for Kubernetes scenarios (`09`, `10`): `k3d` (or place binary at `.tools/k3d` / `.tools/k3d.exe`) and `kubectl`
- Optional for Mode B (`11`): AWS CLI + configured AWS credentials + `terraform` (or `hashicorp/terraform:1.9` Docker image via `scripts/tf.sh`)

### Run a scenario locally (Mode A)

```bash
make up                  # builds and starts nginx, api1/2, postgres, dns, toolbox, prometheus, grafana, exporters
make status              # shows container health and local ports (Grafana :3000, Prometheus :9090, HTTPS :8443)
make inject S=01         # injects the fault for scenario 01
make shell               # opens a diagnostic shell in supportops-toolbox
make verify S=01         # exits non-zero while fault is active
make evidence S=01       # captures real command output into scenarios/01-.../evidence/
make fix S=01            # applies the fix
make verify S=01         # exits 0 when healthy
make cycle S=01          # runs baseline verify -> inject -> verify -> evidence -> fix -> verify
make down                # stops all containers and deletes lab volumes
```

Optional profiles and Kubernetes:

```bash
make vpn-up   && make cycle S=04 && make vpn-down
make k8s-up   && make cycle S=09 && make cycle S=10 && make k8s-down
make auth-up  && make cycle S=12 && make auth-down
```

On Windows without `make`, invoke the scripts directly from Git Bash: `bash scripts/lab.sh up`, `bash scripts/scenario.sh cycle 01`, etc.

## Sample Walkthrough (Scenario 01 — Real Output)

Excerpt from [`scenarios/01-firewall-blocked-port/evidence/cycle.txt`](scenarios/01-firewall-blocked-port/evidence/cycle.txt) and [`diagnosis.txt`](scenarios/01-firewall-blocked-port/evidence/diagnosis.txt):

```text
[13:21:59Z] STEP 1/6 verify (baseline, expect PASS)
  [PASS] api1.lab.internal:8000 accepts TCP connections
  [PASS] api2.lab.internal:8000 accepts TCP connections
  [PASS] https://app.lab.internal/health -> 200
[13:22:00Z] baseline verify: PASS

[13:22:00Z] STEP 2/6 inject
[13:22:00Z] Adding iptables DROP for tcp/8000 (non-loopback) inside supportops-api1's network namespace
...
[13:22:01Z] STEP 3/6 verify (fault active, expect FAIL)
  [FAIL] api1.lab.internal:8000 does not accept TCP connections
  [FAIL] api2.lab.internal:8000 does not accept TCP connections
  [FAIL] https://app.lab.internal/health -> 504
[13:22:12Z] verify with fault: FAIL
```

Diagnosing from `toolbox` and `api1`'s network namespace:

```text
toolbox$ nc -zv -w 3 api1.lab.internal 8000; nc -zv -w 3 db.lab.internal 5432
nc: connect to api1.lab.internal (172.30.2.11) port 8000 (tcp) timed out: Operation now in progress
Connection to db.lab.internal (172.30.2.20) 5432 port [tcp/postgresql] succeeded!

netns(supportops-api1)$ iptables -L INPUT -n -v --line-numbers
Chain INPUT (policy ACCEPT 127 packets, 12016 bytes)
num   pkts bytes target     prot opt in     out     source               destination
1       85  5020 DROP       6    --  !lo    *       0.0.0.0/0            0.0.0.0/0            tcp dpt:8000 /* SUP-1001 hardening */
```

`[OPTIONAL SCREENSHOT PLACEHOLDER: Grafana "SupportOps Lab - Overview" dashboard at http://localhost:3000 during Scenario 03 or Scenario 08]`

## What This Is and Is Not

- **What this is:** A self-built, reproducible fault-injection lab created to practice and demonstrate cloud support diagnostics, tool fluency, and customer-ready RCA/KB writing.
- **What this is not:** It is not production customer data or real employer ticket history. All customer names and ticket IDs (`SUP-1001`–`SUP-1012`) are fictional, while all `evidence/` command outputs for the 11 verified scenarios are genuine captures from real lab runs.

## Mode B (AWS) Cost Warning

Mode B (`terraform/`) provisions real AWS resources (`2x t3.micro` EC2 instances, VPC, public/private subnets, S3 bucket, IAM role, and a `$5 USD` AWS Budgets alarm). It intentionally omits NAT Gateways, ALB/NLB, and RDS to keep spend minimal. Verify Free Tier eligibility for your account and region before running `make tf-apply`, and always run `make tf-destroy` as soon as you finish.
