mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["eu-west-1a", "eu-west-1b", "eu-west-1c"] }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_elb_service_account" {
    defaults = { arn = "arn:aws:iam::156460612806:root" }
  }
  mock_data "aws_route53_zone" {
    defaults = { zone_id = "Z123" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  project          = "acme"
  domain_name      = "api.example.com"
  hosted_zone_name = "example.com"
  github_repo      = "acme/platform"
}

run "prod_is_strict" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = output.posture.multi_az_db && output.posture.deletion_protection && output.posture.single_nat_gateway == false
    error_message = "production must be multi-AZ, protected from deletion and have a NAT gateway per zone"
  }

  assert {
    condition     = output.posture.backup_retention == 14 && output.posture.vault_retention == 90 && output.posture.log_retention == 365
    error_message = "production retention changed"
  }

  assert {
    condition     = output.posture.apply_environment == "production"
    error_message = "production applies must go through the production environment"
  }
}

run "dev_trades_resilience_for_cost" {
  command = plan

  variables {
    environment = "dev"
  }

  assert {
    condition     = output.posture.multi_az_db == false && output.posture.deletion_protection == false && output.posture.single_nat_gateway
    error_message = "dev should be single AZ, unprotected and share a NAT gateway"
  }

  assert {
    condition     = output.posture.apply_environment == "development"
    error_message = "dev must not apply through the production environment"
  }
}

run "dev_and_prod_never_share_an_apply_environment" {
  command = plan

  variables {
    environment = "dev"
  }

  assert {
    condition     = output.posture.apply_environment != "production"
    error_message = "a dev stack must never be deployable by the production approval"
  }
}

run "staging_is_not_a_thing_yet" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}
