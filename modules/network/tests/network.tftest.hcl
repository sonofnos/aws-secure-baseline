mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["eu-west-1a", "eu-west-1b", "eu-west-1c"] }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }
}

override_resource {
  target          = aws_route_table.data
  override_during = plan
  values          = { id = "rtb-data" }
}

override_resource {
  target          = aws_route_table.public
  override_during = plan
  values          = { id = "rtb-public" }
}

override_resource {
  target          = aws_route_table.app
  override_during = plan
  values          = { id = "rtb-app" }
}

override_resource {
  target          = aws_internet_gateway.this
  override_during = plan
  values          = { id = "igw-1" }
}

override_resource {
  target          = aws_nat_gateway.this
  override_during = plan
  values          = { id = "nat-1" }
}

variables {
  name                = "t"
  flow_log_bucket_arn = "arn:aws:s3:::logs"
}

run "three_tiers_spread_over_two_zones" {
  command = plan

  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.app) == 2 && length(aws_subnet.data) == 2
    error_message = "expected two subnets per tier"
  }

  assert {
    condition     = length(distinct(concat(aws_subnet.public[*].cidr_block, aws_subnet.app[*].cidr_block, aws_subnet.data[*].cidr_block))) == 6
    error_message = "subnet CIDRs overlap"
  }

  assert {
    condition     = alltrue([for s in aws_subnet.public : s.map_public_ip_on_launch == false])
    error_message = "public subnets must not hand out public IPs automatically"
  }
}

run "data_tier_has_no_way_out" {
  command = plan

  assert {
    condition     = alltrue([for a in aws_route_table_association.data : a.route_table_id == aws_route_table.data.id]) && alltrue([for a in aws_route_table_association.app : a.route_table_id != aws_route_table.data.id]) && alltrue([for a in aws_route_table_association.public : a.route_table_id == aws_route_table.public.id])
    error_message = "each tier must be attached to its own route table"
  }

  assert {
    condition     = alltrue([for r in aws_route.app_nat : r.route_table_id != aws_route_table.data.id]) && aws_route.public_internet.route_table_id != aws_route_table.data.id
    error_message = "no default route may be attached to the data route table"
  }

  assert {
    condition     = alltrue([for r in aws_route.app_nat : r.gateway_id == null && r.nat_gateway_id != null])
    error_message = "the app tier must reach the internet through NAT and never through the internet gateway"
  }

  assert {
    condition     = aws_route.public_internet.gateway_id != null && aws_route.public_internet.nat_gateway_id == null
    error_message = "only the public tier uses the internet gateway"
  }

  assert {
    condition     = alltrue([for r in aws_network_acl_rule.data_in_db : r.from_port == 5432 && r.to_port == 5432 && r.rule_action == "allow"])
    error_message = "the data NACL may only admit the database port"
  }

  assert {
    condition     = alltrue([for r in aws_network_acl_rule.data_in_db : startswith(r.cidr_block, "10.0.")])
    error_message = "the data NACL must only admit app subnets"
  }
}

run "flow_logs_capture_everything" {
  command = plan

  assert {
    condition     = aws_flow_log.this.traffic_type == "ALL"
    error_message = "flow logs must capture accepted and rejected traffic"
  }
}

run "one_nat_per_zone_by_default" {
  command = plan

  assert {
    condition     = length(aws_nat_gateway.this) == 2
    error_message = "expected a NAT gateway in each zone"
  }
}

run "dev_can_share_one_nat" {
  command = plan

  variables {
    single_nat_gateway = true
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1
    error_message = "expected a single shared NAT gateway"
  }

  assert {
    condition     = length(aws_route.app_nat) == 2
    error_message = "both app route tables still need a default route"
  }
}

run "rejects_one_zone" {
  command = plan

  variables {
    az_count = 1
  }

  expect_failures = [var.az_count]
}

run "rejects_wrong_sized_vpc" {
  command = plan

  variables {
    cidr = "10.0.0.0/24"
  }

  expect_failures = [var.cidr]
}
