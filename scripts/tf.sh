#!/usr/bin/env bash
# Wrapper for Mode B Terraform (plan / apply / destroy) with an explicit cost warning.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

TF_DIR="$REPO_ROOT/terraform"
cmd=${1:-}

tf() {
  if command -v terraform >/dev/null 2>&1; then
    terraform -chdir="$TF_DIR" "$@"
  else
    docker run --rm -i \
      -v "$TF_DIR:/tf" -w /tf \
      -v "$HOME/.aws:/root/.aws:ro" \
      -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_SESSION_TOKEN -e AWS_REGION -e AWS_DEFAULT_REGION \
      hashicorp/terraform:1.9 "$@"
  fi
}

case "$cmd" in
  plan)
    tf init -input=false
    tf plan
    ;;
  apply)
    cat <<'WARN'
========================================================================
COST WARNING (Mode B - AWS)
This will create real AWS resources (2x EC2, VPC, S3, Budgets alarm).
Even with t3.micro, verify Free Tier eligibility for your account/region.
Run `make tf-destroy` as soon as you finish to avoid ongoing charges.
========================================================================
WARN
    read -r -p "Type 'yes' to continue with terraform apply: " ans
    if [[ $ans != "yes" ]]; then
      echo "Aborted."
      exit 1
    fi
    tf init -input=false
    tf apply
    ;;
  destroy)
    tf destroy
    ;;
  *)
    echo "usage: $0 {plan|apply|destroy}" >&2
    exit 2
    ;;
esac
