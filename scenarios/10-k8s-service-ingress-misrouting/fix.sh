#!/usr/bin/env bash
# Scenario 10 fix: reapply k8s/api-service.yaml (selector app=supportops-api).
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Restoring k8s/api-service.yaml"
kubectl apply -f "$REPO_ROOT/k8s/api-service.yaml"

for _ in $(seq 1 15); do
  if [[ -n $(kubectl -n supportops get endpoints api -o jsonpath='{.subsets[0].addresses[0].ip}' 2>/dev/null || true) ]]; then
    kubectl -n supportops get endpoints api
    exit 0
  fi
  sleep 1
done
log "Service endpoints did not repopulate within 15s"
exit 1
