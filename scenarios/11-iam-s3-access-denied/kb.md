# KB-1011: EC2 instance or IAM role receives AccessDenied on S3

**Applies to:** AWS IAM, EC2 Instance Profiles, Amazon S3 (Mode B)

## Symptoms

- `aws s3 ls s3://<bucket>` or `PutObject` fails with `An error occurred (AccessDenied) when calling the ListObjectsV2 operation: Access Denied`.
- Network reachability and S3 bucket existence are intact.

## Cause

The IAM role used by the EC2 instance is missing an explicit `Allow` for the required S3 actions (`s3:ListBucket` on the bucket ARN, `s3:GetObject`/`s3:PutObject` on `bucket/*`) — for example after a policy was detached — resulting in an IAM implicit deny.

## Resolution

1. Confirm which IAM principal is active:

   ```bash
   aws sts get-caller-identity
   ```

2. Check attached policies on the role and simulate the failing S3 action:

   ```bash
   aws iam list-attached-role-policies --role-name <role-name>
   aws iam simulate-principal-policy \
     --policy-source-arn <role-arn> \
     --action-names s3:ListBucket s3:PutObject \
     --resource-arns arn:aws:s3:::<bucket> arn:aws:s3:::<bucket>/*
   ```

3. Check CloudTrail for recent `DetachRolePolicy` changes and reattach the least-privilege policy:

   ```bash
   aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=DetachRolePolicy --max-results 5
   aws iam attach-role-policy --role-name <role-name> --policy-arn <policy-arn>
   ```

## Verification

```bash
aws iam simulate-principal-policy --policy-source-arn <role-arn> --action-names s3:ListBucket --resource-arns arn:aws:s3:::<bucket>
aws s3 ls s3://<bucket>
```

Expected: `EvalDecision` is `allowed` and `aws s3 ls` exits `0`.

## Prevention

- Apply all IAM role/policy changes through Terraform rather than manual CLI/console edits.
- Keep permissions scoped to the exact bucket ARN and required actions.

## Monitoring

- **Mode A Compose gap noted:** Local Prometheus does not monitor AWS IAM APIs. In AWS, create an EventBridge rule on CloudTrail `DetachRolePolicy` / `DeleteRolePolicy` events.

## Related articles

- [AWS Security Group variant (Scenario 01)](../01-firewall-blocked-port/aws-variant.md)
