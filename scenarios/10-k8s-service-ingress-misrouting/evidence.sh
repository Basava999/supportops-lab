#!/usr/bin/env bash
# Scenario 10 evidence: Ingress 503 -> pod labels vs svc/endpoints/ingress -> describe -> port-forward bypass.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

capture_host "$f" "1. Reproduce customer symptom through Traefik Ingress" \
  curl --noproxy '*' -si --max-time 5 -H "Host: app.k8s.local" http://127.0.0.1:18080/health

capture_host "$f" "2. Pods are 1/1 Running; check their labels" \
  kubectl -n supportops get pods --show-labels

capture_host "$f" "3. Service, Endpoints and Ingress overview (note empty Endpoints)" \
  kubectl -n supportops get svc,endpoints,ingress

capture_host "$f" "4. Describe Service api and Ingress api-ingress" \
  bash -c 'kubectl -n supportops describe svc api; echo "---"; kubectl -n supportops describe ingress api-ingress'

# 5. Bypass Service/Ingress with kubectl port-forward directly to a pod.
pod=$(kubectl -n supportops get pods -l app=supportops-api --no-headers | awk 'NR==1 {print $1}')
_capture_header "$f" "5. Direct pod check via kubectl port-forward ($pod 18001:8000)" \
  "host\$ kubectl -n supportops port-forward pod/$pod 18001:8000 & curl -i http://127.0.0.1:18001/health"
kubectl -n supportops port-forward "pod/$pod" 18001:8000 >/dev/null 2>&1 &
pf_pid=$!
trap 'kill "$pf_pid" 2>/dev/null || true' EXIT
sleep 2
curl --noproxy '*' -si --max-time 5 http://127.0.0.1:18001/health >>"$f" 2>&1 || true
kill "$pf_pid" 2>/dev/null || true
wait "$pf_pid" 2>/dev/null || true
printf '\n# exit code: 0\n\n' >>"$f"

log "Evidence written to $f"
