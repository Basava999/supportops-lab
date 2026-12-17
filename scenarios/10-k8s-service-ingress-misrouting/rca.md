# RCA: 503 Service Unavailable from Kubernetes Service label selector mismatch

| Field | Value |
|-------|-------|
| Ticket | SUP-1010 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

Traefik Ingress returned `503 Service Unavailable` (`no available server`) for `app.k8s.local` because `service/api` was updated to select `app=supportops-api-v2` while the running pods were labelled `app=supportops-api`. Restoring `selector: app=supportops-api` repopulated `endpoints/api` and immediately restored `200 OK` responses.

## Impact

- 100% of external requests through `api-ingress` returned `503 Service Unavailable`.
- All backend pods remained `1/1 Running` and healthy (`200 OK` via `port-forward`).
- Duration in the verified lab cycle: 8 seconds (`15:33:37Z` Service patched to `15:33:45Z` Service restored and verified).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 15:33:36Z–15:33:37Z | Baseline verification passed (`endpoints/api` populated with `10.42.0.16`, `10.42.0.17`; Ingress `200`). |
| 15:33:37Z | `service/api` selector patched to `app=supportops-api-v2`; `endpoints/api` became `<none>`. |
| 15:33:40Z | `verify.sh` confirmed empty endpoints and `503` on Ingress `/health`. |
| 15:33:40Z–15:33:45Z | Diagnosis captured `503 no available server`, pod labels, `describe svc/ingress`, and `200 OK` via `kubectl port-forward`. |
| 15:33:45Z–15:33:46Z | Reapplied `k8s/api-service.yaml`; endpoints repopulated (`10.42.0.16:8000,10.42.0.17:8000`) and verified `200`. |

## Root cause

`service/api` selector (`app=supportops-api-v2`) did not match the Deployment pod template labels (`app=supportops-api`), resulting in zero backing `Endpoints`/`EndpointSlices`.

## Contributing factors

- Kubernetes `Service` selector edits succeed even when zero pods match, without throwing a validation error or warning event.
- Pod readiness probes continued passing, so `kubectl get pods` looked completely healthy.

## Resolution

Reapplied `k8s/api-service.yaml` (`selector: app: supportops-api`), which immediately matched both running pods and restored Traefik routing.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Validate Deployment/Service label-selector consistency in CI (kustomize/conftest/kubeval) | Prevent | Platform Ops |
| Run an external synthetic probe (`EndpointProbeFailed`) against Ingress and alert on empty Service endpoints via `kube-state-metrics` | Detect | SRE |

## Lessons learned

- Whenever Ingress returns `503` while pods are `1/1 Running`, check `kubectl get endpoints` and compare `describe svc` selectors against `get pods --show-labels`.
- `kubectl port-forward` is the fastest way to prove pod health independently of Service and Ingress routing.
