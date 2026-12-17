#!/usr/bin/env bash
# Scenario 09 fix: reapply k8s/configmap.yaml (DB_PORT="5432") and trigger rollout.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Restoring k8s/configmap.yaml and restarting deployment/api"
kubectl apply -f "$REPO_ROOT/k8s/configmap.yaml"
kubectl -n supportops rollout restart deployment/api
kubectl -n supportops rollout status deployment/api --timeout=120s
