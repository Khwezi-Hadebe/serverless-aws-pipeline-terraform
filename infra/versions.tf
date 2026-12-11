terraform {
  # 1.10+ for S3 native state locking (use_lockfile); 1.7+ for mock providers in tests.
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }

  # Partial configuration: bucket, key and region come from backend.hcl locally,
  # or from -backend-config flags in GitHub Actions. See backend.hcl.example.
  backend "s3" {}
}
