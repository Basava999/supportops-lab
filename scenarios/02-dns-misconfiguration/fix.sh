#!/usr/bin/env bash
# Scenario 02 fix: restore the clean zone file with a bumped SOA serial so
# CoreDNS's `reload 5s` picks it up immediately.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

serial=$(date +%s)
sed -E "s/[0-9]{10}[[:space:]]*;[[:space:]]*serial/${serial} ; serial/" \
  "$REPO_ROOT/compose/dns/zones/lab.internal.db" >"$tmp"

log "Restoring clean zone file in supportops-dns (serial=$serial)"
src=$(cygpath -m "$tmp" 2>/dev/null || printf '%s' "$tmp")
docker cp "$src" supportops-dns:/zones/lab.internal.db

for _ in $(seq 1 12); do
  if [[ $(tb 'dig @172.30.2.53 +short db.lab.internal' 2>/dev/null || true) == "172.30.2.20" ]]; then
    log "Fixed: db.lab.internal resolves to 172.30.2.20"
    exit 0
  fi
  sleep 1
done
log "CoreDNS did not reload within 12s"
exit 1
