variable "aws_region" {
  description = "AWS region. af-south-1 (Cape Town) keeps the data in South Africa; it is opt-in, so enable it in the account first."
  type        = string
  default     = "af-south-1"
}

variable "project" {
  description = "Short name used as a prefix for every resource."
  type        = string
  default     = "sa-weather"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.project))
    error_message = "Use 3 to 21 lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "environment" {
  description = "Deployment environment."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "ingest_schedule" {
  description = "When the ingestion Lambda runs, in South African time (EventBridge Scheduler cron)."
  type        = string
  default     = "cron(0 3 * * ? *)" # 03:00 SAST daily
}

variable "transform_schedule_utc" {
  description = "When the Glue workflow (crawler, then transform job) runs. Glue triggers only take UTC."
  type        = string
  default     = "cron(0 2 * * ? *)" # 02:00 UTC = 04:00 SAST, an hour after ingestion
}

variable "glue_worker_count" {
  description = "G.1X workers for the Glue job. 2 is the minimum and plenty for this data volume."
  type        = number
  default     = 2
}

variable "log_retention_days" {
  description = "How long to keep Lambda logs in CloudWatch."
  type        = number
  default     = 30
}

variable "athena_bytes_scanned_cutoff" {
  description = "Cancel any Athena query that would scan more than this many bytes (cost guard)."
  type        = number
  default     = 1073741824 # 1 GiB
}

variable "lake_force_destroy" {
  description = "Let terraform destroy delete the data lake bucket even when it holds data."
  type        = bool
  default     = false
}
