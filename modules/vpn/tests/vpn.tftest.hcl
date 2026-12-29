mock_provider "aws" {}

variables {
  name   = "t"
  vpc_id = "vpc-123"
}

run "off_by_default" {
  command = plan

  assert {
    condition     = length(aws_vpn_gateway.this) == 0 && length(aws_vpn_connection.office) == 0
    error_message = "nothing should exist without an office IP"
  }
}

run "on_when_given_an_office" {
  command = plan

  variables {
    office_public_ip    = "203.0.113.10"
    office_cidrs        = ["192.168.10.0/24"]
    app_route_table_ids = ["rtb-a", "rtb-b"]
  }

  assert {
    condition     = length(aws_vpn_connection.office) == 1 && length(aws_vpn_connection_route.office) == 1
    error_message = "expected one tunnel and one route"
  }

  assert {
    condition     = length(aws_vpn_gateway_route_propagation.app) == 2
    error_message = "routes must propagate to both app route tables"
  }
}
