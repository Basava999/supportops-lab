#!/usr/bin/env bash
# Manage the WireGuard site-to-site VPN containers for scenario 04.
# Keys are generated ephemerally inside the containers at runtime (never stored in git).
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

case "${1:-}" in
  up)
    if [[ ! -f "$ENV_FILE" ]]; then
      cp "$REPO_ROOT/.env.example" "$ENV_FILE"
    fi
    log "Starting vpn-a and vpn-b containers..."
    dc --profile vpn up -d vpn-a vpn-b

    log "Checking kernel WireGuard support and configuring wg0 + dummy LANs..."
    key_a_priv=$(docker exec supportops-vpn-a wg genkey)
    key_a_pub=$(printf '%s\n' "$key_a_priv" | docker exec -i supportops-vpn-a wg pubkey)
    key_b_priv=$(docker exec supportops-vpn-b wg genkey)
    key_b_pub=$(printf '%s\n' "$key_b_priv" | docker exec -i supportops-vpn-b wg pubkey)

    # Save peer public keys inside the containers (ephemeral /tmp) so fix.sh can
    # restore peer config without touching git.
    docker exec supportops-vpn-a bash -c "
      set -e
      ip link del wg0 2>/dev/null || true
      ip link del lan0 2>/dev/null || true
      ip link add lan0 type dummy
      ip addr add 10.200.1.1/24 dev lan0
      ip link set lan0 up
      ip link add wg0 type wireguard
      ip addr add 10.99.0.1/24 dev wg0
      printf '%s\n' '$key_a_priv' > /tmp/wg_priv.key
      printf '%s\n' '$key_b_pub' > /tmp/peer_pub.key
      wg set wg0 listen-port 51820 private-key /tmp/wg_priv.key \
        peer '$key_b_pub' allowed-ips 10.99.0.2/32,10.200.2.0/24 endpoint 172.30.10.20:51820 persistent-keepalive 15
      ip link set wg0 up
      ip route replace 10.200.2.0/24 dev wg0
    "

    docker exec supportops-vpn-b bash -c "
      set -e
      ip link del wg0 2>/dev/null || true
      ip link del lan0 2>/dev/null || true
      ip link add lan0 type dummy
      ip addr add 10.200.2.1/24 dev lan0
      ip link set lan0 up
      ip link add wg0 type wireguard
      ip addr add 10.99.0.2/24 dev wg0
      printf '%s\n' '$key_b_priv' > /tmp/wg_priv.key
      printf '%s\n' '$key_a_pub' > /tmp/peer_pub.key
      wg set wg0 listen-port 51820 private-key /tmp/wg_priv.key \
        peer '$key_a_pub' allowed-ips 10.99.0.1/32,10.200.1.0/24 endpoint 172.30.10.10:51820 persistent-keepalive 15
      ip link set wg0 up
      ip route replace 10.200.1.0/24 dev wg0
    "

    log "Verifying WireGuard tunnel handshake and site-to-site LAN ping..."
    docker exec supportops-vpn-a ping -c 2 -W 2 10.99.0.2 >/dev/null
    docker exec supportops-vpn-a ping -c 2 -W 2 -I 10.200.1.1 10.200.2.1 >/dev/null
    docker exec supportops-vpn-a wg show
    log "WireGuard site-to-site VPN is up."
    ;;
  down)
    dc --profile vpn stop vpn-a vpn-b >/dev/null 2>&1 || true
    dc --profile vpn rm -f vpn-a vpn-b >/dev/null 2>&1 || true
    ;;
  *)
    echo "usage: $0 {up|down}" >&2
    exit 2
    ;;
esac
