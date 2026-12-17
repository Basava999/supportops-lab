# KB-1010: Kubernetes Service or Ingress returns 503 while all pods are Ready

**Applies to:** Kubernetes (`k3d` / `k3s`), Traefik Ingress, namespace `supportops`

## Symptoms

- External requests to `http://app.k8s.local` return `503 Service Unavailable` (`no available server`).
- `kubectl -n supportops get pods` shows all pods `1/1 Running` with `0` restarts.
- `kubectl -n supportops get endpoints api` shows `<none>`.

## Cause

The Kubernetes `Service` (`service/api`) selector does not match the labels on the target pods (or `targetPort` does not match the container's listening port), so Kubernetes creates zero `Endpoints` and the Ingress controller has no backend to route to.

## Resolution

1. Check `Endpoints` and compare pod labels against the Service selector and `TargetPort`:

   ```bash
   kubectl -n supportops get pods --show-labels
   kubectl -n supportops get svc,endpoints,ingress
   kubectl -n supportops describe svc api
   kubectl -n supportops describe ingress api-ingress
   ```

2. Confirm a pod itself responds when bypassing Service and Ingress:

   ```bash
   kubectl -n supportops port-forward pod/<pod-name> 18001:8000
   curl -i http://127.0.0.1:18001/health
   ```

3. Fix the selector (or `targetPort`) in `k8s/api-service.yaml` and reapply:

   ```bash
   kubectl apply -f k8s/api-service.yaml
   ```

## Verification

```bash
kubectl -n supportops get endpoints api
curl -fsS -H "Host: app.k8s.local" http://127.0.0.1:18080/health
```

Expected: `endpoints/api` lists two `<pod-ip>:8000` addresses and Ingress returns HTTP `200`.

## Prevention

- Manage Service and Deployment labels together via Helm/Kustomize or CI selector checks.
- Verify `kubectl get endpoints <svc>` as part of every rollout gate.

## Monitoring

- **`EndpointProbeFailed`** (when pointing `blackbox-exporter` at the Ingress endpoint) catches `503` immediately.
- **Mode A Compose gap noted:** Mode A Prometheus does not run inside k3d; in a production Kubernetes cluster, pair `blackbox-exporter` with `kube-state-metrics` (`kube_endpoint_address_available == 0`).

## Related articles

- [KB-1009: Kubernetes Pod stuck in CrashLoopBackOff](../09-k8s-crashloopbackoff/kb.md)
- [KB-1006: Intermittent 500 errors behind load balancer](../06-lb-failing-backend/kb.md)
