terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}

locals {
  is_prod = var.environment == "prod"
  name    = "${var.project}-${var.environment}"

  # Environment separation lives here. Production is strict by default and the
  # caller cannot weaken it with a variable. Dev trades resilience for cost.
  single_nat_gateway    = !local.is_prod
  multi_az_db           = local.is_prod
  deletion_protection   = local.is_prod
  backup_retention_days = local.is_prod ? 14 : 3
  vault_retention_days  = local.is_prod ? 90 : 7
  log_retention_days    = local.is_prod ? 365 : 90
  apply_environment     = local.is_prod ? "production" : "development"
}

module "audit" {
  source             = "../modules/audit"
  name               = local.name
  log_retention_days = local.log_retention_days
  alarm_email        = var.alarm_email
}

module "network" {
  source              = "../modules/network"
  name                = local.name
  cidr                = var.cidr
  az_count            = var.az_count
  single_nat_gateway  = local.single_nat_gateway
  flow_log_bucket_arn = module.audit.log_bucket_arn
}

module "edge" {
  source              = "../modules/edge"
  name                = local.name
  vpc_id              = module.network.vpc_id
  public_subnet_ids   = module.network.public_subnet_ids
  domain_name         = var.domain_name
  hosted_zone_name    = var.hosted_zone_name
  app_port            = var.app_port
  deletion_protection = local.deletion_protection
}

module "data" {
  source                = "../modules/data"
  name                  = local.name
  vpc_id                = module.network.vpc_id
  data_subnet_ids       = module.network.data_subnet_ids
  app_security_group_id = module.edge.app_security_group_id
  kms_key_arn           = module.audit.kms_key_arn
  multi_az              = local.multi_az_db
  deletion_protection   = local.deletion_protection
  backup_retention_days = local.backup_retention_days
  vault_retention_days  = local.vault_retention_days
}

module "access" {
  source            = "../modules/access"
  name              = local.name
  github_repo       = var.github_repo
  apply_environment = local.apply_environment
  kms_key_arn       = module.audit.kms_key_arn
}

module "vpn" {
  source              = "../modules/vpn"
  name                = local.name
  vpc_id              = module.network.vpc_id
  office_public_ip    = var.office_public_ip
  office_cidrs        = var.office_cidrs
  app_route_table_ids = module.network.app_route_table_ids
}
