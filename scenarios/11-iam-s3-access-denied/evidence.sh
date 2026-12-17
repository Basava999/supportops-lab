#!/usr/bin/env bash
# Scenario 11 (Mode B - AWS) evidence: sts get-caller-identity -> s3 ls ->
# attached role policies -> simulate-principal-policy -> CloudTrail DetachRolePolicy.
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/../../scripts/lib.sh"
HERE="$(cd "$(dirname "$0")" && pwd)"

command -v aws >/dev/null 2>&1 || { echo "aws CLI not found" >&2; exit 2; }
TF_DIR="$REPO_ROOT/terraform"
role=$(terraform -chdir="$TF_DIR" output -raw iam_role_name)
role_arn=$(terraform -chdir="$TF_DIR" output -raw iam_role_arn)
bucket=$(terraform -chdir="$TF_DIR" output -raw s3_bucket_name)

f=$(evidence_file "$HERE" diagnosis.txt)

capture_host "$f" "1. Confirm active IAM identity" aws sts get-caller-identity
capture_host "$f" "2. Reproduce S3 access failure" aws s3 ls "s3://$bucket"
capture_host "$f" "3. List policies attached to edge IAM role ($role)" \
  aws iam list-attached-role-policies --role-name "$role"
capture_host "$f" "4. Simulate s3:ListBucket and s3:PutObject for $role_arn" \
  aws iam simulate-principal-policy \
    --policy-source-arn "$role_arn" \
    --action-names s3:ListBucket s3:PutObject \
    --resource-arns "arn:aws:s3:::$bucket" "arn:aws:s3:::$bucket/*"
capture_host "$f" "5. Recent CloudTrail IAM DetachRolePolicy events" \
  aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=DetachRolePolicy --max-results 5

log "Evidence written to $f"
