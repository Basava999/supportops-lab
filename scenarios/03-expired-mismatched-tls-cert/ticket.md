# Ticket SUP-1003: Browsers and API clients reject HTTPS certificate for app.lab.internal

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1003 |
| Severity | Sev 1 (all TLS clients fail verification) |
| Customer | Cobalt Payments (fictional) |
| Environment | `https://app.lab.internal` (nginx TLS termination) |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Maya, Integration Engineer |

## Reported symptom

"Our mobile and backend clients suddenly started failing TLS handshakes to
`https://app.lab.internal/health` with certificate verification errors. Nothing changed in
the API code, and `curl -k` still works."

## Business impact

All automated API integrations and browser clients reject the connection because TLS
certificate validation fails.

## What the customer already tried

- Confirmed nginx is listening on port `443`.
- Verified with `curl -k` that the API returns `200 OK` when certificate verification is skipped.

## Requested outcome

Identify why certificate verification is failing, restore a valid certificate for
`app.lab.internal`, and verify that Prometheus/blackbox TLS monitoring tracks expiry.

## Severity rationale

All production clients enforce TLS verification, causing a complete service outage.
