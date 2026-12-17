#!/usr/bin/env bash
# Scenario 09 verify: no pods in CrashLoopBackOff/Error, deployment/api has 2/2
# ready replicas, and Traefik Ingress /health returns 200. Exit 0 = healthy.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

rc=0
bad_pods=$(kubectl -n supportops get pods -l app=supportops-api --no-headers | awk '$2 != "1/1" && $3 != "Terminating"' || true)
if [[ -z $bad_pods ]]; then
  ok "all pods ready (1/1) and none in CrashLoopBackOff or Error"
else
  bad "unhealthy/crashing pods found: $bad_pods"
  rc=1
fi

ready=$(kubectl -n supportops get deployment api -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)
if [[ $ready == "2" ]]; then ok "deployment/api readyReplicas=$ready"
else bad "deployment/api readyReplicas=${ready:-0} (expected 2)"; rc=1; fi

code=$(curl --noproxy '*' -s -o /dev/null -w "%{http_code}" --max-time 5 -H "Host: app.k8s.local" http://127.0.0.1:18080/health || true)
if [[ $code == 200 ]]; then ok "Ingress http://127.0.0.1:18080/health (Host: app.k8s.local) -> $code"
else bad "Ingress /health -> ${code:-000}"; rc=1; fi
exit "$rc"
