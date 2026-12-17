# Diagnosis log: High CPU saturation and cgroup OOM kill

Ticket: SUP-1008. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Check container resource usage (`docker stats --no-stream`)

- **Hypothesis:** `api1` is pinned against its 1.0 CPU quota while `api2` is near its 256 MiB memory limit.
- **Command:** `docker stats --no-stream supportops-api1 supportops-api2`
- **Output (excerpt):**

  ```text
  CONTAINER ID   NAME              CPU %     MEM USAGE / LIMIT   MEM %     NET I/O           BLOCK I/O     PIDS
  66d20df03d10   supportops-api1   99.31%    56.36MiB / 256MiB   22.02%    78MB / 331kB      2.76MB / 0B   5
  2777e6a98592   supportops-api2   1.87%     211.6MiB / 256MiB   82.64%    10.2kB / 18.7kB   0B / 0B       2
  ```

- **Conclusion:** Confirmed `api1` is at `99.31%` CPU (1.0 CPU limit) and `api2` is at `211.6MiB / 256MiB` (`82.64%`).

## Step 2: Inspect processes and VM stats inside `api1` (`top`, `vmstat`, `ps`)

- **Command:** `top -b -n 1`, `vmstat 1 3`, `ps aux --sort=-%cpu` inside `supportops-api1`
- **Output (excerpt):**

  ```text
  PID USER      PR  NI    VIRT    RES    SHR S  %CPU  %MEM     TIME+ COMMAND
  325 app       20   0   60028   8292   5120 R  50.0   0.1   0:06.52 stress-ng+
  326 app       20   0   60028   8292   5120 R  50.0   0.1   0:06.49 stress-ng+
  --- vmstat ---
   2  0  10888 1520588 282184 5072700    0    0     0     0 1100 1107 13  0 87  0  0  0
  --- ps ---
  app        325 49.2  0.1  60028  8292 ?        R    15:24   0:07 stress-ng-cpu [run]
  app        326 49.2  0.1  60028  8292 ?        R    15:24   0:07 stress-ng-cpu [run]
  ```

- **Conclusion:** Two `stress-ng-cpu` worker processes inside `api1` are consuming 50% each of the container's 1.0 CPU quota (`vmstat` shows `r=2` runnable threads and `13%`–`14%` host-wide user CPU across 8 host vCPUs).

## Step 3: Inspect `api2` memory, `RestartCount`, and kernel OOM logs (`dmesg`)

- **Command:** `ps aux --sort=-%mem` in `api2`, `docker inspect supportops-api2`, and `dmesg | grep -iE 'oom|killed process|out of memory'`
- **Output (excerpt):**

  ```text
  app          1  7.2  3.0 352192 242556 ?       Ssl  15:24   0:00 /usr/local/bin/python3.12 /usr/local/bin/uvicorn ...
  RestartCount=1 Status=running OOMKilled=false ExitCode=0
  --- dmesg ---
  [ 8732.278495] oom-kill:constraint=CONSTRAINT_MEMCG,nodemask=(null),cpuset=2777e6a98592...,oom_memcg=/docker/2777e6a98592...,task=uvicorn,pid=96977,uid=10001
  [ 8732.279899] Memory cgroup out of memory: Killed process 96977 (uvicorn) total-vm:497620kB, anon-rss:259260kB, file-rss:28288kB, shmem-rss:0kB, UID:10001 pgtables:720kB oom_score_adj:0
  ```

- **Conclusion:** Even though `docker inspect` currently reports `OOMKilled=false` and `ExitCode=0` after Docker restarted the container (`RestartCount=1`), `dmesg` proves `uvicorn` (PID `96977`, `anon-rss:259260kB`) was killed by `CONSTRAINT_MEMCG` (the 256 MiB cgroup memory limit), and the restarted process has already leaked back to `82.64%` (`242556` KiB RSS).

## Step 4: Verify Prometheus cgroup memory ratio

- **Command:** Query `app_memory_usage_bytes / app_memory_limit_bytes` in Prometheus
- **Output (excerpt):**

  ```text
  {"metric":{"instance":"172.30.3.22:8000","job":"api","replica":"api2"},"value":[1797521115.387,"0.8274688720703125"]}
  {"metric":{"instance":"172.30.3.21:8000","job":"api","replica":"api1"},"value":[1797521115.387,"0.23046875"]}
  ```

- **Conclusion:** Prometheus shows `api2` at `82.7%` of its 256 MiB cgroup limit (`0.827`), matching `docker stats` and feeding the Grafana Overview dashboard (`App memory vs limit` and `Container CPU` panels).

## Conclusion

`api1` was CPU-saturated (`99.31%` of 1.0 CPU) by `stress-ng-cpu` workers, while `api2` hit its 256 MiB cgroup limit (`CONSTRAINT_MEMCG` OOM kill in `dmesg`, `RestartCount=1`) and leaked back to `82.64%` (`211.6 MiB / 256 MiB`). See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
