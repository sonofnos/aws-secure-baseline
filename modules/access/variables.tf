variable "name" {
  type = string
}

variable "github_repo" {
  description = "owner/repo whose workflows may assume the CI roles."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repo))
    error_message = "github_repo must look like owner/repo."
  }
}

variable "apply_environment" {
  description = "Name of the GitHub environment that gates apply, such as production."
  type        = string
}

variable "kms_key_arn" {
  type = string
}
