variable "region" {
  type    = string
  default = "eu-west-1"
}

variable "project" {
  type = string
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
