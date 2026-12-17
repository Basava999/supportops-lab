#!/usr/bin/env bash
# Lab lifecycle: up / down / status / shell.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

ensure_env() {
  if [[ ! -f "$ENV_FILE" ]]; then
    cp "$REPO_ROOT/.env.example" "$ENV_FILE"
    log "Created .env from .env.example (lab-only values; edit if you like)."
  fi
}

cmd=${1:-}
case "$cmd" in
  up)
    ensure_env
    log "Building images and starting the lab (first run takes a few minutes)..."
    dc up -d --build
    log "Waiting for the API to become healthy behind nginx..."
    for _ in $(seq 1 60); do
      if tb 'curl -fsS --max-time 3 --cacert /certs/ca.crt https://app.lab.internal/health' >/dev/null 2>&1; then
        log "Lab is up. Try: make shell   then   curl --cacert /certs/ca.crt https://app.lab.internal/whoami"
        exit 0
      fi
      sleep 2
    done
    log "Lab started but https://app.lab.internal/health is not answering yet. Run: make status"
    exit 1
    ;;
  down)
    ensure_env
    # -v removes named volumes too, so the next `make up` is a clean slate.
    dc --profile auth --profile vpn down -v --remove-orphans
    ;;
  status)
    ensure_env
    dc --profile auth --profile vpn ps --format 'table {{.Name}}\t{{.Status}}\t{{.Ports}}'
    ;;
  shell)
    docker exec -it "$TOOLBOX" bash
    ;;
  *)
    echo "usage: $0 {up|down|status|shell}" >&2
    exit 2
    ;;
esac
