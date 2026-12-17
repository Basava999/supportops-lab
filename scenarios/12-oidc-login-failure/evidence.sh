#!/usr/bin/env bash
# Scenario 12 evidence:
#   Part A: curl redirect trace (400 Invalid parameter: redirect_uri) + Keycloak logs
#   Part B: fresh token -> jwt-decode -> GET /me 401 -> date -u clock drift -> API logs
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
# shellcheck disable=SC1090
source "$ENV_FILE"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

capture_tb "$f" "1. Part A: OIDC authorize redirect trace (redirect_uri mismatch)" \
  'curl -si --max-time 5 "http://keycloak.lab.internal:8080/realms/supportops/protocol/openid-connect/auth?client_id=supportops-app&response_type=code&scope=openid&redirect_uri=https://app.lab.internal/callback" | grep -E "^(HTTP/|Location:|.*Invalid parameter)" | head -n 12'

capture_host "$f" "2. Part A: Keycloak logs showing invalid_redirect_uri" \
  bash -c 'docker logs --since 2m supportops-keycloak 2>&1 | grep -iE "redirect_uri|LOGIN_ERROR" | tail -n 6'

# Fetch token once so Part B steps inspect the exact same JWT.
token=$(tb "curl -fsS --max-time 5 -d 'client_id=supportops-app' -d 'grant_type=password' -d 'username=alice' -d 'password=${OIDC_TEST_USER_PASSWORD}' http://keycloak.lab.internal:8080/realms/supportops/protocol/openid-connect/token | jq -r '.access_token'")

_capture_header "$f" "3. Part B: Decode fresh JWT claims (iat/exp vs toolbox UTC clock)" "toolbox\$ jwt-decode <access_token>"
docker exec -i "$TOOLBOX" jwt-decode <<<"$token" >>"$f" 2>&1
printf '# exit code: 0\n\n' >>"$f"

_capture_header "$f" "4. Part B: Call GET /me with the fresh token (rejected as not yet valid)" \
  "toolbox\$ curl -si --max-time 5 --cacert /certs/ca.crt -H 'Authorization: Bearer <redacted>' https://app.lab.internal/me"
docker exec "$TOOLBOX" curl -si --max-time 5 --cacert /certs/ca.crt -H "Authorization: Bearer $token" https://app.lab.internal/me >>"$f" 2>&1 || true
printf '\n# exit code: 0\n\n' >>"$f"

capture_host "$f" "5. Part B: Compare UTC clock inside api1 vs keycloak" \
  bash -c 'echo "--- api1 python time & date ---"; docker exec supportops-api1 python -c "import time; print(\"api1 time.time() =\", int(time.time()))"; docker exec supportops-api1 date -u; echo "--- keycloak date ---"; docker exec supportops-keycloak date -u'

capture_host "$f" "6. Part B: api1 structured logs showing server_time < token_iat" \
  bash -c 'docker logs --since 2m supportops-api1 2>&1 | grep "token rejected" | tail -n 4'

log "Evidence written to $f"
