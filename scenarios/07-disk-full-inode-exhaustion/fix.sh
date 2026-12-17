#!/usr/bin/env bash
# Scenario 07 fix: terminate the process holding the unlinked file open on api1,
# and remove the tiny spool files on api2.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Releasing deleted-but-open file handle on api1"
docker exec supportops-api1 bash -c 'pkill -f "[s]leep 3600" || true; rm -f /data/*.bin'

log "Removing /data/spool files on api2"
docker exec supportops-api2 bash -c 'rm -rf /data/spool'

for c in supportops-api1 supportops-api2; do
  log "$c /data usage after fix:"
  docker exec "$c" df -h /data
  docker exec "$c" df -i /data
done
