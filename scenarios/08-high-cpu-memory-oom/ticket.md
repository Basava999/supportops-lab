# Ticket SUP-1008: High CPU saturation on api1 and OOM kills on api2

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1008 |
| Severity | Sev 1 (intermittent outages + container restarts + CPU throttling) |
| Customer | Meridian Logistics (fictional) |
| Environment | `api1` (1.0 CPU quota, 256 MiB limit), `api2` (256 MiB memory limit) |
| Opened | Simulated lab run (see `evidence/cycle.txt` for real timestamps) |
| Reporter | Daniel, SRE On-Call |

## Reported symptom

"Latency on `api1` spiked and container CPU looks pegged at 100% of its quota. Meanwhile,
`api2` abruptly dropped connections, restarted (`Exit 137`), and its memory is climbing
again toward the 256 MiB limit."

## Business impact

Elevated response times across `api1` and dropped in-flight requests whenever `api2`
is killed and restarted by the kernel OOM killer.

## What the customer already tried

- Checked `docker ps` and noticed `api2` restarted unexpectedly.
- Looked at `https://app.lab.internal/health` — it recovers right after a restart, then degrades.

## Requested outcome

Identify the CPU hog on `api1`, confirm whether `api2` died from an OOM kill, stabilize
both replicas, and explain which Prometheus alerts detect memory pressure before OOM.

## Severity rationale

Active CPU saturation plus repeated OOM restarts affect production traffic with no workaround.
