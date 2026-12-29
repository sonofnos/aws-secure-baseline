variable "name" {
  description = "Prefix for everything this module creates."
  type        = string
}

variable "log_retention_days" {
  description = "How long audit and flow logs stay in S3."
  type        = number
  default     = 365
}

variable "alarm_email" {
  description = "Where security alarms go. Empty means no subscription is created."
  type        = string
  default     = ""
}
