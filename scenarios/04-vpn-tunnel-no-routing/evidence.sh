#!/usr/bin/env bash
# Scenario 04 evidence: wg show -> tunnel ping vs LAN ping -> ip route / ip route get -> tcpdump -i wg0.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

capture_host "$f" "1. WireGuard status on vpn-a and vpn-b (tunnel UP, notice allowed ips on vpn-a)" \
  bash -c 'echo "--- vpn-a ---"; docker exec supportops-vpn-a wg show; echo "--- vpn-b ---"; docker exec supportops-vpn-b wg show'

capture_host "$f" "2. Ping tunnel peer IP (10.99.0.2) vs remote LAN IP (10.200.2.1)" \
  bash -c 'echo "--- tunnel IP ---"; docker exec supportops-vpn-a ping -c 3 -W 2 10.99.0.2; echo "--- remote LAN ---"; docker exec supportops-vpn-a ping -c 3 -W 2 -I 10.200.1.1 10.200.2.1 || true'

capture_host "$f" "3. Kernel routing table and route lookup for 10.200.2.1 on vpn-a" \
  bash -c 'docker exec supportops-vpn-a ip route; echo "--- route get ---"; docker exec supportops-vpn-a ip route get 10.200.2.1 from 10.200.1.1'

# 4. Packet capture on wg0 during remote LAN ping (0 packets enter wg0).
_capture_header "$f" "4. tcpdump -i wg0 on vpn-a while pinging 10.200.2.1 (and contrast with 10.99.0.2)" \
  "vpn-a\$ timeout 6 tcpdump -l -nn -i wg0 -c 2   (during remote LAN ping + 1 tunnel ping)"
docker exec -d supportops-vpn-a bash -c 'timeout 6 tcpdump -l -nn -i wg0 -c 2 > /tmp/wg0_cap.txt 2>&1'
sleep 1
docker exec supportops-vpn-a ping -c 2 -W 1 -I 10.200.1.1 10.200.2.1 >/dev/null 2>&1 || true
docker exec supportops-vpn-a ping -c 1 -W 1 10.99.0.2 >/dev/null 2>&1 || true
sleep 2
docker exec supportops-vpn-a cat /tmp/wg0_cap.txt >>"$f" 2>&1 || true
printf '# exit code: n/a (capture)\n\n' >>"$f"

log "Evidence written to $f"
