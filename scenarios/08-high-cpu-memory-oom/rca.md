# RCA: CPU saturation on api1 and memory-cgroup OOM kill on api2

| Field | Value |
|-------|-------|
| Ticket | SUP-1008 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

`api1` reached `98.41%` CPU utilization due to runaway `stress-ng-cpu` worker processes, while `api2` suffered a kernel cgroup OOM kill (`anon-rss:259452kB`, `RestartCount=1`) and subsequently leaked `170 MiB` (`82.63%` of its `256 MiB` limit). Stopping `stress-ng` cleanly on `api1` and recreating `api2` restored normal CPU and memory headroom.

## Impact

- `api1` CPU quota (`1.0` core) was saturated, degrading request scheduling latency under load.
- `api2` was killed by the Linux OOM killer (`CONSTRAINT_MEMCG`), dropping in-flight connections before Docker restarted it (`RestartCount=1`).
- Duration in the verified lab cycle: 25 seconds (`13:34:16Z` fault active to `13:34:41Z` fixed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 13:34:06Z–13:34:07Z | Baseline verification passed (`no stress-ng`, `RestartCount=0`, `api2` mem ratio `0.16`). |
| 13:34:08Z–13:34:16Z | `stress-ng --cpu 2` started on `api1`; `/debug/leak` triggered cgroup OOM kill on `api2` (`call #4`), followed by `170 MiB` leak after restart. |
| 13:34:16Z–13:34:18Z | `verify.sh` detected `stress-ng` on `api1`, `RestartCount=1`, and `api2` memory ratio `0.83`. |
| 13:34:18Z–13:34:36Z | Diagnosis captured `docker stats`, `top`, `vmstat`, `ps`, `docker inspect`, `dmesg` OOM record, and Prometheus cgroup ratio (`0.829`). |
| 13:34:36Z–13:34:41Z | Sent `SIGTERM` to `stress-ng` on `api1` (parent reaped workers cleanly) and recreated `api2`. |
| 13:34:41Z–13:34:43Z | Service verified healthy (`RestartCount=0`, mem ratio `0.16`, `/health -> 200`). |

## Root cause

Runaway CPU workers (`stress-ng-cpu`) saturated `api1`'s 1-CPU quota, and unbounded in-process memory retention (`/debug/leak`) exceeded `api2`'s `256 MiB` cgroup memory+swap limit (`mem_limit=256m`, `memswap_limit=256m`).

## Contributing factors

- Once Docker's `restart: unless-stopped` restarts an OOM-killed container, `docker inspect` resets `State.OOMKilled` to `false` and `ExitCode` to `0`, hiding the OOM unless `RestartCount` and kernel `dmesg` are checked.
- `uvicorn` runs as PID 1 without an init reaper, so `SIGKILL` against a parent process can leave zombie children (`<defunct>`); sending `SIGTERM` first lets the parent reap children cleanly.

## Resolution

Sent `SIGTERM` to `stress-ng` on `api1` (`pkill -TERM -f "[s]tress-ng"`) and recreated `supportops-api2` to clear the leaked in-memory allocations and reset `RestartCount` to `0`.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Disable lab fault hooks (`FAULT_HOOKS=0`) outside test environments | Prevent | Platform Ops |
| Alert on `AppMemoryNearLimit` / `ContainerMemoryNearLimit` (`> 85%`) and `InstanceDown` before OOM occurs | Detect | SRE |
| Add `init: true` (tini) to container definitions so orphaned child processes are reaped automatically | Mitigate | Platform Ops |

## Lessons learned

- Always check `dmesg` (`oom-kill:constraint=CONSTRAINT_MEMCG`) alongside `docker inspect` `RestartCount`, because `OOMKilled` clears as soon as the container restarts.
- Inside containers, `top`/`ps` shows cgroup processes while `vmstat` reflects host-kernel CPU/memory/swap context; pair both with `docker stats` and Prometheus/Grafana container panels.
