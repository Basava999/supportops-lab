#!/usr/bin/env bash
# Scenario 12 verify:
#   1. Keycloak /auth accepts redirect_uri=https://app.lab.internal/callback (HTTP 200)
#   2. Fresh bearer token for alice works against GET https://app.lab.internal/me (HTTP 200)
# Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
# shellcheck disable=SC1090
source "$ENV_FILE"

rc=0
auth_code=$(tb 'curl -s -o /dev/null -w "%{http_code}" --max-time 5 "http://keycloak.lab.internal:8080/realms/supportops/protocol/openid-connect/auth?client_id=supportops-app&response_type=code&scope=openid&redirect_uri=https://app.lab.internal/callback"' || true)
if [[ $auth_code == 200 ]]; then ok "Keycloak auth redirect_uri check -> HTTP $auth_code"
else bad "Keycloak auth redirect_uri check -> HTTP ${auth_code:-000}"; rc=1; fi

token=$(tb "curl -fsS --max-time 5 -d 'client_id=supportops-app' -d 'grant_type=password' -d 'username=alice' -d 'password=${OIDC_TEST_USER_PASSWORD}' http://keycloak.lab.internal:8080/realms/supportops/protocol/openid-connect/token | jq -r '.access_token'" 2>/dev/null || true)
if [[ -z $token || $token == "null" ]]; then
  bad "failed to obtain bearer token from Keycloak"
  return_rc=1
  exit "$return_rc"
fi

me_out=$(tb "curl -s -w '\nhttp=%{http_code}' --max-time 5 --cacert /certs/ca.crt -H 'Authorization: Bearer $token' https://app.lab.internal/me" || true)
me_code=$(echo "$me_out" | awk -F= '/^http=/ {print $2}')
if [[ $me_code == 200 ]] && echo "$me_out" | grep -q '"user":"alice"'; then
  ok "GET /me with fresh bearer token -> 200 (user=alice)"
else
  bad "GET /me failed -> $me_out"
  rc=1
fi
exit "$rc"
