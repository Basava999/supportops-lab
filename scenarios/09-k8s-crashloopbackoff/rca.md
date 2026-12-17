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
- Duration in the verified lab cycle: 28 seconds (`13:39:46Z` ConfigMap patched to `13:40:14Z` clean rollout completed).

## Timeline (UTC)

| Time | Event |
|------|-------|
| 13:39:45Z–13:39:46Z | Baseline verification passed (`2/2` ready, Ingress `200`). |
| 13:39:46Z–13:39:47Z | `configmap/api-config` patched with `DB_PORT="five432"` and `deployment/api` restarted. |
| 13:39:55Z–13:39:56Z | `verify.sh` observed `api-7c8696577d-bhg2p` in `CrashLoopBackOff` (`RESTARTS=1`). |
| 13:39:56Z–13:39:58Z | Diagnosis captured `get pods`, `get events`, `describe pod`, `logs --previous` (`ValueError`), and `get cm`. |
| 13:39:58Z–13:40:14Z | Reapplied `k8s/configmap.yaml` (`DB_PORT="5432"`) and rolled out `deployment/api` cleanly. |
| 13:40:14Z–13:40:15Z | Service verified healthy (`0` crashing pods, `2/2` ready, Ingress `200`). |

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
