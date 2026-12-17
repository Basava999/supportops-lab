#!/usr/bin/env bash
# Scenario 11 (Mode B - AWS) fix: reattach the least-privilege S3 policy to the edge IAM role.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

command -v aws >/dev/null 2>&1 || { echo "aws CLI not found" >&2; exit 2; }
TF_DIR="$REPO_ROOT/terraform"
role=$(terraform -chdir="$TF_DIR" output -raw iam_role_name)
policy_arn=$(terraform -chdir="$TF_DIR" output -raw iam_policy_arn)

log "Reattaching policy $policy_arn to role $role"
aws iam attach-role-policy --role-name "$role" --policy-arn "$policy_arn"
