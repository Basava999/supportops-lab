#!/usr/bin/env bash
# Scenario 12 fix: restore valid redirectUris on Keycloak client and recreate
# api1/api2 without the clock-skew override (synced to true UTC).
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
# shellcheck disable=SC1090
source "$ENV_FILE"

export OIDC_ISSUER="${OIDC_ISSUER:-http://keycloak.lab.internal:8080/realms/supportops}"
export OIDC_JWKS_URL="${OIDC_JWKS_URL:-$OIDC_ISSUER/protocol/openid-connect/certs}"

log "Restoring valid redirectUris on Keycloak client 'supportops-app'"
docker exec supportops-keycloak bash -c "
  set -e
  KCADM=/opt/keycloak/bin/kcadm.sh
  \$KCADM config credentials --server http://127.0.0.1:8080 --realm master \
    --user '${KEYCLOAK_ADMIN:-admin}' --password '${KEYCLOAK_ADMIN_PASSWORD}' >/dev/null
  cid=\$(\$KCADM get clients -r supportops -q clientId=supportops-app --fields id --format csv --noquotes)
  \$KCADM update \"clients/\$cid\" -r supportops -s 'redirectUris=[\"https://app.lab.internal/callback\"]' >/dev/null
"

log "Recreating api1 and api2 without clock skew"
dc up -d --no-deps --force-recreate api1 api2

for _ in $(seq 1 20); do
  if tb 'curl -fsS --max-time 2 http://api1.lab.internal:8000/whoami >/dev/null 2>&1'; then
    log "Fixed: redirect_uri and API clock restored."
    exit 0
  fi
  sleep 1
done
log "API did not recover within 20s"
exit 1
