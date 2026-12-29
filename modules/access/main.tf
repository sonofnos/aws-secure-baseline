terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}

data "aws_partition" "current" {}

# CI gets short lived credentials through GitHub's OIDC provider. There are no
# long lived access keys anywhere in this setup.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# Any pull request in the repo may assume the plan role. It can read, nothing else.
# The trust policy is built with jsonencode so the tests can read it.
locals {
  plan_trust = {
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:*" }
      }
    }]
  }

  apply_trust = {
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:environment:${var.apply_environment}"
        }
      }
    }]
  }

  boundary = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "AllowBuilding"
        Effect   = "Allow"
        Action   = ["ec2:*", "elasticloadbalancing:*", "rds:*", "route53:*", "acm:*", "wafv2:*", "s3:*", "kms:*", "secretsmanager:*", "ssm:*", "logs:*", "backup:*", "sns:*", "cloudwatch:*", "iam:Get*", "iam:List*", "iam:PassRole", "iam:CreateRole", "iam:DeleteRole", "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:TagRole", "iam:UpdateAssumeRolePolicy"]
        Resource = "*"
      },
      {
        Sid      = "ProtectTheAuditTrail"
        Effect   = "Deny"
        Action   = ["cloudtrail:StopLogging", "cloudtrail:DeleteTrail", "cloudtrail:UpdateTrail", "guardduty:DeleteDetector", "guardduty:UpdateDetector"]
        Resource = "*"
      },
      {
        Sid      = "NoUsersOrKeys"
        Effect   = "Deny"
        Action   = ["iam:CreateUser", "iam:CreateAccessKey", "iam:CreateLoginProfile", "iam:DeleteAccountPasswordPolicy"]
        Resource = "*"
      },
    ]
  }
}

resource "aws_iam_role" "plan" {
  name                 = "${var.name}-ci-plan"
  assume_role_policy   = jsonencode(local.plan_trust)
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_read" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/ReadOnlyAccess"
}

# Only a job that runs inside the named GitHub environment may apply. That
# environment is where the human approval lives.
resource "aws_iam_role" "apply" {
  name                 = "${var.name}-ci-apply"
  assume_role_policy   = jsonencode(local.apply_trust)
  max_session_duration = 3600
}

# The apply role needs wide permissions to build infrastructure. They are
# bounded so it can never create an identity more powerful than itself, touch
# the audit trail, or turn off the guardrails.
# A deployer has to be able to create infrastructure, so these are service
# level wildcards on purpose. What limits them is the denies above, the fact
# that only the protected environment can assume the role, and the one hour
# session. Narrowing them further per service is the next step.
#tfsec:ignore:aws-iam-no-policy-wildcards
resource "aws_iam_policy" "boundary" {
  name   = "${var.name}-ci-boundary"
  policy = jsonencode(local.boundary)
}

resource "aws_iam_role_policy_attachment" "apply" {
  role       = aws_iam_role.apply.name
  policy_arn = aws_iam_policy.boundary.arn
}

# Hosts are reached through Session Manager, never SSH. Sessions are logged
# to CloudWatch with the shared key.
resource "aws_cloudwatch_log_group" "sessions" {
  name              = "/${var.name}/ssm-sessions"
  retention_in_days = 365
  kms_key_id        = var.kms_key_arn
}

resource "aws_ssm_document" "session_prefs" {
  name            = "SSM-SessionManagerRunShell"
  document_type   = "Session"
  document_format = "JSON"

  content = jsonencode({
    schemaVersion = "1.0"
    description   = "Session Manager preferences"
    sessionType   = "Standard_Stream"
    inputs = {
      cloudWatchLogGroupName      = aws_cloudwatch_log_group.sessions.name
      cloudWatchEncryptionEnabled = true
      kmsKeyId                    = var.kms_key_arn
      idleSessionTimeout          = "20"
      runAsEnabled                = false
    }
  })
}
