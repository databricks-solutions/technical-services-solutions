variable "region" {
  description = "AWS region. Must be the same region as WS2 and the shared UC metastore."
  type        = string
}

variable "prefix" {
  description = "Name prefix for AWS resources."
  type        = string
  default     = "ws2-lakebase"
}

variable "tags" {
  description = "Tags for all AWS resources."
  type        = map(string)
  default = {
    project = "lakebase_feature_serving"
  }
}

# =============================================================================
# Endpoint VPC
# =============================================================================

variable "create_endpoint_vpc" {
  description = "true = create a dedicated endpoint VPC. false = put the endpoints in an existing VPC (existing_vpc_id / existing_subnet_ids)."
  type        = bool
  default     = true
}

variable "endpoint_vpc_cidr" {
  description = "CIDR of the new endpoint VPC. Must not overlap app VPCs, VPN or on-prem ranges."
  type        = string
  default     = "10.250.0.0/24"
}

variable "endpoint_subnet_cidrs" {
  description = "One private subnet CIDR per AZ (at least 2 AZs)."
  type        = list(string)
  default     = ["10.250.0.0/26", "10.250.0.64/26"]
}

variable "availability_zones" {
  description = "AZs for the endpoint subnets, in the same order as endpoint_subnet_cidrs."
  type        = list(string)
}

variable "existing_vpc_id" {
  description = "Existing VPC for the endpoints (create_endpoint_vpc = false). Needs DNS support and DNS hostnames. Don't use WS1's classic compute VPC."
  type        = string
  default     = ""
}

variable "existing_subnet_ids" {
  description = "Existing subnets (2+ AZs) for the endpoints (create_endpoint_vpc = false)."
  type        = list(string)
  default     = []
}

variable "allowed_client_cidrs" {
  description = "CIDRs allowed to reach the endpoints: app VPCs, VPN and corporate ranges."
  type        = list(string)
}

variable "transit_gateway_id" {
  description = "Optional existing Transit Gateway to attach the endpoint VPC to."
  type        = string
  default     = ""
}

variable "tgw_routed_cidrs" {
  description = "CIDRs to route from the new endpoint VPC to the Transit Gateway."
  type        = list(string)
  default     = []
}

# =============================================================================
# Databricks PrivateLink endpoint services. Region-specific: see
# https://docs.databricks.com/aws/en/resources/ip-domain-region#privatelink-vpc-endpoint-services
# =============================================================================

variable "frontend_endpoint_service_name" {
  description = "Databricks 'General Access (including REST API)' endpoint service."
  type        = string
}

variable "enable_service_direct" {
  description = "Create the Lakebase Service Direct endpoint for apps that connect straight to Postgres."
  type        = bool
  default     = true
}

variable "service_direct_endpoint_service_name" {
  description = "Databricks 'Inbound PrivateLink for performance-intensive services' (Service Direct) endpoint service."
  type        = string
}

variable "enable_lakebase_data_api" {
  description = "Also open 443 on the Service Direct endpoint for the Lakebase Data API."
  type        = bool
  default     = false
}

# =============================================================================
# Private DNS
# =============================================================================

variable "create_dns_records" {
  description = "Phase B: set true AFTER stack 02 has registered the endpoints with Databricks. Creates the private zones and records."
  type        = bool
  default     = false
}

variable "databricks_region_dns_label" {
  description = "Databricks region label: <label>.privatelink.cloud.databricks.com (for example 'nvirginia' for us-east-1). Confirm with nslookup on the WS2 URL."
  type        = string
}

variable "dns_additional_vpc_ids" {
  description = "Other VPCs in THIS AWS account to associate with the private zones (for example app VPCs)."
  type        = list(string)
  default     = []
}

variable "create_resolver_inbound_endpoint" {
  description = "Create a Route 53 Resolver inbound endpoint for on-prem / VPN conditional forwarding."
  type        = bool
  default     = false
}

variable "onprem_dns_cidrs" {
  description = "CIDRs of the on-prem / VPN DNS servers allowed to query the resolver (UDP/TCP 53)."
  type        = list(string)
  default     = []
}

# =============================================================================
# KMS key for WS2 managed services
# =============================================================================

variable "databricks_account_id" {
  description = "Databricks account ID. Used only in the KMS key policy condition (aws:PrincipalTag/DatabricksAccountId). An identifier, not a credential."
  type        = string
  default     = ""
}

variable "create_managed_services_cmk" {
  description = "Create a KMS key that Databricks can use to encrypt WS2 managed services data (including Lakebase project data). Stack 02 registers it."
  type        = bool
  default     = true
}

# =============================================================================
# Compliance archive
# =============================================================================

variable "create_compliance_archive" {
  description = "Create an S3 bucket with Object Lock for audit logs and Lakebase telemetry (for regulatory retention)."
  type        = bool
  default     = true
}

variable "compliance_archive_bucket_name" {
  description = "Globally unique name for the archive bucket. Defaults to <prefix>-compliance-archive-<aws-account-id>."
  type        = string
  default     = ""
}

variable "compliance_retention_days" {
  description = "Default Object Lock retention in days."
  type        = number
  default     = 730
}

variable "compliance_object_lock_mode" {
  description = "GOVERNANCE (privileged users can override) or COMPLIANCE (nobody can delete before expiry, including root). Start with GOVERNANCE until the retention period is agreed."
  type        = string
  default     = "GOVERNANCE"

  validation {
    condition     = contains(["GOVERNANCE", "COMPLIANCE"], var.compliance_object_lock_mode)
    error_message = "compliance_object_lock_mode must be GOVERNANCE or COMPLIANCE."
  }
}
