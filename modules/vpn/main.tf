terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}

# Site to site VPN for an office or partner network. It is off unless an
# office public IP is supplied. Static routes keep it simple, BGP is the next
# step if the office router supports it.
locals {
  enabled = var.office_public_ip != ""
}

resource "aws_vpn_gateway" "this" {
  count  = local.enabled ? 1 : 0
  vpc_id = var.vpc_id
  tags   = { Name = var.name }
}

resource "aws_customer_gateway" "office" {
  count      = local.enabled ? 1 : 0
  bgp_asn    = 65000
  ip_address = var.office_public_ip
  type       = "ipsec.1"
  tags       = { Name = "${var.name}-office" }
}

resource "aws_vpn_connection" "office" {
  count               = local.enabled ? 1 : 0
  vpn_gateway_id      = aws_vpn_gateway.this[0].id
  customer_gateway_id = aws_customer_gateway.office[0].id
  type                = "ipsec.1"
  static_routes_only  = true
  tags                = { Name = "${var.name}-office" }
}

resource "aws_vpn_connection_route" "office" {
  for_each               = local.enabled ? toset(var.office_cidrs) : toset([])
  vpn_connection_id      = aws_vpn_connection.office[0].id
  destination_cidr_block = each.value
}

# Only the app tier learns the office routes. The data tier stays isolated,
# so the office reaches the database through the app or a bastion, never directly.
resource "aws_vpn_gateway_route_propagation" "app" {
  count          = local.enabled ? length(var.app_route_table_ids) : 0
  vpn_gateway_id = aws_vpn_gateway.this[0].id
  route_table_id = var.app_route_table_ids[count.index]
}
