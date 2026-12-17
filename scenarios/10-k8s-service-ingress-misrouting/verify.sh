#!/usr/bin/env bash
# Scenario 10 verify: Service `api` has >= 1 endpoint IP and Ingress returns 200.
# Exit 0 = healthy, 1 = fault active.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
eps=$(kubectl -n supportops get endpoints api -o jsonpath='{.subsets[0].addresses[*].ip}' 2>/dev/null || true)
if [[ -n $eps ]]; then ok "service/api endpoints: $eps"
else bad "service/api has NO endpoints (<none>)"; rc=1; fi

code=$(curl --noproxy '*' -s -o /dev/null -w "%{http_code}" --max-time 5 -H "Host: app.k8s.local" http://127.0.0.1:18080/health || true)
if [[ $code == 200 ]]; then ok "Ingress /health -> $code"
else bad "Ingress /health -> ${code:-000}"; rc=1; fi
exit "$rc"
