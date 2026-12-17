# Diagnosis log: High CPU saturation and cgroup OOM kill

Ticket: SUP-1008. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Check container resource usage (`docker stats --no-stream`)

- **Hypothesis:** `api1` is pinned against its 1.0 CPU quota while `api2` is near its 256 MiB memory limit.
- **Command:** `docker stats --no-stream supportops-api1 supportops-api2`
- **Output (excerpt):**

  ```text
  CONTAINER ID   NAME              CPU %     MEM USAGE / LIMIT   MEM %     NET I/O           BLOCK I/O   PIDS
  4ceef91a8b93   supportops-api1   98.41%    55.46MiB / 256MiB   21.66%    12.3kB / 15.8kB   0B / 0B     5
  415543511f1d   supportops-api2   4.37%     211.5MiB / 256MiB   82.63%    9.39kB / 11.8kB   0B / 0B     2
  ```

- **Conclusion:** Confirmed `api1` is at `98.41%` CPU (1.0 CPU limit) and `api2` is at `211.5MiB / 256MiB` (`82.63%`).

## Step 2: Inspect processes and VM stats inside `api1` (`top`, `vmstat`, `ps`)

- **Command:** `top -b -n 1`, `vmstat 1 3`, `ps aux --sort=-%cpu` inside `supportops-api1`
- **Output (excerpt):**

  ```text
  PID USER      PR  NI    VIRT    RES    SHR S  %CPU  %MEM     TIME+ COMMAND
   26 app       20   0   60028   8548   5376 R  50.0   0.1   0:06.48 stress-ng+
   27 app       20   0   60028   8548   5376 R  50.0   0.1   0:06.48 stress-ng+
  --- vmstat ---
   2  0   1620 1652256 193032 5013896    0    0     0     0 2524 3621 14  1 85  0  0  0
  --- ps ---
  app         27 49.4  0.1  60028  8548 ?        R    13:34   0:07 stress-ng-cpu [run]
  app         26 49.3  0.1  60028  8548 ?        R    13:34   0:07 stress-ng-cpu [run]
  ```

- **Conclusion:** Two `stress-ng-cpu` worker processes inside `api1` are consuming 50% each of the container's 1.0 CPU quota (`vmstat` shows `r=2` runnable threads and `14%` host-wide user CPU across 8 host vCPUs).

## Step 3: Inspect `api2` memory, `RestartCount`, and kernel OOM logs (`dmesg`)

- **Command:** `ps aux --sort=-%mem` in `api2`, `docker inspect supportops-api2`, and `dmesg | grep -iE 'oom|killed process|out of memory'`
- **Output (excerpt):**

  ```text
  app          1  7.4  3.0 352192 242716 ?       Ssl  13:34   0:00 /usr/local/bin/python3.12 /usr/local/bin/uvicorn ...
  RestartCount=1 Status=running OOMKilled=false ExitCode=0
  --- dmesg ---
  [ 2093.969915] oom-kill:constraint=CONSTRAINT_MEMCG,nodemask=(null),cpuset=415543511f1d...,oom_memcg=/docker/415543511f1d...,task=uvicorn,pid=41910,uid=10001
  [ 2093.977805] Memory cgroup out of memory: Killed process 41910 (uvicorn) total-vm:423876kB, anon-rss:259452kB, file-rss:28416kB, shmem-rss:0kB, UID:10001 pgtables:704kB oom_score_adj:0
  ```

- **Conclusion:** Even though `docker inspect` currently reports `OOMKilled=false` and `ExitCode=0` after Docker restarted the container (`RestartCount=1`), `dmesg` proves `uvicorn` (PID `41910`, `anon-rss:259452kB`) was killed by `CONSTRAINT_MEMCG` (the 256 MiB cgroup memory limit), and the restarted process has already leaked back to `82.63%` (`242716` KiB RSS).

## Step 4: Verify Prometheus cgroup memory ratio

- **Command:** Query `app_memory_usage_bytes / app_memory_limit_bytes` in Prometheus
- **Output (excerpt):**

  ```text
  {"metric":{"instance":"172.30.3.21:8000","job":"api","replica":"api1"},"value":[1797514476.709,"0.2187042236328125"]}
  {"metric":{"instance":"172.30.3.22:8000","job":"api","replica":"api2"},"value":[1797514476.709,"0.82928466796875"]}
  ```

- **Conclusion:** Prometheus shows `api2` at `82.9%` of its 256 MiB cgroup limit (`0.829`), matching `docker stats` and feeding the Grafana Overview dashboard (`App memory vs limit` and `Container CPU` panels).

## Conclusion

`api1` was CPU-saturated (`98.41%` of 1.0 CPU) by `stress-ng-cpu` workers, while `api2` hit its 256 MiB cgroup limit (`CONSTRAINT_MEMCG` OOM kill in `dmesg`, `RestartCount=1`) and leaked back to `82.63%` (`211.5 MiB / 256 MiB`). See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
