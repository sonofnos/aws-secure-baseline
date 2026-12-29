variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "domain_name" {
  description = "Fully qualified name the service answers on, such as api.example.com."
  type        = string
}

variable "hosted_zone_name" {
  description = "The public Route 53 zone that already exists for the domain."
  type        = string
}

variable "app_port" {
  type    = number
  default = 8080
}

variable "health_check_path" {
  type    = string
  default = "/health"
}

variable "deletion_protection" {
  type    = bool
  default = true
}

variable "rate_limit_per_5_min" {
  description = "Requests per source IP in a five minute window before the WAF blocks it."
  type        = number
  default     = 2000
}
