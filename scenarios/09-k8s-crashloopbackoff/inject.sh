#!/usr/bin/env bash
# Scenario 09 fault: set DB_PORT="five432" in ConfigMap api-config and restart
# deployment/api. Python's int(os.getenv("DB_PORT")) raises ValueError at import
# time, putting the new pod into CrashLoopBackOff while old ReplicaSet keeps
# serving (RollingUpdate).
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Patching configmap/api-config with invalid DB_PORT='five432'"
kubectl -n supportops patch configmap api-config --type merge -p '{"data":{"DB_PORT":"five432"}}'
kubectl -n supportops rollout restart deployment/api

log "Waiting up to 60s for a pod to enter CrashLoopBackOff..."
for _ in $(seq 1 30); do
  if grep -qE 'CrashLoopBackOff|Error' < <(kubectl -n supportops get pods -l app=supportops-api --no-headers); then
    kubectl -n supportops get pods -l app=supportops-api
    exit 0
  fi
  sleep 2
done
log "Pod did not reach CrashLoopBackOff within 60s"
kubectl -n supportops get pods -l app=supportops-api
exit 1
