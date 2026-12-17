# Diagnosis log: Disk block and inode exhaustion on /data

Ticket: SUP-1007. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Reproduce the `507 Insufficient Storage` error

- **Hypothesis:** Both replicas are failing audit writes to `/data`, even though reads still work.
- **Command:** `POST https://app.lab.internal/items` (twice to hit both `api1` and `api2`)
- **Output (excerpt):**

  ```text
  {"detail":"audit write failed: No space left on device"}
  http=507
  {"detail":"audit write failed: No space left on device"}
  http=507
  ```

- **Conclusion:** Confirmed `507 Insufficient Storage` (`No space left on device`) on both replicas.

## Step 2: Check API logs

- **Command:** `docker logs --since 2m supportops-api1 | grep "audit write failed"` (and `api2`)
- **Output (excerpt):**

  ```text
  {"ts": "2026-12-17T15:24:37.357+00:00", "level": "ERROR", "replica": "api1", "msg": "audit write failed", "error": "[Errno 28] No space left on device", "data_dir": "/data"}
  {"ts": "2026-12-17T15:24:37.381+00:00", "level": "ERROR", "replica": "api2", "msg": "audit write failed", "error": "[Errno 28] No space left on device: '/data/audit.log'", "data_dir": "/data"}
  ```

- **Conclusion:** Both replicas hit `Errno 28` (`ENOSPC`) in `/data`, though for different reasons.

## Step 3: Compare `df -h`, `df -i`, and `du -sh` on both replicas

- **Hypothesis:** One replica is out of blocks while the other is out of inodes, or `du` is hiding unlinked open files.
- **Command:** `df -h /data`, `df -i /data`, and `du -sh /data` on `api1` and `api2`
- **Output (excerpt):**

  ```text
  === supportops-api1 ===
  tmpfs            32M   32M     0 100% /data
  tmpfs            2048     3  2045    1% /data
  --- api1 du -sh /data ---
  0       /data

  === supportops-api2 ===
  tmpfs            32M     0   32M   0% /data
  tmpfs            2048  2048     0  100% /data
  --- api2 du -sh /data & file count ---
  0       /data
  2046
  ```

- **Conclusion:**
  - `api1` has `100%` block usage (`32M/32M`) while `du -sh /data` reports `0` and `ls -la /data` shows only a 0-byte `audit.log` — textbook deleted-but-still-open file behavior.
  - `api2` has `0%` block usage (`0/32M`) but `100%` inode usage (`2048/2048`) due to `2046` empty files under `/data/spool`.

## Step 4: Find the deleted open file on `api1` with `lsof +L1`

- **Command:** `docker exec supportops-api1 lsof +L1 /data`
- **Output (excerpt):**

  ```text
  COMMAND PID USER FD   TYPE DEVICE SIZE/OFF NLINK NODE NAME
  sleep   218  app 3w   REG  0,180 33554432     0    3 /data/deleted-hog.bin (deleted)
  ```

- **Conclusion:** PID `218` (`sleep`) holds file descriptor `3w` open to `/data/deleted-hog.bin (deleted)` (`33554432` bytes = 32 MiB, `NLINK=0`), preventing the kernel from freeing those blocks until the process closes the descriptor or exits.

## Conclusion

Writes failed with `507` on `api1` because an unlinked `32 MiB` file was still held open by PID `218`, and on `api2` because `2046` empty files in `/data/spool` exhausted all `2048` inodes on the `/data` `tmpfs`. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
