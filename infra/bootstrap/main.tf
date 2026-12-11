# One-time setup, applied by hand with an admin profile, before the first deploy:
#   1. an S3 bucket for Terraform state (the main stack's backend)
#   2. GitHub's OIDC identity provider, so Actions can get short-lived AWS credentials
#   3. a deploy role that only this repository's production environment can assume
#
# Its own state stays local (terraform.tfstate here, git-ignored): it is small and
# rarely changes. Keep that file somewhere safe.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform-bootstrap"
    }
  }
}

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
}

module "state_bucket" {
  source     = "../modules/private_bucket"
  name       = "${var.project}-tf-state-${local.account_id}"
  versioning = true # lets you recover an earlier state file
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Only jobs that use the GitHub "production" environment in this repository.
    # Add required reviewers to that environment to get a manual approval step.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repository}:environment:production"]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  name                 = "${var.project}-github-deploy"
  assume_role_policy   = data.aws_iam_policy_document.github_assume.json
  max_session_duration = 3600
}

# PowerUserAccess covers S3, Lambda, Glue, Athena, Scheduler and CloudWatch, but not IAM.
# A hand-written least-privilege policy would be tighter; for a single-purpose
# portfolio account this is a reasonable trade-off, and IAM is scoped below.
resource "aws_iam_role_policy_attachment" "power_user" {
  role       = aws_iam_role.github_deploy.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

data "aws_iam_policy_document" "manage_project_roles" {
  statement {
    sid = "ManageOnlyThisProjectsRoles"
    actions = [
      "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:UpdateRole",
      "iam:TagRole", "iam:UntagRole", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies",
      "iam:PutRolePolicy", "iam:GetRolePolicy", "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:PassRole",
      "iam:ListInstanceProfilesForRole", "iam:UpdateAssumeRolePolicy",
    ]
    resources = ["arn:aws:iam::${local.account_id}:role/${var.project}-*"]
  }
}

resource "aws_iam_role_policy" "manage_project_roles" {
  name   = "manage-project-roles"
  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.manage_project_roles.json
}
