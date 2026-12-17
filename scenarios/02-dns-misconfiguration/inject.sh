#!/usr/bin/env bash
# Scenario 02 fault: point db.lab.internal to an unallocated IP (172.30.2.99)
# with a 24h TTL (86400s), simulating a botched DNS zone update after DB work.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

serial=$(date +%s)
sed -E \
  -e "s/[0-9]{10}[[:space:]]*;[[:space:]]*serial/${serial} ; serial/" \
  -e 's/^db[[:space:]]+IN[[:space:]]+A[[:space:]]+172\.30\.2\.20/db        86400 IN A 172.30.2.99/' \
  "$REPO_ROOT/compose/dns/zones/lab.internal.db" >"$tmp"

log "Injecting broken zone file into supportops-dns (db -> 172.30.2.99, TTL 86400)"
src=$(cygpath -m "$tmp" 2>/dev/null || printf '%s' "$tmp")
docker cp "$src" supportops-dns:/zones/lab.internal.db

for _ in $(seq 1 12); do
  if [[ $(tb 'dig @172.30.2.53 +short db.lab.internal' 2>/dev/null || true) == "172.30.2.99" ]]; then
    log "Fault active: db.lab.internal now resolves to 172.30.2.99"
    exit 0
  fi
  sleep 1
done
log "Warning: CoreDNS did not reload within 12s"
exit 1
