# =============================================================================
# Private DNS in the customer AWS account. Created in phase B (create_dns_records = true),
# after stack 02 has registered the endpoints with Databricks.
#
# Front-end: zone privatelink.cloud.databricks.com, record <databricks-region-label>.
#   After the PAS is attached, the WS2 URL CNAMEs to <databricks-region-label>.privatelink.cloud.databricks.com.
# Service Direct: a SEPARATE, more specific zone service-direct.privatelink.cloud.databricks.com,
#   record <aws-region>. Route 53 picks the most specific private zone, so the
#   Service Direct name never falls into the front-end zone, and no wildcard is used.
# =============================================================================

locals {
  dns_vpc_ids = distinct(concat([local.vpc_id], var.dns_additional_vpc_ids))
}

resource "aws_route53_zone" "frontend" {
  count   = var.create_dns_records ? 1 : 0
  name    = "privatelink.cloud.databricks.com"
  comment = "Databricks WS2 front-end PrivateLink (${var.prefix})"

  dynamic "vpc" {
    for_each = local.dns_vpc_ids
    content {
      vpc_id = vpc.value
    }
  }
}

resource "aws_route53_record" "frontend" {
  count   = var.create_dns_records ? 1 : 0
  zone_id = aws_route53_zone.frontend[0].zone_id
  name    = var.databricks_region_dns_label
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.frontend.dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.frontend.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_zone" "service_direct" {
  count   = var.create_dns_records && var.enable_service_direct ? 1 : 0
  name    = "service-direct.privatelink.cloud.databricks.com"
  comment = "Lakebase Service Direct PrivateLink (${var.prefix})"

  dynamic "vpc" {
    for_each = local.dns_vpc_ids
    content {
      vpc_id = vpc.value
    }
  }
}

resource "aws_route53_record" "service_direct" {
  count   = var.create_dns_records && var.enable_service_direct ? 1 : 0
  zone_id = aws_route53_zone.service_direct[0].zone_id
  name    = var.region
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.service_direct[0].dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.service_direct[0].dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# =============================================================================
# Optional Route 53 Resolver inbound endpoint for on-prem / VPN users.
# On the corporate DNS, conditionally forward *.privatelink.cloud.databricks.com to the output IPs.
# =============================================================================

resource "aws_security_group" "resolver" {
  count       = var.create_resolver_inbound_endpoint ? 1 : 0
  name        = "${var.prefix}-dns-resolver-inbound"
  description = "Route 53 Resolver inbound endpoint: DNS from on-prem / VPN"
  vpc_id      = local.vpc_id

  ingress {
    description = "DNS UDP"
    from_port   = 53
    to_port     = 53
    protocol    = "udp"
    cidr_blocks = var.onprem_dns_cidrs
  }

  ingress {
    description = "DNS TCP"
    from_port   = 53
    to_port     = 53
    protocol    = "tcp"
    cidr_blocks = var.onprem_dns_cidrs
  }

  egress {
    description = "Resolver responses"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.prefix}-dns-resolver-inbound" }
}

resource "aws_route53_resolver_endpoint" "inbound" {
  count              = var.create_resolver_inbound_endpoint ? 1 : 0
  name               = "${var.prefix}-inbound"
  direction          = "INBOUND"
  security_group_ids = [aws_security_group.resolver[0].id]

  dynamic "ip_address" {
    for_each = local.subnet_ids
    content {
      subnet_id = ip_address.value
    }
  }
}
