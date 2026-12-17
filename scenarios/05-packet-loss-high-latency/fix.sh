#!/usr/bin/env bash
# Scenario 05 fix: remove the root netem qdisc on each API replica's app interface.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

for c in supportops-api1 supportops-api2; do
  iface=$(docker exec "$c" ip -4 -o addr show | awk '$4 ~ /^172\.30\.2\./ {print $2; exit}')
  [[ -n $iface ]] || continue
  log "Removing tc qdisc on $c dev $iface"
  netns "$c" "tc qdisc del dev $iface root 2>/dev/null || true; tc qdisc show dev $iface"
done
