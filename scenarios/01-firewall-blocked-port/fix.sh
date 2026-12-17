#!/usr/bin/env bash
# Scenario 01 fix: remove the DROP rule(s) for tcp/8000. Idempotent.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

for c in supportops-api1 supportops-api2; do
  log "Removing tcp/8000 DROP rules in $c"
  # Delete by line number, highest first, so numbering stays valid while we delete.
  # shellcheck disable=SC2016
  netns "$c" '
    for n in $(iptables -L INPUT -n --line-numbers | awk "/DROP/ && /dpt:8000/ {print \$1}" | sort -rn); do
      iptables -D INPUT "$n" && echo "deleted INPUT rule #$n"
    done
    iptables -L INPUT -n -v --line-numbers'
done
