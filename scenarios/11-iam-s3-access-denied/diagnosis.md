# Diagnosis log: IAM AccessDenied on S3 bucket (Mode B - AWS)

Ticket: SUP-1011. **Status: `UNVERIFIED`** (requires live AWS credentials and `make tf-apply`; no outputs are fabricated).

## Step 1: Verify the active IAM caller identity

- **Hypothesis:** Confirm which IAM principal or role is making the failing S3 call.
- **Command:** `aws sts get-caller-identity`
- **Output (excerpt):**

  ```text
  [PASTE REAL OUTPUT HERE]
  ```

- **Conclusion:** `[PASTE REAL OUTPUT HERE]`

## Step 2: Reproduce the S3 failure and check bucket existence

- **Command:** `aws s3 ls "s3://$BUCKET"`
- **Output (excerpt):**

  ```text
  [PASTE REAL OUTPUT HERE]
  ```

- **Conclusion:** `[PASTE REAL OUTPUT HERE]`

## Step 3: Inspect policies attached to the IAM role and simulate evaluation

- **Hypothesis:** The least-privilege S3 policy was detached or modified, causing an implicit deny.
- **Command:** `aws iam list-attached-role-policies --role-name "$ROLE"` and `aws iam simulate-principal-policy --policy-source-arn "$ROLE_ARN" --action-names s3:ListBucket s3:PutObject --resource-arns "arn:aws:s3:::$BUCKET" "arn:aws:s3:::$BUCKET/*"`
- **Output (excerpt):**

  ```text
  [PASTE REAL OUTPUT HERE]
  ```

- **Conclusion:** `[PASTE REAL OUTPUT HERE]`

## Step 4: Check CloudTrail event history for `DetachRolePolicy`

- **Command:** `aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=DetachRolePolicy --max-results 5`
- **Output (excerpt):**

  ```text
  [PASTE REAL OUTPUT HERE]
  ```

- **Conclusion:** `[PASTE REAL OUTPUT HERE]`

## Conclusion

Run `make inject S=11` and `make evidence S=11` against Mode B Terraform, then replace the placeholders above from [`evidence/README.md`](evidence/README.md) (`evidence/diagnosis.txt`).
