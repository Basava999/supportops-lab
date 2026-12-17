#!/usr/bin/env bash
# Manage the local k3d Kubernetes cluster for scenarios 09 and 10.
# Usage: scripts/k8s.sh {up|down|status}
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

CLUSTER=supportops
K8S_DIR="$REPO_ROOT/k8s"

find_k3d() {
  if command -v k3d >/dev/null 2>&1; then
    command -v k3d
  elif [[ -x "$REPO_ROOT/.tools/k3d.exe" ]]; then
    printf '%s' "$REPO_ROOT/.tools/k3d.exe"
  elif [[ -x "$REPO_ROOT/.tools/k3d" ]]; then
    printf '%s' "$REPO_ROOT/.tools/k3d"
  else
    echo "k3d not found in PATH or .tools/. Install k3d or place binary at .tools/k3d" >&2
    exit 1
  fi
}

K3D=$(find_k3d)

case "${1:-}" in
  up)
    if [[ ! -f "$ENV_FILE" ]]; then
      cp "$REPO_ROOT/.env.example" "$ENV_FILE"
    fi
    # Load POSTGRES_PASSWORD without exporting everything blindly.
    # shellcheck disable=SC1090
    source "$ENV_FILE"

    if ! docker image inspect supportops/api:local >/dev/null 2>&1; then
      log "Building supportops/api:local..."
      docker build -t supportops/api:local "$REPO_ROOT/app"
    fi

    if ! grep -q "^${CLUSTER}[[:space:]]" < <("$K3D" cluster list 2>/dev/null); then
      log "Creating k3d cluster '$CLUSTER' (API 127.0.0.1:16443, port 18080 -> Traefik :80)..."
      "$K3D" cluster create "$CLUSTER" \
        --agents 0 \
        --api-port 127.0.0.1:16443 \
        --port "18080:80@loadbalancer" \
        --wait
    else
      log "k3d cluster '$CLUSTER' already exists."
      # On Windows Docker Desktop, host.docker.internal can resolve to the LAN IP.
      cur_srv=$(kubectl config view -o jsonpath="{.clusters[?(@.name==\"k3d-${CLUSTER}\")].cluster.server}" 2>/dev/null || true)
      if [[ $cur_srv == *"host.docker.internal:"* ]]; then
        port=${cur_srv##*:}
        kubectl config set-cluster "k3d-${CLUSTER}" --server="https://127.0.0.1:${port}" >/dev/null
      fi
    fi

    arch=$(uname -m)
    case "$arch" in
      x86_64|amd64) arch=amd64 ;;
      aarch64|arm64) arch=arm64 ;;
    esac
    log "Importing supportops/api:local and postgres:16-alpine (linux/$arch) into k3d..."
    for img in supportops/api:local postgres:16-alpine; do
      docker save "$img" | docker exec -i "k3d-${CLUSTER}-server-0" ctr -n k8s.io images import --platform "linux/${arch}" - >/dev/null
    done

    log "Applying namespace and secret (from .env, never stored in git)..."
    kubectl apply -f "$K8S_DIR/namespace.yaml"
    kubectl -n supportops create secret generic api-secret \
      --from-literal="POSTGRES_PASSWORD=${POSTGRES_PASSWORD}" \
      --dry-run=client -o yaml | kubectl apply -f -

    log "Applying Kubernetes manifests..."
    kubectl apply -f "$K8S_DIR/postgres.yaml"
    kubectl apply -f "$K8S_DIR/configmap.yaml"
    kubectl apply -f "$K8S_DIR/api-deployment.yaml"
    kubectl apply -f "$K8S_DIR/api-service.yaml"
    kubectl apply -f "$K8S_DIR/ingress.yaml"

    log "Waiting for deployments to become ready..."
    kubectl -n supportops rollout status deployment/postgres --timeout=120s
    kubectl -n supportops rollout status deployment/api --timeout=120s

    log "Verifying Traefik Ingress at http://127.0.0.1:18080/health (Host: app.k8s.local)..."
    for _ in $(seq 1 60); do
      if curl --noproxy '*' -fsS --max-time 3 -H "Host: app.k8s.local" http://127.0.0.1:18080/health >/dev/null 2>&1; then
        log "k3d cluster '$CLUSTER' is ready."
        exit 0
      fi
      sleep 2
    done
    log "k3d Ingress did not return 200 within 120s"
    exit 1
    ;;
  down)
    "$K3D" cluster delete "$CLUSTER" || true
    ;;
  status)
    kubectl -n supportops get pods,svc,endpoints,ingress
    ;;
  *)
    echo "usage: $0 {up|down|status}" >&2
    exit 2
    ;;
esac
