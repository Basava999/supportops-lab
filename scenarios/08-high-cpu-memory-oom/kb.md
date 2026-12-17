# KB-1008: High CPU saturation or container OOM kill (Exit 137)

**Applies to:** SupportOps API (`api1`, `api2`), Docker cgroups, Linux (`top`, `vmstat`, `ps`, `dmesg`)

## Symptoms

- `docker stats` shows a container pinned near its CPU quota (`~98%–100%`) or memory limit (`> 80%`).
- `docker inspect` shows `RestartCount > 0`, even though `State.Status` is `running` and `OOMKilled` has reset to `false`.
- Kernel logs (`dmesg`) show `Memory cgroup out of memory: Killed process ... (uvicorn)`.

## Cause

Either a runaway process saturates the container's CPU quota (`cpus: 1.0`), or an unbounded memory allocation hits the container's cgroup memory limit (`256 MiB`), causing the kernel `CONSTRAINT_MEMCG` OOM killer to send `SIGKILL` (`Exit 137`).

## Resolution

1. Identify CPU and memory pressure at the container level and in Grafana (`Container CPU` and `App memory vs limit` panels):

   ```bash
   docker stats --no-stream supportops-api1 supportops-api2
   ```

2. Inspect top CPU/memory processes inside the affected container and check `RestartCount` and `dmesg` for prior OOM kills:

   ```bash
   docker exec supportops-api1 ps aux --sort=-%cpu | head -n 10
   docker exec supportops-api2 ps aux --sort=-%mem | head -n 10
   docker inspect supportops-api2 --format 'RestartCount={{.RestartCount}} OOMKilled={{.State.OOMKilled}}'
   dmesg | grep -iE 'oom|killed process|out of memory' | tail -n 15
   ```

3. Stop runaway worker processes gracefully with `SIGTERM` first (so parents reap children) and recycle/fix the leaking container:

   ```bash
   docker exec supportops-api1 pkill -TERM -f '[s]tress-ng'
   docker compose -f compose/docker-compose.yml --env-file .env up -d --no-deps --force-recreate api2
   ```

## Verification

```bash
docker inspect supportops-api2 --format '{{.RestartCount}}'
docker stats --no-stream supportops-api1 supportops-api2
```

Expected: `RestartCount=0`, CPU idle (`< 5%`), memory usage `< 70%` of limit, and `https://app.lab.internal/health` returning HTTP `200`.

## Prevention

- Keep `FAULT_HOOKS=0` outside lab drills and enforce memory request/limit profiling under load tests.
- Configure `init: true` on services that may spawn child processes so zombies are reaped.

## Monitoring

- **`AppMemoryNearLimit`** (`app_memory_usage_bytes / (app_memory_limit_bytes > 0) > 0.85` for 1m) and **`ContainerMemoryNearLimit`** (`cadvisor` working set `> 85%` for 2m): warn before OOM kill occurs.
- **`InstanceDown`** (`up == 0` for 1m): fires if repeated OOM kills keep a replica down across scrape intervals.

## Related articles

- [KB-1007: Writes fail with No space left on device](../07-disk-full-inode-exhaustion/kb.md)
- [KB-1009: Kubernetes Pod stuck in CrashLoopBackOff](../09-k8s-crashloopbackoff/kb.md)
