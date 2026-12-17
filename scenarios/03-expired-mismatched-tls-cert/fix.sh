#!/usr/bin/env bash
# Scenario 03 fix: issue a fresh 365-day cert for app.lab.internal + lb.lab.internal
# and reload nginx without dropping connections.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Minting valid 365-day server certificate into supportops_certs"
docker run --rm -v supportops_certs:/certs -v "$REPO_ROOT/compose/certs:/lab:ro" \
  "$TOOLBOX_IMAGE" bash /lab/gen-certs.sh valid

log "Reloading nginx"
docker exec supportops-nginx nginx -s reload
