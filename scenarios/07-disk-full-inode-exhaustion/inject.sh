#!/usr/bin/env bash
# Scenario 07 fault: demonstrate both disk exhaustion modes on the /data tmpfs
# (32 MiB, 2048 inodes):
#   api1: deleted-but-still-open 32 MiB file (df -h shows 100%, du -sh shows ~0)
#   api2: inode exhaustion via thousands of 0-byte files (df -h shows ~0%, df -i shows 100%)
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Filling /data blocks on api1 via deleted-but-open file"
docker exec -d supportops-api1 bash -c \
  'rm -f /data/audit.log; exec 3>/data/deleted-hog.bin; dd if=/dev/zero bs=4096 count=8192 >&3 2>/dev/null || true; rm -f /data/deleted-hog.bin; exec sleep 3600'

log "Exhausting /data inodes on api2 via empty spool files"
docker exec supportops-api2 bash -c \
  'rm -f /data/audit.log; mkdir -p /data/spool; i=0; while : > "/data/spool/f_$i" 2>/dev/null; do i=$((i+1)); done; echo "created $i empty files"'

sleep 2
log "Fault active on both replicas."
