# Ticket SUP-1010: Kubernetes Ingress returns 503 even though all API pods are Ready

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1010 |
| Severity | Sev 1 (complete outage through Ingress) |
| Customer | Cobalt Payments (fictional) |
| Environment | k3d Kubernetes cluster, namespace `supportops`, Traefik Ingress (`app.k8s.local`) |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Maya, Integration Engineer |

## Reported symptom

"Every request to our Kubernetes endpoint (`http://app.k8s.local` via Traefik) returns
`503 Service Unavailable`. All pods in `supportops` show `1/1 Running` with zero restarts,
so the app itself appears healthy."

## Business impact

All external traffic routed through Kubernetes Ingress fails with `503`.

## What the customer already tried

- Checked `kubectl -n supportops get pods` — both `api` pods are `1/1 Running`.
- Checked pod logs — no incoming HTTP errors; pods aren't receiving traffic at all.

## Requested outcome

Restore Ingress routing to the healthy `api` pods and explain why healthy pods were not
receiving traffic.

## Severity rationale

Complete outage at the Kubernetes Service/Ingress layer with no workaround (Sev 1).
