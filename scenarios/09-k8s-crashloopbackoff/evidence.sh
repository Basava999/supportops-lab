#!/usr/bin/env bash
# Scenario 09 evidence: pods -> events -> describe pod -> logs --previous -> ConfigMap YAML.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"
f=$(evidence_file "$HERE" diagnosis.txt)

pod=$(kubectl -n supportops get pods -l app=supportops-api --no-headers | awk '/CrashLoopBackOff|Error/ {print $1; exit}')
if [[ -z $pod ]]; then
  pod=$(kubectl -n supportops get pods -l app=supportops-api --sort-by=.metadata.creationTimestamp --no-headers | awk 'END {print $1}')
fi

capture_host "$f" "1. Pod status in namespace supportops" \
  kubectl -n supportops get pods -o wide

capture_host "$f" "2. Recent namespace events" \
  bash -c 'kubectl -n supportops get events --sort-by=.lastTimestamp | tail -n 15'

capture_host "$f" "3. Describe failing pod ($pod)" \
  bash -c "kubectl -n supportops describe pod '$pod' | tail -n 35"

capture_host "$f" "4. Previous container logs from $pod (kubectl logs --previous)" \
  kubectl -n supportops logs "$pod" --previous

capture_host "$f" "5. ConfigMap api-config contents" \
  kubectl -n supportops get configmap api-config -o yaml

log "Evidence written to $f"
