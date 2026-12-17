# RCA: Write failures (507) from deleted-open file block exhaustion and inode exhaustion

| Field | Value |
|-------|-------|
| Ticket | SUP-1007 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

All `POST /items` writes failed with `507 Insufficient Storage` because `/data` (`32 MiB` / `2048` inodes `tmpfs`) was exhausted by two distinct mechanisms: an unlinked `32 MiB` file still held open by a process on `api1` (`lsof +L1`), and `2046` zero-byte spool files exhausting `100%` of inodes on `api2` (`df -i`). Releasing the open file descriptor on `api1` and deleting `/data/spool` on `api2` restored writes immediately.

## Impact

- 100% of `POST /items` requests returned `507 Insufficient Storage` (`audit write failed: No space left on device`); DB transactions rolled back cleanly.
- Read endpoints (`GET /items`, `/health`, `/whoami`) were unaffected.
- Duration in the verified lab cycle: 8 seconds (`15:24:34Z` fault verified to `15:24:42Z` fixed verified).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 15:24:29Z–15:24:31Z | Baseline verification passed (`blocks=0%`, `inodes=1%`, `POST /items -> 201`). |
| 15:24:31Z–15:24:34Z | Deleted-open 32 MiB file created on `api1`; 2046 empty spool files created on `api2`. |
| 15:24:34Z–15:24:36Z | `verify.sh` confirmed `blocks=100%` (`api1`), `inodes=100%` (`api2`), and `507` on `POST /items`. |
| 15:24:36Z–15:24:40Z | Diagnosis captured `507` responses, `df -h`, `df -i`, `du -sh` discrepancy, and `lsof +L1`. |
| 15:24:40Z–15:24:41Z | Terminated PID holding deleted file on `api1` and deleted `/data/spool` on `api2`. |
| 15:24:42Z–15:24:44Z | Service verified healthy (`0%` blocks, `1%` inodes, `POST /items -> 201`). |

## Root cause

`/data` hit `ENOSPC` on `api1` from a 32 MiB file unlinked while still open (`NLINK=0`), and on `api2` from 2046 empty files consuming every available inode (`2048/2048`).

## Contributing factors

- Initial triage checked only `du -sh /data` (`0` on `api1`, `0` on `api2`), which neither counts unlinked open files nor reflects inode counts.
- No cleanup/rotation capped temporary files on `/data`.

## Resolution

Terminated the process holding `/data/deleted-hog.bin (deleted)` on `api1` so the kernel reclaimed the 32 MiB blocks, and removed `/data/spool` on `api2` to free all 2046 inodes.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Alert on both block and inode utilization (`AppDataVolumeFull`, `DiskUsageHigh`) | Detect | SRE |
| Truncate (`: > file`) rather than `rm` active log files, or signal processes to reopen logs (`SIGHUP`) | Prevent | Platform Ops |

## Lessons learned

- Always check both `df -h` and `df -i`; `0%` block usage with `ENOSPC` means inode exhaustion.
- When `df -h` shows `100%` while `du -sh` shows `0`, run `lsof +L1` to locate deleted files held open by running processes.
