mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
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
  name              = "test-env"
  vpc_id            = "vpc-123"
  public_subnet_ids = ["subnet-a", "subnet-b"]
  domain_name       = "api.example.com"
  hosted_zone_name  = "example.com"
}

run "https_listener_uses_modern_tls" {
  command = plan

  assert {
    condition     = aws_lb_listener.https.ssl_policy == "ELBSecurityPolicy-TLS13-1-2-2021-06"
    error_message = "the listener must use the TLS 1.3 policy"
  }

  assert {
    condition     = aws_lb_listener.https.protocol == "HTTPS" && aws_lb_listener.https.port == 443
    error_message = "the main listener must be HTTPS on 443"
  }
}

run "plain_http_only_redirects" {
  command = plan

  assert {
    condition     = aws_lb_listener.http_redirect.default_action[0].type == "redirect" && aws_lb_listener.http_redirect.default_action[0].redirect[0].protocol == "HTTPS"
    error_message = "port 80 must redirect to HTTPS"
  }
}

run "load_balancer_is_hardened" {
  command = plan

  assert {
    condition     = aws_lb.this.drop_invalid_header_fields && aws_lb.this.enable_deletion_protection
    error_message = "drop invalid headers and keep deletion protection on by default"
  }

  assert {
    condition     = aws_lb.this.access_logs[0].enabled
    error_message = "access logs must be on"
  }
}

run "internet_reaches_only_443_and_80" {
  command = plan

  assert {
    condition     = aws_vpc_security_group_ingress_rule.alb_https.from_port == 443 && aws_vpc_security_group_ingress_rule.alb_http.from_port == 80
    error_message = "the load balancer may only expose 80 and 443"
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.alb_http.to_port == 80 && aws_vpc_security_group_ingress_rule.alb_https.to_port == 443
    error_message = "port ranges must be single ports"
  }
}

run "app_only_trusts_the_load_balancer" {
  command = plan

  assert {
    condition     = aws_vpc_security_group_ingress_rule.app_from_alb.cidr_ipv4 == null && aws_vpc_security_group_ingress_rule.app_from_alb.from_port == 8080
    error_message = "the app must accept traffic from the ALB security group only"
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.app_https_out.from_port == 443 && aws_vpc_security_group_egress_rule.app_https_out.to_port == 443
    error_message = "the app may only go out on 443"
  }
}

run "app_port_follows_the_variable" {
  command = plan

  variables {
    app_port = 3000
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.app_from_alb.from_port == 3000 && aws_lb_target_group.app.port == 3000 && aws_vpc_security_group_egress_rule.alb_to_app.to_port == 3000
    error_message = "the app port must flow through every rule"
  }
}

run "certificate_is_dns_validated_and_pinned_by_caa" {
  command = plan

  assert {
    condition     = aws_acm_certificate.this.validation_method == "DNS"
    error_message = "certificates must validate over DNS"
  }

  assert {
    condition     = contains(aws_route53_record.caa.records, "0 issuewild \";\"")
    error_message = "wildcard issuance must be forbidden"
  }
}

run "waf_rate_limits_and_uses_managed_rules" {
  command = plan

  assert {
    condition     = anytrue([for r in aws_wafv2_web_acl.this.rule : r.name == "rate-limit-per-ip"]) && anytrue([for r in aws_wafv2_web_acl.this.rule : r.name == "aws-common"])
    error_message = "the web ACL must rate limit and use the common rule set"
  }
}

run "deletion_protection_can_be_off_in_dev" {
  command = plan

  variables {
    deletion_protection = false
  }

  assert {
    condition     = aws_lb.this.enable_deletion_protection == false
    error_message = "the variable must reach the load balancer"
  }
}
