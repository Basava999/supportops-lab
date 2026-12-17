#!/usr/bin/env bash
# Scenario 10 fault: patch Service `api` selector to a non-existent label
# (app=supportops-api-v2). Pods stay 1/1 Ready, but Endpoints becomes empty and
# Traefik Ingress returns 503 Service Unavailable.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

log "Patching service/api selector to app=supportops-api-v2 (mismatch with pod labels)"
kubectl -n supportops patch service api --type merge -p '{"spec":{"selector":{"app":"supportops-api-v2"}}}'
sleep 2
kubectl -n supportops get endpoints api
