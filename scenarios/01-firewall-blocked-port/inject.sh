#!/usr/bin/env bash
# Scenario 01 fault: a "hardening" change adds an iptables DROP rule for the app
# port (tcp/8000) on both API replicas. Mirrors a host firewall / security group
# change that silently blocks traffic.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

for c in supportops-api1 supportops-api2; do
  log "Adding iptables DROP for tcp/8000 (non-loopback) inside $c's network namespace"
  netns "$c" 'iptables -A INPUT ! -i lo -p tcp --dport 8000 -m comment --comment "SUP-1001 hardening" -j DROP'
done
log "Fault injected. Customers should now see 504 Gateway Timeout."
