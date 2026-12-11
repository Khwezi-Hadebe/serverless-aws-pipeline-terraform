variable "name" {
  description = "Globally unique bucket name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.name))
    error_message = "Bucket names are 3 to 63 lowercase letters, digits, dots and hyphens."
  }
}

variable "versioning" {
  description = "Keep old versions of overwritten objects."
  type        = bool
  default     = false
}

variable "expire_after_days" {
  description = "Delete objects after this many days. Null keeps them forever."
  type        = number
  default     = null
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete the bucket even if it still holds objects."
  type        = bool
  default     = false
}
