#!/usr/bin/env bash
# Scenario 12 fault (two realistic OIDC failures):
#   Part A: change client `supportops-app` redirectUris to an old URL in Keycloak
#   Part B: start api1/api2 with a -15m clock skew (libfaketime) so fresh tokens
#           have `iat`/`nbf` in the future relative to the API's clock.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
# shellcheck disable=SC1090
source "$ENV_FILE"

export OIDC_ISSUER="${OIDC_ISSUER:-http://keycloak.lab.internal:8080/realms/supportops}"
export OIDC_JWKS_URL="${OIDC_JWKS_URL:-$OIDC_ISSUER/protocol/openid-connect/certs}"

log "Part A: setting wrong redirectUris on Keycloak client 'supportops-app'"
docker exec supportops-keycloak bash -c "
  set -e
  KCADM=/opt/keycloak/bin/kcadm.sh
  \$KCADM config credentials --server http://127.0.0.1:8080 --realm master \
    --user '${KEYCLOAK_ADMIN:-admin}' --password '${KEYCLOAK_ADMIN_PASSWORD}' >/dev/null
  cid=\$(\$KCADM get clients -r supportops -q clientId=supportops-app --fields id --format csv --noquotes)
  \$KCADM update \"clients/\$cid\" -r supportops -s 'redirectUris=[\"https://old.lab.internal/callback\"]' >/dev/null
"

log "Part B: recreating api1 and api2 with -15m clock skew (docker-compose.skew.yml)"
docker compose -f "$COMPOSE_FILE" -f "$REPO_ROOT/compose/docker-compose.skew.yml" \
  --env-file "$ENV_FILE" up -d --no-deps --force-recreate api1 api2

for _ in $(seq 1 20); do
  if tb 'curl -fsS --max-time 2 http://api1.lab.internal:8000/whoami >/dev/null 2>&1'; then
    log "Fault active: redirect_uri mismatch + -15m API clock skew."
    exit 0
  fi
  sleep 1
done
log "API did not come up after skew injection"
exit 1
