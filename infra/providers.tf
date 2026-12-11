provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
      Repository  = "06-serverless-aws-pipeline-terraform"
    }
  }
}

data "aws_caller_identity" "current" {}
