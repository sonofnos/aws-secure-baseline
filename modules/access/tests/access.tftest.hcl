mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

override_resource {
  target          = aws_iam_openid_connect_provider.github
  override_during = plan
  values          = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
}

variables {
  name              = "test-env"
  github_repo       = "acme/platform"
  apply_environment = "production"
  kms_key_arn       = "arn:aws:kms:eu-west-1:123456789012:key/abc"
}

run "apply_role_only_trusts_the_protected_environment" {
  command = plan

  assert {
    condition     = strcontains(aws_iam_role.apply.assume_role_policy, "repo:acme/platform:environment:production")
    error_message = "the apply role must be tied to the production environment"
  }

  assert {
    condition     = !strcontains(aws_iam_role.apply.assume_role_policy, "StringLike") && !strcontains(aws_iam_role.apply.assume_role_policy, "*")
    error_message = "the apply trust must have no wildcard"
  }
}

run "plan_role_is_read_only" {
  command = plan

  assert {
    condition     = endswith(aws_iam_role_policy_attachment.plan_read.policy_arn, "policy/ReadOnlyAccess")
    error_message = "the plan role must only have read access"
  }

  assert {
    condition     = strcontains(aws_iam_role.plan.assume_role_policy, "repo:acme/platform:*")
    error_message = "pull requests from this repo may plan"
  }
}

run "only_github_can_assume_with_the_right_audience" {
  command = plan

  assert {
    condition     = strcontains(aws_iam_role.apply.assume_role_policy, "sts.amazonaws.com") && strcontains(aws_iam_role.plan.assume_role_policy, "sts.amazonaws.com")
    error_message = "both roles must check the token audience"
  }
}

run "boundary_protects_the_audit_trail_and_blocks_user_keys" {
  command = plan

  assert {
    condition     = strcontains(aws_iam_policy.boundary.policy, "cloudtrail:StopLogging") && strcontains(aws_iam_policy.boundary.policy, "iam:CreateAccessKey") && strcontains(aws_iam_policy.boundary.policy, "guardduty:DeleteDetector")
    error_message = "the boundary must deny the dangerous actions"
  }
}

run "sessions_are_logged_and_time_out" {
  command = plan

  assert {
    condition     = strcontains(aws_ssm_document.session_prefs.content, "cloudWatchEncryptionEnabled\":true") && strcontains(aws_ssm_document.session_prefs.content, "\"idleSessionTimeout\":\"20\"")
    error_message = "session logging and the idle timeout must be set"
  }
}

run "rejects_a_malformed_repo" {
  command = plan

  variables {
    github_repo = "not-a-repo"
  }

  expect_failures = [var.github_repo]
}
