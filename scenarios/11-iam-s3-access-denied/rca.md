# RCA: S3 AccessDenied caused by detached least-privilege IAM policy

| Field | Value |
|-------|-------|
| Ticket | SUP-1011 |
| Status | Template ready (`UNVERIFIED` — awaiting Mode B AWS run) |
| Author | SupportOps Engineering |
| Date | 2026-12-17 |

## Summary

`supportops-edge` lost access to the lab S3 bucket because its least-privilege S3 policy (`supportops-s3-rw-*`) was detached from the IAM role (`supportops-edge-role-*`), leaving an implicit deny for `s3:ListBucket`, `s3:GetObject`, and `s3:PutObject`. Reattaching the managed policy restores access.

## Impact

- `[PASTE REAL OUTPUT HERE - affected operations and outage duration from evidence/cycle.txt]`

## Timeline (UTC)

| Time | Event |
|------|-------|
| `[PASTE REAL OUTPUT HERE]` | Baseline verification passed |
| `[PASTE REAL OUTPUT HERE]` | `DetachRolePolicy` executed (`inject.sh`) |
| `[PASTE REAL OUTPUT HERE]` | `AccessDenied` reproduced and simulated via `simulate-principal-policy` |
| `[PASTE REAL OUTPUT HERE]` | `AttachRolePolicy` executed (`fix.sh`) and S3 access verified |

## Root cause

The managed IAM policy granting `s3:ListBucket`, `s3:GetObject`, and `s3:PutObject` on the lab bucket was detached from the EC2 instance role, causing AWS IAM evaluation to fall back to implicit deny.

## Contributing factors

- Ad-hoc IAM console/CLI changes outside Terraform state caused drift between live IAM attachments and `terraform/iam_s3.tf`.

## Resolution

Reattached the least-privilege policy (`aws iam attach-role-policy`) and verified with `aws iam simulate-principal-policy` and `aws s3 ls`.

## Preventive actions

| Action | Type | Owner |
|--------|------|-------|
| Manage IAM role attachments exclusively through Terraform (`make tf-plan` drift checks) | Prevent | Platform Ops |
| Alert on CloudTrail `DetachRolePolicy` / `PutRolePolicy` events in CloudWatch / EventBridge | Detect | Security |

## Lessons learned

- `aws iam simulate-principal-policy` isolates whether an S3 `AccessDenied` comes from the IAM identity policy (implicit/explicit deny) vs a bucket policy or VPC endpoint policy.
