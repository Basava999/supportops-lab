# Mode B: Optional AWS Lab (Terraform)

This directory provisions a minimal, cost-conscious AWS lab environment for Mode B scenarios:

- **Networking:** VPC `10.0.0.0/16`, public subnet `10.0.1.0/24`, private subnet `10.0.2.0/24` (no NAT Gateway), IGW, route tables, public NACL, `edge` and `app` Security Groups.
- **Compute:** 2 Amazon Linux 2023 EC2 instances (`t3.micro` by default — verify Free Tier eligibility for your account and region).
- **Storage & IAM:** 1 private S3 bucket (random suffix, `force_destroy = true`) + least-privilege IAM role and instance profile (`scenario 11`).
- **Cost guard:** `$5 USD` monthly AWS Budgets alarm (`budget_email` required).

## Usage

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# Edit terraform.tfvars with your IP/32 and budget email
make tf-plan
make tf-apply
# ... run Mode B scenarios ...
make tf-destroy
```

Always run `make tf-destroy` immediately after finishing your lab session.
