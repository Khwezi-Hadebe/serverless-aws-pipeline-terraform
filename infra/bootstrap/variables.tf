variable "aws_region" {
  description = "Region for the state bucket. Use the same region as the main stack."
  type        = string
  default     = "af-south-1"
}

variable "project" {
  description = "Must match the main stack's project variable: the deploy role may only manage roles with this prefix."
  type        = string
  default     = "sa-weather"
}

variable "github_repository" {
  description = "GitHub repository allowed to deploy, as owner/name."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.github_repository))
    error_message = "Use the form owner/repository."
  }
}
