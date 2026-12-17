#!/usr/bin/env bash
# Scenario 11 (Mode B - AWS) fault: detach the least-privilege S3 policy from the
# edge EC2 IAM role. Reversible via fix.sh.
# Requires: AWS CLI configured + `make tf-apply` already run.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

command -v aws >/dev/null 2>&1 || { echo "aws CLI not found" >&2; exit 2; }
TF_DIR="$REPO_ROOT/terraform"
role=$(terraform -chdir="$TF_DIR" output -raw iam_role_name)
policy_arn=$(terraform -chdir="$TF_DIR" output -raw iam_policy_arn)

log "Detaching policy $policy_arn from role $role"
aws iam detach-role-policy --role-name "$role" --policy-arn "$policy_arn"
log "Fault active: IAM role $role no longer has S3 permissions (allow ~10s for IAM propagation)."
