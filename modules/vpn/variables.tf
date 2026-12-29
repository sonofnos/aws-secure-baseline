variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "office_public_ip" {
  description = "Public IP of the office router. Empty disables the VPN."
  type        = string
  default     = ""
}

variable "office_cidrs" {
  description = "Office networks reachable through the tunnel."
  type        = list(string)
  default     = []
}

variable "app_route_table_ids" {
  type    = list(string)
  default = []
}
