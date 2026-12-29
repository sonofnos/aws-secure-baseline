variable "project" {
  type = string
}

variable "environment" {
  type = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "domain_name" {
  type = string
}

variable "hosted_zone_name" {
  type = string
}

variable "github_repo" {
  type = string
}

variable "cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "az_count" {
  type    = number
  default = 2
}

variable "app_port" {
  type    = number
  default = 8080
}

variable "alarm_email" {
  type    = string
  default = ""
}

variable "office_public_ip" {
  type    = string
  default = ""
}

variable "office_cidrs" {
  type    = list(string)
  default = []
}
