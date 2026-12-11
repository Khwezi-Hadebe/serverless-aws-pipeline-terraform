output "state_bucket" {
  description = "Set as the GitHub variable TF_STATE_BUCKET, and in infra/backend.hcl."
  value       = module.state_bucket.name
}

output "deploy_role_arn" {
  description = "Set as the GitHub variable AWS_DEPLOY_ROLE_ARN."
  value       = aws_iam_role.github_deploy.arn
}
