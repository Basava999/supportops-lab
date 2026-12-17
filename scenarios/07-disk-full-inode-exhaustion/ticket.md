# Ticket SUP-1007: POST /items fails with 507 Insufficient Storage

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1007 |
| Severity | Sev 1 (all writes fail; reads still work) |
| Customer | Northwind Retail (fictional) |
| Environment | `https://app.lab.internal/items` -> `api1` and `api2` `/data` volume |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Priya, Platform Lead |

## Reported symptom

"Every write request (`POST /items`) to `https://app.lab.internal/items` fails with
`507 Insufficient Storage` (`audit write failed: No space left on device`). We checked
`du -sh /data` on one node and it shows almost nothing used, yet writes keep failing."

## Business impact

Customers cannot create new orders or items; `GET /items` still succeeds.

## What the customer already tried

- Ran `du -sh /data` on `api1` — directory contents look tiny.
- Checked PostgreSQL storage — database has plenty of free space.

## Requested outcome

Free the exhausted storage/inodes on both API replicas so `POST /items` succeeds
reliably, and explain why `du` disagreed with `df`.

## Severity rationale

All write operations fail with no workaround (Sev 1 for write path).
