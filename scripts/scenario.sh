#!/usr/bin/env bash
# Scenario dispatcher:  scenario.sh <inject|fix|verify|evidence|cycle> <NN>
#
# cycle = the acceptance test for one scenario, logged to evidence/cycle.txt:
#   verify (expect PASS) -> inject -> verify (expect FAIL) -> evidence -> fix -> verify (expect PASS)
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

action=${1:-}
num=${2:-}
if [[ -z "$action" || -z "$num" ]]; then
  echo "usage: $0 <inject|fix|verify|evidence|cycle> <NN>   e.g. $0 verify 01" >&2
  exit 2
fi
num=$(printf '%02d' "$((10#$num))")

shopt -s nullglob
dirs=("$REPO_ROOT"/scenarios/"$num"-*/)
shopt -u nullglob
if [[ ${#dirs[@]} -ne 1 ]]; then
  echo "scenario $num not found under scenarios/" >&2
  exit 2
fi
dir=${dirs[0]%/}

run() {
  local script="$dir/$1.sh"
  shift
  if [[ ! -f "$script" ]]; then
    echo "$script does not exist" >&2
    return 2
  fi
  bash "$script" "$@"
}

case "$action" in
  inject|fix|verify|evidence)
    shift 2
    run "$action" "$@"
    ;;
  cycle)
    shift 2
    mkdir -p "$dir/evidence"
    out="$dir/evidence/cycle.txt"
    {
      echo "# Acceptance cycle for scenario $num, started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
      echo "# Host: $(uname -s) | $(docker version --format 'docker {{.Server.Version}} on {{.Server.Os}}/{{.Server.Arch}}' 2>/dev/null)"
      echo
      log "STEP 1/6 verify (baseline, expect PASS)"
      if run verify "$@"; then base=PASS; else base=FAIL; fi
      log "baseline verify: $base"
      echo
      log "STEP 2/6 inject"
      run inject "$@"
      echo
      log "STEP 3/6 verify (fault active, expect FAIL)"
      if run verify "$@"; then during=PASS; else during=FAIL; fi
      log "verify with fault: $during"
      echo
      log "STEP 4/6 evidence (diagnosis commands -> evidence/)"
      run evidence "$@"
      echo
      log "STEP 5/6 fix"
      run fix "$@"
      echo
      log "STEP 6/6 verify (after fix, expect PASS)"
      after=FAIL
      # Some fixes need a few seconds to settle (DNS reload, nginx health). Retry briefly.
      for _ in 1 2 3 4 5 6; do
        if run verify "$@"; then after=PASS; break; fi
        sleep 5
      done
      log "verify after fix: $after"
      echo
      if [[ $base == PASS && $during == FAIL && $after == PASS ]]; then
        log "RESULT: CYCLE OK (baseline PASS, fault FAIL, fixed PASS)"
      else
        log "RESULT: CYCLE BROKEN (baseline=$base fault=$during fixed=$after)"
      fi
    } 2>&1 | tee "$out"
    grep -q 'RESULT: CYCLE OK' "$out"
    ;;
  *)
    echo "unknown action: $action" >&2
    exit 2
    ;;
esac
