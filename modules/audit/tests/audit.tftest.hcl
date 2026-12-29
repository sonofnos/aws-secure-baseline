mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

override_resource {
  target          = aws_s3_bucket.logs
  override_during = plan
  values = {
    id  = "test-env-audit-logs-123456789012"
    arn = "arn:aws:s3:::test-env-audit-logs-123456789012"
  }
}

variables {
  name = "test-env"
}

run "trail_is_tamper_evident_and_global" {
  command = plan

  assert {
    condition     = aws_cloudtrail.this.is_multi_region_trail && aws_cloudtrail.this.enable_log_file_validation && aws_cloudtrail.this.include_global_service_events
    error_message = "the trail must cover every region and validate its log files"
  }
}

run "key_rotates" {
  command = plan

  assert {
    condition     = aws_kms_key.this.enable_key_rotation
    error_message = "the key must rotate"
  }
}

run "bucket_is_private_encrypted_and_versioned" {
  command = plan

  assert {
    condition     = aws_s3_bucket_public_access_block.logs.block_public_acls && aws_s3_bucket_public_access_block.logs.block_public_policy && aws_s3_bucket_public_access_block.logs.ignore_public_acls && aws_s3_bucket_public_access_block.logs.restrict_public_buckets
    error_message = "all four public access blocks must be on"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms"
    error_message = "the bucket must use the customer key"
  }

  assert {
    condition     = aws_s3_bucket_versioning.logs.versioning_configuration[0].status == "Enabled"
    error_message = "versioning must be on"
  }
}

run "bucket_refuses_plain_http" {
  command = plan

  assert {
    condition     = strcontains(aws_s3_bucket_policy.logs.policy, "aws:SecureTransport")
    error_message = "the bucket policy must deny non TLS requests"
  }
}

run "cloudtrail_is_only_allowed_to_write_for_this_trail" {
  command = plan

  assert {
    condition     = strcontains(aws_s3_bucket_policy.logs.policy, "arn:aws:cloudtrail:eu-west-1:123456789012:trail/test-env-trail")
    error_message = "the bucket policy must name the trail it trusts"
  }
}

run "root_usage_and_denied_calls_alarm" {
  command = plan

  assert {
    condition     = aws_cloudwatch_metric_alarm.root_usage.threshold == 1 && aws_cloudwatch_metric_alarm.unauthorized.threshold == 10
    error_message = "alarm thresholds changed"
  }

  assert {
    condition     = strcontains(aws_cloudwatch_log_metric_filter.root_usage.pattern, "Root")
    error_message = "the root filter must match the Root identity"
  }
}

run "no_email_subscription_without_an_address" {
  command = plan

  assert {
    condition     = length(aws_sns_topic_subscription.email) == 0
    error_message = "no subscription should exist without an address"
  }
}

run "email_subscription_when_given" {
  command = plan

  variables {
    alarm_email = "security@example.com"
  }

  assert {
    condition     = length(aws_sns_topic_subscription.email) == 1
    error_message = "expected one subscription"
  }
}
