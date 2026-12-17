# Ticket SUP-1002: API health checks fail with 503 after database maintenance

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1002 |
| Severity | Sev 1 (service down, no workaround) |
| Customer | Meridian Logistics (fictional) |
| Environment | `app.lab.internal`: API replicas (`api1`, `api2`), CoreDNS (`lab.internal`), PostgreSQL |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Daniel, SRE On-Call |

## Reported symptom

"Customers are seeing `503 Service Unavailable` from `/health` and `500 Internal Server Error`
on `/items`. Oddly, `/whoami` still returns `200 OK`, and our DBA checked the PostgreSQL
container — Postgres itself is up and accepting connections."

## Business impact

Read and write operations against the inventory API are failing for all users.

## What the customer already tried

- Confirmed PostgreSQL container is healthy and listening on port `5432`.
- Confirmed `api1` and `api2` containers are running (`/whoami` works).
- Restarting `api1` did not help.

## Requested outcome

Restore database connectivity from the API replicas and confirm `db.lab.internal` resolves
correctly with a safe TTL.

## Severity rationale

All database-backed endpoints fail for all users with no workaround.
