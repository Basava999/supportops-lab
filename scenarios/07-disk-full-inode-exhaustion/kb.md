# KB-1007: Writes fail with No space left on device (disk full or inode exhaustion)

**Applies to:** SupportOps API (`/data` volume), Linux filesystems (`df`, `du`, `lsof`)

## Symptoms

- `POST /items` returns `507 Insufficient Storage` (`audit write failed: No space left on device`).
- Case A: `df -h /data` shows `100%`, while `du -sh /data` shows almost `0`.
- Case B: `df -h /data` shows `0%`, while `df -i /data` shows `100%` `IUse%`.

## Cause

`ENOSPC` occurs either when all disk blocks are consumed (including blocks belonging to deleted files still held open by a running process) or when all filesystem inodes are consumed by large numbers of tiny/empty files.

## Resolution

1. Check both block and inode utilization on `/data`:

   ```bash
   df -h /data
   df -i /data
   ```

2. **If blocks are 100% full but `du -sh /data` is small:** find deleted files still held open (`NLINK=0`) and terminate or reload the holding process:

   ```bash
   lsof +L1 /data
   kill <PID>
   ```

3. **If inodes are 100% full:** locate directories with huge file counts and remove stale spool/temp files:

   ```bash
   find /data -xdev -type f | head -n 20
   rm -rf /data/spool
   ```

## Verification

```bash
df -h /data && df -i /data
curl -fsS --cacert /certs/ca.crt -H "Content-Type: application/json" -d '{"name":"check","note":"ok"}' https://app.lab.internal/items
```

Expected: block and inode usage `< 80%`, and `POST /items` returns HTTP `201`.

## Prevention

- Never delete an actively written log file without signaling or restarting the writer; use `logrotate` with `copytruncate` or `postrotate` reload.
- Monitor both block and inode ratios on application data volumes.

## Monitoring

- **`AppDataVolumeFull`** (`app_data_dir_used_ratio > 0.85 or app_data_dir_inodes_used_ratio > 0.85` for 1m): catches **both** block exhaustion (including deleted-open files) and inode exhaustion on `/data`.
- **`DiskUsageHigh`** (`> 85%` for 5m): catches non-tmpfs host filesystem exhaustion via `node-exporter`.

## Related articles

- [KB-1008: High CPU saturation and container OOM kills](../08-high-cpu-memory-oom/kb.md)
