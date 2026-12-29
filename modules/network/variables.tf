variable "name" {
  type = string
}

variable "cidr" {
  description = "VPC CIDR. It must be a /16 so the three tiers fit."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.cidr, 0)) && endswith(var.cidr, "/16")
    error_message = "cidr must be a valid /16."
  }
}

variable "az_count" {
  description = "How many availability zones to spread across."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "Use two or three availability zones."
  }
}

variable "single_nat_gateway" {
  description = "One shared NAT gateway (cheap, one point of failure) or one per AZ."
  type        = bool
  default     = false
}

variable "db_port" {
  type    = number
  default = 5432
}

variable "flow_log_bucket_arn" {
  type = string
}

variable "interface_endpoints" {
  description = "Interface endpoints to create in the app subnets."
  type        = list(string)
  default     = ["ssm", "ssmmessages", "ec2messages", "secretsmanager", "logs"]
}
