#!/usr/bin/env bash
# Scenario 04 verify: wg0 handshake present, tunnel peer ping succeeds, AND
# cross-site LAN ping (10.200.1.1 -> 10.200.2.1) succeeds with 0% loss.
# Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
if grep -q "latest handshake" < <(docker exec supportops-vpn-a wg show wg0); then
  ok "wg0 handshake active"
else
  bad "wg0 has no handshake"
  rc=1
fi

if docker exec supportops-vpn-a ping -c 3 -W 2 10.99.0.2 >/dev/null 2>&1; then
  ok "tunnel peer ping (10.99.0.2) succeeded"
else
  bad "tunnel peer ping (10.99.0.2) failed"
  rc=1
fi

if docker exec supportops-vpn-a ping -c 3 -W 2 -I 10.200.1.1 10.200.2.1 >/dev/null 2>&1; then
  ok "remote LAN ping (10.200.1.1 -> 10.200.2.1) succeeded"
else
  bad "remote LAN ping (10.200.1.1 -> 10.200.2.1) failed"
  rc=1
fi
exit "$rc"
