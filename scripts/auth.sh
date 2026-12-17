#!/usr/bin/env bash
# Manage Keycloak (profile "auth") and OIDC integration on the API replicas.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

OIDC_ISSUER_VAL="http://keycloak.lab.internal:8080/realms/supportops"
OIDC_JWKS_VAL="${OIDC_ISSUER_VAL}/protocol/openid-connect/certs"

case "${1:-}" in
  up)
    if [[ ! -f "$ENV_FILE" ]]; then
      cp "$REPO_ROOT/.env.example" "$ENV_FILE"
    fi
    # shellcheck disable=SC1090
    source "$ENV_FILE"

    log "Starting Keycloak (profile auth)..."
    dc --profile auth up -d keycloak

    log "Waiting for Keycloak OIDC discovery endpoint..."
    ready=0
    for _ in $(seq 1 60); do
      if tb "curl -fsS --max-time 3 '$OIDC_ISSUER_VAL/.well-known/openid-configuration' >/dev/null 2>&1"; then
        ready=1
        break
      fi
      sleep 2
    done
    if [[ $ready -ne 1 ]]; then
      log "Keycloak did not become ready within 120s"
      exit 1
    fi

    log "Ensuring lab OIDC user 'alice' exists in realm 'supportops'..."
    docker exec supportops-keycloak bash -c "
      set -e
      KCADM=/opt/keycloak/bin/kcadm.sh
      \$KCADM config credentials --server http://127.0.0.1:8080 --realm master \
        --user '${KEYCLOAK_ADMIN:-admin}' --password '${KEYCLOAK_ADMIN_PASSWORD}' >/dev/null
      if ! \$KCADM get users -r supportops -q username=alice | grep -q '\"username\" : \"alice\"'; then
        \$KCADM create users -r supportops -s username=alice -s enabled=true -s email=alice@lab.internal -s firstName=Alice -s lastName=Lab >/dev/null
      fi
      \$KCADM set-password -r supportops --username alice --new-password '${OIDC_TEST_USER_PASSWORD}' >/dev/null
    "

    log "Enabling OIDC validation on api1 and api2..."
    OIDC_ISSUER="$OIDC_ISSUER_VAL" OIDC_JWKS_URL="$OIDC_JWKS_VAL" \
      dc up -d --no-deps --force-recreate api1 api2

    for _ in $(seq 1 20); do
      if tb 'curl -fsS --max-time 3 --cacert /certs/ca.crt https://app.lab.internal/health >/dev/null 2>&1'; then
        log "Keycloak and OIDC-enabled API are ready."
        exit 0
      fi
      sleep 1
    done
    log "API did not come back healthy after enabling OIDC"
    exit 1
    ;;
  down)
    dc --profile auth stop keycloak >/dev/null 2>&1 || true
    dc --profile auth rm -f keycloak >/dev/null 2>&1 || true
    OIDC_ISSUER="" OIDC_JWKS_URL="" dc up -d --no-deps --force-recreate api1 api2 >/dev/null 2>&1 || true
    ;;
  *)
    echo "usage: $0 {up|down}" >&2
    exit 2
    ;;
esac
