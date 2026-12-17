#!/usr/bin/env bash
# Scenario 04 fix: restore 10.200.2.0/24 in vpn-a AllowedIPs and kernel route.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Restoring 10.200.2.0/24 in vpn-a peer AllowedIPs and kernel routing table"
docker exec supportops-vpn-a bash -c '
  pub=$(cat /tmp/peer_pub.key)
  wg set wg0 peer "$pub" allowed-ips 10.99.0.2/32,10.200.2.0/24
  ip route replace 10.200.2.0/24 dev wg0
'
