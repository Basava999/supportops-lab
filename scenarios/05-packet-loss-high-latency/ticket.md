# Ticket SUP-1005: API responses take several seconds and intermittent requests drop

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1005 |
| Severity | Sev 2 (severe degradation, intermittent failures) |
| Customer | Harbor Freight Cloud (fictional) |
| Environment | `https://app.lab.internal` -> `api1` / `api2` on `supportops-app` network |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Liam, Operations Engineer |

## Reported symptom

"Requests to `https://app.lab.internal` have suddenly become very slow — taking 1–4 seconds
instead of ~10ms — and occasional requests stall even longer. CPU and memory on the API
containers look normal, and `http_request_duration_seconds` in our app metrics looks fast."

## Business impact

Checkout pages are timing out on client-side 2-second budgets and throughput has collapsed.

## What the customer already tried

- Checked `GET /whoami` and `GET /health` logs inside `api1` and `api2` — `duration_ms` inside
  the application is under 10ms.
- Checked container CPU and memory usage — both are low.

## Requested outcome

Identify where the latency and packet loss are occurring, restore normal sub-50ms RTT and
0% packet loss, and confirm end-to-end probe duration recovers.

## Severity rationale

The service still answers some requests, so it is degraded rather than completely down (Sev 2).
