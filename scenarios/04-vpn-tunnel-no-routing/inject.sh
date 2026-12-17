#!/usr/bin/env bash
# Scenario 04 fault: keep the WireGuard tunnel UP (10.99.0.1 <-> 10.99.0.2 works),
# but remove the remote LAN CIDR (10.200.2.0/24) from vpn-a's peer AllowedIPs
# and delete the kernel route `10.200.2.0/24 dev wg0`.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Removing 10.200.2.0/24 from vpn-a WireGuard AllowedIPs and kernel route"
docker exec supportops-vpn-a bash -c '
  pub=$(cat /tmp/peer_pub.key)
  wg set wg0 peer "$pub" allowed-ips 10.99.0.2/32
  ip route del 10.200.2.0/24 dev wg0 2>/dev/null || true
'
log "Fault active: wg0 tunnel stays up, but 10.200.2.0/24 traffic is not routed."
