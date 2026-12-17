# Ticket SUP-1001: Storefront API returns 504 errors after maintenance window

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1001 |
| Severity | Sev 1 (full outage, no workaround) |
| Customer | Northwind Retail (fictional) |
| Environment | `app.lab.internal`: nginx load balancer, 2 API replicas (`api1`, `api2`), PostgreSQL |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Priya, Platform Lead |

## Reported symptom

"Since our security team finished the hardening work last night, every call to
`https://app.lab.internal` hangs for a few seconds and then fails with
`504 Gateway Timeout`. The servers look fine. They are running and we can ping them."

## Business impact

The storefront cannot load the product catalogue. All customers are affected.
Orders cannot be placed.

## What the customer already tried

- Restarted nginx. No change.
- Pinged both API servers. Both reply.
- Checked that the API process is running on both servers. It is.

## Requested outcome

Restore the API as fast as possible. Explain what broke so the hardening
change can be fixed rather than rolled back blindly.

## Severity rationale

Every request fails and there is no workaround. That makes it Sev 1.
