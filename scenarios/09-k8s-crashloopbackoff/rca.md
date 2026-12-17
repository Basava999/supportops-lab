# RCA: Deployment rollout blocked by CrashLoopBackOff from invalid ConfigMap DB_PORT

| Field | Value |
|-------|-------|
| Ticket | SUP-1009 |
| Status | Resolved |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

A rollout of `deployment/api` in the `supportops` namespace stalled in `CrashLoopBackOff` because `configmap/api-config` had `DB_PORT: "five432"`, causing Python `int()` parsing to fail at startup. Restoring `DB_PORT: "5432"` and restarting the deployment completed the rollout with `2/2` ready pods.

## Impact

- New pods failed immediately (`CrashLoopBackOff`), blocking deployment rollouts.
- Existing `2/2` pods in the prior ReplicaSet remained healthy (`RollingUpdate` default), keeping Ingress `/health` at `200`.
- Duration in the verified lab cycle: 24 seconds (`15:33:08Z` ConfigMap patched to `15:33:32Z` clean rollout completed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 15:33:07Z–15:33:08Z | Baseline verification passed (`2/2` ready, Ingress `200`). |
| 15:33:08Z | `configmap/api-config` patched with `DB_PORT="five432"` and `deployment/api` restarted. |
| 15:33:14Z–15:33:15Z | `verify.sh` observed `api-6cffd59f74-wdhm2` in `CrashLoopBackOff` (`RESTARTS=1`). |
| 15:33:15Z–15:33:16Z | Diagnosis captured `get pods`, `get events`, `describe pod`, `logs --previous` (`ValueError`), and `get cm`. |
| 15:33:17Z–15:33:32Z | Reapplied `k8s/configmap.yaml` (`DB_PORT="5432"`) and rolled out `deployment/api` cleanly. |
| 15:33:32Z–15:33:33Z | Service verified healthy (`0` crashing pods, `2/2` ready, Ingress `200`). |

## Root cause

`configmap/api-config` held a non-numeric string (`five432`) for `DB_PORT`, causing `Settings.__init__` in `/app/main.py` to throw `ValueError` before uvicorn could bind port `8000`.

## Contributing factors

- Kubernetes ConfigMaps store untyped string values, and no schema/CI check validated integer fields before applying.
- Because `RollingUpdate` kept `2/2` old pods alive, an external `/health` probe alone did not catch the stalled rollout.

## Resolution

Reapplied `k8s/configmap.yaml` (`DB_PORT: "5432"`) and ran `kubectl -n supportops rollout restart deployment/api`, achieving `2/2` ready pods.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Validate ConfigMap schemas (`DB_PORT` numeric) in GitOps/CI before `kubectl apply` | Prevent | Platform Ops |
| Deploy `kube-state-metrics` in Kubernetes clusters and alert on `kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"}` | Detect | SRE |

## Lessons learned

- Always run `kubectl logs <pod> --previous` on `CrashLoopBackOff` pods; `kubectl get pods` and `describe pod` show the restart loop, while `--previous` shows the actual stack trace before exit.
- Keep `RollingUpdate` surge/maxUnavailable conservative so bad config changes do not take down existing healthy replicas.
