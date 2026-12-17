output "vpc_id" {
  value = aws_vpc.lab.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "edge_instance_id" {
  value = aws_instance.edge.id
}

output "edge_public_ip" {
  value = aws_instance.edge.public_ip
}

output "app_instance_id" {
  value = aws_instance.app.id
}

output "app_private_ip" {
  value = aws_instance.app.private_ip
}

output "edge_sg_id" {
  value = aws_security_group.edge.id
}

output "app_sg_id" {
  value = aws_security_group.app.id
}

output "s3_bucket_name" {
  value = aws_s3_bucket.lab.bucket
}

output "iam_role_name" {
  value = aws_iam_role.edge.name
}

output "iam_role_arn" {
  value = aws_iam_role.edge.arn
}

output "iam_policy_arn" {
  value = aws_iam_policy.s3_rw.arn
}
