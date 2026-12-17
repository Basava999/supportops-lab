# Ticket SUP-1009: New API rollout stuck in CrashLoopBackOff

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1009 |
| Severity | Sev 2 (degraded rollout / failing pods in Kubernetes) |
| Customer | Meridian Logistics (fictional) |
| Environment | k3d Kubernetes cluster, namespace `supportops`, `deployment/api` |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Daniel, SRE On-Call |

## Reported symptom

"We updated the `api-config` ConfigMap and rolled `deployment/api` in the `supportops`
namespace. New pods start, exit immediately, and enter `CrashLoopBackOff`. We can't tell
from `kubectl get pods` alone what is failing inside the container."

## Business impact

Rollout is blocked; the deployment cannot scale or replace pods until the crash is resolved.

## What the customer already tried

- Checked `kubectl -n supportops get pods` — sees `CrashLoopBackOff` with increasing restarts.
- Confirmed PostgreSQL pod in the same namespace is `Running` and `1/1 Ready`.

## Requested outcome

Diagnose why the `api` container exits on startup, fix the configuration error, and
confirm `deployment/api` rolls out with `2/2` ready pods.

## Severity rationale

New pods crash continuously and block deployments (Sev 2).
