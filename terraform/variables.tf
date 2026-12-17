variable "aws_region" {
  description = "AWS region for Mode B lab resources"
  type        = string
  default     = "ap-south-1"
}

variable "instance_type" {
  description = "EC2 instance type. Verify Free Tier eligibility for your AWS account and region before applying."
  type        = string
  default     = "t3.micro"
}

variable "allowed_ssh_cidr" {
  description = "Your public IP/32 allowed to SSH/HTTP to the edge instance (set to your IP/32 in terraform.tfvars)"
  type        = string
  default     = "127.0.0.1/32"
}

variable "budget_email" {
  description = "Email address for the AWS Budgets cost alert"
  type        = string
}

variable "budget_limit_usd" {
  description = "Monthly AWS Budgets alert threshold in USD"
  type        = number
  default     = 5
}
