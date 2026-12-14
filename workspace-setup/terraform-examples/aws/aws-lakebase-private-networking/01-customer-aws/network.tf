# =============================================================================
# Endpoint VPC. It belongs to no workspace: it only gives users and apps a private path into Databricks.
# WS2 is serverless, so there is no compute VPC and no back-end PrivateLink.
# =============================================================================

resource "aws_vpc" "endpoint" {
  count                = var.create_endpoint_vpc ? 1 : 0
  cidr_block           = var.endpoint_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.prefix}-endpoint-vpc" }
}

resource "aws_subnet" "endpoint" {
  count             = var.create_endpoint_vpc ? length(var.endpoint_subnet_cidrs) : 0
  vpc_id            = aws_vpc.endpoint[0].id
  cidr_block        = var.endpoint_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  tags = { Name = "${var.prefix}-endpoint-${var.availability_zones[count.index]}" }
}

# Private route table: VPC-local only, plus optional routes to the Transit Gateway. No IGW or NAT.
resource "aws_route_table" "endpoint" {
  count  = var.create_endpoint_vpc ? 1 : 0
  vpc_id = aws_vpc.endpoint[0].id

  tags = { Name = "${var.prefix}-endpoint-rt" }
}

resource "aws_route_table_association" "endpoint" {
  count          = var.create_endpoint_vpc ? length(var.endpoint_subnet_cidrs) : 0
  subnet_id      = aws_subnet.endpoint[count.index].id
  route_table_id = aws_route_table.endpoint[0].id
}

locals {
  vpc_id     = var.create_endpoint_vpc ? aws_vpc.endpoint[0].id : var.existing_vpc_id
  subnet_ids = var.create_endpoint_vpc ? aws_subnet.endpoint[*].id : var.existing_subnet_ids
}

# =============================================================================
# Transit Gateway (optional). Only the attachment and the endpoint-VPC routes are built here.
# TGW route tables and the app-VPC side routes belong to the network team.
# =============================================================================

resource "aws_ec2_transit_gateway_vpc_attachment" "endpoint" {
  count              = var.transit_gateway_id != "" ? 1 : 0
  transit_gateway_id = var.transit_gateway_id
  vpc_id             = local.vpc_id
  subnet_ids         = local.subnet_ids

  tags = { Name = "${var.prefix}-endpoint-vpc" }
}

resource "aws_route" "to_tgw" {
  for_each               = var.create_endpoint_vpc && var.transit_gateway_id != "" ? toset(var.tgw_routed_cidrs) : toset([])
  route_table_id         = aws_route_table.endpoint[0].id
  destination_cidr_block = each.value
  transit_gateway_id     = var.transit_gateway_id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.endpoint]
}

# =============================================================================
# Security groups on the endpoints: inbound only from approved client CIDRs.
# Interface endpoints don't need outbound rules.
# =============================================================================

resource "aws_security_group" "frontend" {
  name        = "${var.prefix}-frontend-pl"
  description = "WS2 front-end PrivateLink: HTTPS from approved client networks"
  vpc_id      = local.vpc_id

  ingress {
    description = "UI, REST API, serving endpoints"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = var.allowed_client_cidrs
  }

  tags = { Name = "${var.prefix}-frontend-pl" }
}

resource "aws_security_group" "service_direct" {
  count       = var.enable_service_direct ? 1 : 0
  name        = "${var.prefix}-lakebase-service-direct"
  description = "Lakebase Service Direct PrivateLink: Postgres (and optionally Data API) from approved client networks"
  vpc_id      = local.vpc_id

  ingress {
    description = "Lakebase Postgres"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = var.allowed_client_cidrs
  }

  dynamic "ingress" {
    for_each = var.enable_lakebase_data_api ? [1] : []
    content {
      description = "Lakebase Data API"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = var.allowed_client_cidrs
    }
  }

  tags = { Name = "${var.prefix}-lakebase-service-direct" }
}

# =============================================================================
# PrivateLink VPC endpoints
# private_dns_enabled stays false on both: DNS is handled by the private hosted zones in dns.tf,
# so the front-end and Service Direct names are routed separately (never the *.privatelink wildcard to Service Direct).
# =============================================================================

resource "aws_vpc_endpoint" "frontend" {
  vpc_id              = local.vpc_id
  service_name        = var.frontend_endpoint_service_name
  vpc_endpoint_type   = "Interface"
  subnet_ids          = local.subnet_ids
  security_group_ids  = [aws_security_group.frontend.id]
  private_dns_enabled = false

  tags = { Name = "${var.prefix}-frontend-pl" }
}

resource "aws_vpc_endpoint" "service_direct" {
  count               = var.enable_service_direct ? 1 : 0
  vpc_id              = local.vpc_id
  service_name        = var.service_direct_endpoint_service_name
  vpc_endpoint_type   = "Interface"
  subnet_ids          = local.subnet_ids
  security_group_ids  = [aws_security_group.service_direct[0].id]
  private_dns_enabled = false

  tags = { Name = "${var.prefix}-lakebase-service-direct" }
}
