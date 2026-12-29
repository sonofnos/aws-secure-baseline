output "alb_dns_name" {
  value = module.edge.alb_dns_name
}

output "target_group_arn" {
  value = module.edge.target_group_arn
}

output "app_security_group_id" {
  value = module.edge.app_security_group_id
}

output "app_subnet_ids" {
  value = module.network.app_subnet_ids
}

output "db_endpoint" {
  value = module.data.endpoint
}

output "db_secret_arn" {
  value = module.data.master_secret_arn
}

output "plan_role_arn" {
  value = module.access.plan_role_arn
}

output "apply_role_arn" {
  value = module.access.apply_role_arn
}

# What the environment name decided. Handy to read, and the tests assert on it.
output "posture" {
  value = {
    environment         = var.environment
    multi_az_db         = local.multi_az_db
    single_nat_gateway  = local.single_nat_gateway
    deletion_protection = local.deletion_protection
    backup_retention    = local.backup_retention_days
    vault_retention     = local.vault_retention_days
    log_retention       = local.log_retention_days
    apply_environment   = local.apply_environment
  }
}
