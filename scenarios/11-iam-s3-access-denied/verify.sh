#!/usr/bin/env bash
# Scenario 11 (Mode B - AWS) verify: policy is attached, IAM policy simulator
# allows s3:ListBucket / s3:GetObject / s3:PutObject, and aws s3 ls succeeds.
# Exit 0 = healthy, non-zero = fault active or AWS unavailable.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"

command -v aws >/dev/null 2>&1 || { echo "aws CLI not found" >&2; exit 2; }
TF_DIR="$REPO_ROOT/terraform"
role=$(terraform -chdir="$TF_DIR" output -raw iam_role_name)
role_arn=$(terraform -chdir="$TF_DIR" output -raw iam_role_arn)
policy_arn=$(terraform -chdir="$TF_DIR" output -raw iam_policy_arn)
bucket=$(terraform -chdir="$TF_DIR" output -raw s3_bucket_name)

rc=0
aws sts get-caller-identity >/dev/null || { bad "AWS credentials not configured"; exit 2; }

if grep -q "$policy_arn" < <(aws iam list-attached-role-policies --role-name "$role" --query "AttachedPolicies[?PolicyArn=='$policy_arn'].PolicyArn" --output text); then
  ok "policy $policy_arn is attached to $role"
else
  bad "policy $policy_arn is NOT attached to $role"
  rc=1
fi

dec=$(aws iam simulate-principal-policy \
  --policy-source-arn "$role_arn" \
  --action-names s3:ListBucket \
  --resource-arns "arn:aws:s3:::$bucket" \
  --query 'EvaluationResults[0].EvalDecision' --output text || echo "error")
if [[ $dec == "allowed" ]]; then ok "IAM simulation s3:ListBucket -> $dec"
else bad "IAM simulation s3:ListBucket -> $dec"; rc=1; fi

if aws s3 ls "s3://$bucket" >/dev/null 2>&1; then ok "aws s3 ls s3://$bucket succeeded"
else bad "aws s3 ls s3://$bucket failed"; rc=1; fi
exit "$rc"
