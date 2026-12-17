# KB-1009: Kubernetes Pod stuck in CrashLoopBackOff after ConfigMap or env change

**Applies to:** Kubernetes (`k3d` / `k3s`), namespace `supportops`, `deployment/api`

## Symptoms

- `kubectl -n supportops get pods` shows a new pod in `CrashLoopBackOff` or `Error` with `RESTARTS > 0`.
- `kubectl describe pod` shows `Pulled`, `Created`, `Started`, followed by `Warning BackOff`.
- `kubectl logs <pod> --previous` reports a startup configuration error (e.g. `ValueError: invalid literal for int() with base 10: 'five432'`).

## Cause

The container exited immediately on startup due to an invalid environment variable or ConfigMap/Secret key value, causing `kubelet` to restart it with exponential backoff (`CrashLoopBackOff`).

## Resolution

1. Identify the failing pod and inspect its exit reason and previous container logs:

   ```bash
   kubectl -n supportops get pods -o wide
   kubectl -n supportops describe pod <pod-name>
   kubectl -n supportops logs <pod-name> --previous
   ```

2. Inspect and fix the invalid ConfigMap or Secret (`api-config`):

   ```bash
   kubectl -n supportops get configmap api-config -o yaml
   kubectl apply -f k8s/configmap.yaml
   ```

3. Restart the deployment (ConfigMap edits do not auto-restart pods unless checksum-annotated) and watch the rollout:

   ```bash
   kubectl -n supportops rollout restart deployment/api
   kubectl -n supportops rollout status deployment/api
   ```

## Verification

```bash
kubectl -n supportops get pods -l app=supportops-api
curl -fsS -H "Host: app.k8s.local" http://127.0.0.1:18080/health
```

Expected: `2/2` pods `Running` with `0` restarts on the new ReplicaSet and HTTP `200`.

## Prevention

- Validate ConfigMap keys/types in CI before applying manifests.
- Use immutable ConfigMaps or rollout checksum annotations so config updates are tracked cleanly.

## Monitoring

- **Mode A Compose gap noted:** Mode A Prometheus monitors the Compose stack (`api`, `blackbox`, `cadvisor`, `node-exporter`) and does **not** run `kube-state-metrics` inside k3d. In Kubernetes, add `kube-state-metrics` and alert on `kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"} > 0`. (Note that `EndpointProbeFailed` would not fire during a `RollingUpdate` while old pods remain `Ready`.)

## Related articles

- [KB-1010: Kubernetes Service or Ingress returns 503](../10-k8s-service-ingress-misrouting/kb.md)
- [KB-1008: High CPU saturation and container OOM kills](../08-high-cpu-memory-oom/kb.md)
