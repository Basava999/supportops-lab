# Private S3 bucket + least-privilege IAM role/instance profile (scenario 11).

resource "random_id" "bucket_suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "lab" {
  bucket        = "supportops-lab-${random_id.bucket_suffix.hex}"
  force_destroy = true

  tags = { Name = "supportops-lab-bucket" }
}

resource "aws_s3_bucket_public_access_block" "lab" {
  bucket = aws_s3_bucket.lab.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "edge" {
  name               = "supportops-edge-role-${random_id.bucket_suffix.hex}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# Least-privilege policy scoped strictly to this lab bucket.
data "aws_iam_policy_document" "s3_rw" {
  statement {
    sid       = "ListLabBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.lab.arn]
  }

  statement {
    sid       = "ReadWriteLabObjects"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${aws_s3_bucket.lab.arn}/*"]
  }
}

resource "aws_iam_policy" "s3_rw" {
  name        = "supportops-s3-rw-${random_id.bucket_suffix.hex}"
  description = "Least-privilege S3 access for the SupportOps Mode B lab bucket"
  policy      = data.aws_iam_policy_document.s3_rw.json
}

resource "aws_iam_role_policy_attachment" "edge_s3" {
  role       = aws_iam_role.edge.name
  policy_arn = aws_iam_policy.s3_rw.arn
}

resource "aws_iam_instance_profile" "edge" {
  name = "supportops-edge-profile-${random_id.bucket_suffix.hex}"
  role = aws_iam_role.edge.name
}
