# Ticket SUP-1011: EC2 edge instance receives AccessDenied on S3 bucket

| Field | Value |
|-------|-------|
| Ticket ID | SUP-1011 |
| Severity | Sev 2 (application storage uploads/reads fail; instance is up) |
| Customer | Meridian Logistics (fictional) |
| Environment | Mode B AWS (`ap-south-1`), `supportops-edge` EC2 IAM role, private S3 bucket |
| Opened | `[PASTE REAL OUTPUT HERE - UTC timestamp of Mode B run]` |
| Reporter | Priya, Platform Lead |

## Reported symptom

"Our `supportops-edge` EC2 instance suddenly started getting `AccessDenied` when listing
or writing objects in our S3 bucket (`aws s3 ls s3://<bucket>`). No bucket policy or
security group changed, and the instance itself is running normally."

## Business impact

Log/export uploads from the edge tier to S3 fail continuously.

## What the customer already tried

- Confirmed network connectivity and AWS CLI availability on the instance.
- Confirmed the S3 bucket still exists in the account.

## Requested outcome

Identify why the EC2 IAM role lost access to the bucket, restore least-privilege S3
permissions, and confirm `aws s3 ls` and policy simulation pass.

## Severity rationale

Storage integration is broken with no workaround (Sev 2).
