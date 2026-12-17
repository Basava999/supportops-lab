# Diagnosis log: Kubernetes Pod stuck in CrashLoopBackOff

Ticket: SUP-1009. All output excerpts are copied from [`evidence/diagnosis.txt`](evidence/diagnosis.txt).

## Step 1: List pods in `supportops`

- **Hypothesis:** One or more new ReplicaSet pods are crashing while older pods remain up under the RollingUpdate strategy.
- **Command:** `kubectl -n supportops get pods -o wide`
- **Output (excerpt):**

  ```text
  NAME                        READY   STATUS             RESTARTS     AGE   IP           NODE
  api-78b6f4b59f-jlvfb        1/1     Running            0            21s   10.42.0.11   k3d-supportops-server-0
  api-78b6f4b59f-vsplh        1/1     Running            0            21s   10.42.0.10   k3d-supportops-server-0
  api-7c8696577d-bhg2p        0/1     CrashLoopBackOff   1 (5s ago)   10s   10.42.0.12   k3d-supportops-server-0
  postgres-7f475b6bcf-22h8f   1/1     Running            0            22s   10.42.0.9    k3d-supportops-server-0
  ```

- **Conclusion:** Confirmed `api-7c8696577d-bhg2p` is in `CrashLoopBackOff` (`RESTARTS=1`), while `postgres` and the two old `api` pods are `1/1 Running`.

## Step 2: Check namespace events and `kubectl describe pod`

- **Command:** `kubectl -n supportops get events --sort-by=.lastTimestamp` and `kubectl -n supportops describe pod api-7c8696577d-bhg2p`
- **Output (excerpt):**

  ```text
  Normal   Pulled     7s (x2 over 9s)  kubelet  Container image "supportops/api:local" already present on machine
  Normal   Started    7s (x2 over 9s)  kubelet  Container started
  Warning  BackOff    4s (x2 over 5s)  kubelet  Back-off restarting failed container api in pod api-7c8696577d-bhg2p_supportops
  ```

- **Conclusion:** Image pull and scheduling succeeded (`Pulled`, `Started`); the container itself exited right after starting.

## Step 3: Read previous container logs (`kubectl logs --previous`)

- **Hypothesis:** Startup crashed due to an unhandled exception reading environment/ConfigMap settings.
- **Command:** `kubectl -n supportops logs api-7c8696577d-bhg2p --previous`
- **Output (excerpt):**

  ```text
  File "/app/main.py", line 51, in <module>
    settings = Settings()
  File "/app/main.py", line 41, in __init__
    self.db_port = int(os.getenv("DB_PORT", "5432"))
  ValueError: invalid literal for int() with base 10: 'five432'
  ```

- **Conclusion:** Confirmed startup failure: `DB_PORT` was set to `'five432'` instead of an integer.

## Step 4: Inspect `ConfigMap api-config`

- **Command:** `kubectl -n supportops get configmap api-config -o yaml`
- **Output (excerpt):**

  ```yaml
  data:
    DATA_DIR: /data
    DB_HOST: postgres
    DB_NAME: supportops
    DB_PORT: five432
    DB_USER: supportops
  ```

- **Conclusion:** `configmap/api-config` contains `DB_PORT: five432`, which directly caused `ValueError` at module import time.

## Conclusion

`configmap/api-config` had `DB_PORT: five432`, causing every new `api` pod to raise `ValueError` on startup and enter `CrashLoopBackOff`. See [`evidence/diagnosis.txt`](evidence/diagnosis.txt) and [`evidence/cycle.txt`](evidence/cycle.txt).
