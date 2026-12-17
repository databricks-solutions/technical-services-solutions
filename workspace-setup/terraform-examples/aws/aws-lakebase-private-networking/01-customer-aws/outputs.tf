# ---- Hand these to the Databricks account admin (stack 02) ----

output "handoff_to_databricks" {
  description = "Values stack 02 needs. Nothing secret: IDs and ARNs only."
  value = {
    frontend_aws_vpc_endpoint_id       = aws_vpc_endpoint.frontend.id
    service_direct_aws_vpc_endpoint_id = one(aws_vpc_endpoint.service_direct[*].id)
    managed_services_kms_key_arn       = one(aws_kms_key.managed_services[*].arn)
    managed_services_kms_key_alias     = one(aws_kms_alias.managed_services[*].name)
  }
}

# ---- For the network team ----

output "endpoint_vpc_id" {
  value = local.vpc_id
}

output "frontend_private_ips_hint" {
  description = "Check the front-end endpoint's private IPs with this command."
  value       = "aws ec2 describe-network-interfaces --network-interface-ids ${join(" ", aws_vpc_endpoint.frontend.network_interface_ids)} --query 'NetworkInterfaces[].PrivateIpAddress'"
}

output "private_hosted_zone_ids" {
  description = "Private zones. VPCs in OTHER AWS accounts need a VPC association authorization + association."
  value = {
    frontend       = one(aws_route53_zone.frontend[*].zone_id)
    service_direct = one(aws_route53_zone.service_direct[*].zone_id)
  }
}

output "resolver_inbound_ips" {
  description = "Forward *.privatelink.cloud.databricks.com from corporate DNS to these IPs."
  value       = try([for ip in aws_route53_resolver_endpoint.inbound[0].ip_address : ip.ip], [])
}

output "compliance_archive_bucket" {
  value = one(aws_s3_bucket.compliance_archive[*].bucket)
}
