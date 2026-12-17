# Diagnosis log: Kubernetes Service and Ingress misrouting (503)

Ticket: SUP-1010. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: Reproduce the 503 through Traefik Ingress

- **Hypothesis:** Traefik cannot reach any healthy backend for `api:80`.
- **Command:** `curl -i -H "Host: app.k8s.local" http://127.0.0.1:18080/health`
- **Output (excerpt):**

  ```text
  HTTP/1.1 503 Service Unavailable
  no available server
  ```

- **Conclusion:** Traefik itself is reachable and answering, and explicitly reports `no available server` for the Ingress backend.

## Step 2: Check pod status, pod labels, Services, Endpoints, and Ingress

- **Command:** `kubectl -n supportops get pods --show-labels` and `kubectl -n supportops get svc,endpoints,ingress`
- **Output (excerpt):**

  ```text
  NAME                        READY   STATUS    RESTARTS   AGE   LABELS
  api-79fd4d5b87-gtk7r        1/1     Running   0          41s   app=supportops-api,pod-template-hash=79fd4d5b87
  api-79fd4d5b87-kltck        1/1     Running   0          33s   app=supportops-api,pod-template-hash=79fd4d5b87

  NAME                 ENDPOINTS        AGE
  endpoints/api        <none>           64s
  endpoints/postgres   10.42.0.9:5432   65s
  ```

- **Conclusion:** Both API pods are `1/1 Running` with label `app=supportops-api`, yet `endpoints/api` is `<none>`.

## Step 3: Describe `svc/api` and `ingress/api-ingress`

- **Command:** `kubectl -n supportops describe svc api` and `kubectl -n supportops describe ingress api-ingress`
- **Output (excerpt):**

  ```text
  Name:                     api
  Selector:                 app=supportops-api-v2
  Port:                     http  80/TCP
  TargetPort:               8000/TCP
  Endpoints:
  ---
  Rules:
    Host           Path  Backends
    app.k8s.local  /     api:80 ()
  ```

- **Conclusion:** Confirmed selector mismatch: `svc/api` selects `app=supportops-api-v2`, whereas the pods carry `app=supportops-api`, leaving `api:80 ()` with zero endpoints.

## Step 4: Bypass Service/Ingress with `kubectl port-forward`

- **Command:** `kubectl -n supportops port-forward pod/api-79fd4d5b87-gtk7r 18001:8000` + `curl -i http://127.0.0.1:18001/health`
- **Output (excerpt):**

  ```text
  HTTP/1.1 200 OK
  {"status":"ok","db":"ok","replica":"api-79fd4d5b87-gtk7r"}
  ```

- **Conclusion:** Direct pod port-forward succeeded with `200 OK`, proving the pods and PostgreSQL are healthy and isolating the outage entirely to the Service selector.

## Conclusion

`service/api` used selector `app=supportops-api-v2` instead of `app=supportops-api`, resulting in empty `Endpoints` (`<none>`) and Traefik returning `503 no available server`. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
