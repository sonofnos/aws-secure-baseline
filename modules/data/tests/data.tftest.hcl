mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  name                  = "test-env"
  vpc_id                = "vpc-123"
  data_subnet_ids       = ["subnet-a", "subnet-b"]
  app_security_group_id = "sg-app"
  kms_key_arn           = "arn:aws:kms:eu-west-1:123456789012:key/abc"
}

run "database_is_private_and_encrypted" {
  command = plan

  assert {
    condition     = aws_db_instance.this.publicly_accessible == false
    error_message = "the database must not be public"
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted
    error_message = "storage must be encrypted"
  }

  assert {
    condition     = aws_db_instance.this.kms_key_id == var.kms_key_arn
    error_message = "the database must use the shared key"
  }
}

run "password_never_passes_through_terraform" {
  command = plan

  assert {
    condition     = aws_db_instance.this.manage_master_user_password == true
    error_message = "RDS must manage the master password"
  }

  assert {
    condition     = aws_db_instance.this.password == null
    error_message = "no password may be set in configuration"
  }
}

run "only_the_app_reaches_postgres" {
  command = plan

  assert {
    condition     = aws_vpc_security_group_ingress_rule.db_from_app.referenced_security_group_id == "sg-app" && aws_vpc_security_group_ingress_rule.db_from_app.from_port == 5432 && aws_vpc_security_group_ingress_rule.db_from_app.to_port == 5432
    error_message = "ingress must be 5432 from the app security group only"
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.db_from_app.cidr_ipv4 == null
    error_message = "no CIDR based ingress is allowed"
  }
}

run "connections_must_use_tls" {
  command = plan

  assert {
    condition     = anytrue([for p in aws_db_parameter_group.this.parameter : p.name == "rds.force_ssl" && p.value == "1"])
    error_message = "rds.force_ssl must be 1"
  }
}

run "production_settings" {
  command = plan

  assert {
    condition     = aws_db_instance.this.multi_az && aws_db_instance.this.deletion_protection && aws_db_instance.this.skip_final_snapshot == false
    error_message = "defaults must be the production safe ones"
  }

  assert {
    condition     = aws_db_instance.this.backup_retention_period >= 7
    error_message = "backups must be kept for at least a week"
  }
}

run "dev_settings_can_relax_protection" {
  command = plan

  variables {
    multi_az              = false
    deletion_protection   = false
    backup_retention_days = 3
  }

  assert {
    condition     = aws_db_instance.this.multi_az == false && aws_db_instance.this.skip_final_snapshot
    error_message = "dev should be single AZ and skip the final snapshot"
  }
}
