#!/usr/bin/env bash
# Local equivalent of CI lint jobs, using containers so no local installs are needed.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

cd "$REPO_ROOT"
rc=0

log "shellcheck"
mapfile -t files < <(git ls-files '*.sh')
docker run --rm -v "$REPO_ROOT:/mnt" -w /mnt koalaman/shellcheck:stable -x "${files[@]}" || rc=1

log "docker compose config"
tmp_env="$(mktemp)"
cp .env.example "$tmp_env"
env_arg=$(cygpath -m "$tmp_env" 2>/dev/null || printf '%s' "$tmp_env")
docker compose -f compose/docker-compose.yml --env-file "$env_arg" --profile auth --profile vpn config -q || rc=1
docker compose -f compose/docker-compose.yml -f compose/docker-compose.skew.yml --env-file "$env_arg" config -q || rc=1
rm -f "$tmp_env"

log "markdownlint"
docker run --rm -v "$REPO_ROOT:/workdir" davidanson/markdownlint-cli2:v0.17.2 '**/*.md' || rc=1

if [[ -d terraform ]]; then
  log "terraform fmt"
  docker run --rm -v "$REPO_ROOT/terraform:/tf" -w /tf hashicorp/terraform:1.9 fmt -check -recursive || rc=1
fi

exit "$rc"
