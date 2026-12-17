#!/usr/bin/env bash
# Scenario 03 fault: replace nginx's TLS cert with either an expired cert
# (default) or a cert issued for the wrong hostname (`mismatch`).
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

mode=${1:-expired}
case "$mode" in
  expired|mismatch) ;;
  *) echo "usage: $0 [expired|mismatch]" >&2; exit 2 ;;
esac

log "Minting '$mode' server certificate into volume supportops_certs"
docker run --rm -v supportops_certs:/certs -v "$REPO_ROOT/compose/certs:/lab:ro" \
  "$TOOLBOX_IMAGE" bash /lab/gen-certs.sh "$mode"

log "Reloading nginx to serve the new certificate"
docker exec supportops-nginx nginx -s reload
