# Ticket SUP-1006: Intermittent 500 errors on /items while half of requests succeed

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1006 |
| Severity | Sev 2 (degraded: ~50% of requests fail) |
| Customer | Cedar Analytics (fictional) |
| Environment | `https://app.lab.internal` -> nginx LB -> `api1` and `api2` |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Priya, Platform Lead |

## Reported symptom

"Since a config update earlier today, roughly half of our requests to
`https://app.lab.internal/items` fail with `500 Internal Server Error`, while the other half
succeed normally. Refreshing the page sometimes works."

## Business impact

Approximately 50% of customer API reads and writes fail on the first attempt.

## What the customer already tried

- Confirmed both `api1` and `api2` containers are running (`Up` in `docker ps`).
- Confirmed `/whoami` succeeds every time across both replicas.

## Requested outcome

Isolate why half of `/items` requests fail, restore healthy backend responses on all
replicas, and explain why the load balancer kept routing traffic to the failing backend.

## Severity rationale

Half of customer traffic fails intermittently with no client-side workaround (Sev 2).
