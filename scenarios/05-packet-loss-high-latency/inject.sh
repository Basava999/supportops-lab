#!/usr/bin/env bash
# Scenario 05 fault: add 20% packet loss and 200ms (+/-30ms) delay on each
# API replica's app-network interface (172.30.2.x) using tc netem.
# Interface is detected dynamically instead of hardcoding eth0 because containers
# attached to multiple networks (app + mon) can number eth0/eth1 in either order.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

for c in supportops-api1 supportops-api2; do
  iface=$(docker exec "$c" ip -4 -o addr show | awk '$4 ~ /^172\.30\.2\./ {print $2; exit}')
  if [[ -z $iface ]]; then
    echo "could not find 172.30.2.x interface in $c" >&2
    exit 1
  fi
  log "Injecting netem (loss 20% delay 200ms 30ms) on $c dev $iface"
  netns "$c" "tc qdisc replace dev $iface root netem loss 20% delay 200ms 30ms"
done
