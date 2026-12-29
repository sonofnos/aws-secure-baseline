provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = "prod"
      ManagedBy   = "terraform"
    }
  }
}

module "stack" {
  source           = "../../stack"
  project          = var.project
  environment      = "prod"
  domain_name      = var.domain_name
  hosted_zone_name = var.hosted_zone_name
  github_repo      = var.github_repo
  alarm_email      = var.alarm_email
  office_public_ip = var.office_public_ip
  office_cidrs     = var.office_cidrs
}

output "posture" {
  value = module.stack.posture
}

output "alb_dns_name" {
  value = module.stack.alb_dns_name
}

output "target_group_arn" {
  value = module.stack.target_group_arn
}

output "app_security_group_id" {
  value = module.stack.app_security_group_id
}

output "app_subnet_ids" {
  value = module.stack.app_subnet_ids
}

output "db_secret_arn" {
  value = module.stack.db_secret_arn
}
