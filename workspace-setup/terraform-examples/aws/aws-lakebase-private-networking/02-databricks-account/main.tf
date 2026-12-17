# =============================================================================
# Register the customer's KMS key. The key itself lives in the customer AWS account (stack 01).
# =============================================================================

resource "databricks_mws_customer_managed_keys" "managed_services" {
  count      = var.managed_services_kms_key_arn != "" ? 1 : 0
  provider   = databricks.account
  account_id = var.databricks_account_id

  aws_key_info {
    key_arn   = var.managed_services_kms_key_arn
    key_alias = var.managed_services_kms_key_alias
  }

  use_cases = ["MANAGED_SERVICES"]
}

# =============================================================================
# Register the customer's VPC endpoints
# =============================================================================

resource "databricks_mws_vpc_endpoint" "frontend" {
  provider            = databricks.account
  account_id          = var.databricks_account_id
  aws_vpc_endpoint_id = var.frontend_aws_vpc_endpoint_id
  vpc_endpoint_name   = "${var.prefix}-frontend-${var.region}"
  region              = var.region
}

resource "databricks_mws_vpc_endpoint" "service_direct" {
  count               = var.service_direct_aws_vpc_endpoint_id != "" ? 1 : 0
  provider            = databricks.account
  account_id          = var.databricks_account_id
  aws_vpc_endpoint_id = var.service_direct_aws_vpc_endpoint_id
  vpc_endpoint_name   = "${var.prefix}-lakebase-sd-${var.region}"
  region              = var.region
}

# =============================================================================
# Private Access Settings. ENDPOINT level: only WS2's own endpoints are allowed.
# Service Direct must be allowed here too, or Lakebase connections through it are rejected.
# Once a PAS is attached to a workspace it can't be detached, only replaced.
# =============================================================================

resource "databricks_mws_private_access_settings" "ws2" {
  provider                     = databricks.account
  private_access_settings_name = "${var.prefix}-pas"
  region                       = var.region
  public_access_enabled        = var.public_access_enabled
  private_access_level         = "ENDPOINT"
  allowed_vpc_endpoint_ids = concat(
    [databricks_mws_vpc_endpoint.frontend.vpc_endpoint_id],
    databricks_mws_vpc_endpoint.service_direct[*].vpc_endpoint_id,
  )
}

# =============================================================================
# WS2: serverless workspace. No customer VPC, cross-account role or root bucket.
# =============================================================================

resource "databricks_mws_workspaces" "ws2" {
  provider       = databricks.account
  account_id     = var.databricks_account_id
  workspace_name = var.workspace_name
  aws_region     = var.region
  compute_mode   = "SERVERLESS"

  private_access_settings_id               = databricks_mws_private_access_settings.ws2.private_access_settings_id
  managed_services_customer_managed_key_id = one(databricks_mws_customer_managed_keys.managed_services[*].customer_managed_key_id)

  custom_tags = var.workspace_custom_tags
}

# =============================================================================
# NCC for WS2 serverless egress, with an optional private S3 rule.
# Databricks creates and owns the S3 VPC endpoint. The customer merges the bucket policy statement
# (output ncc_s3_bucket_policy_statement) in their AWS account; this stack never edits bucket policies.
# =============================================================================

resource "databricks_mws_network_connectivity_config" "ws2" {
  provider = databricks.account
  name     = "${var.prefix}-ncc"
  region   = var.region
}

resource "databricks_mws_ncc_binding" "ws2" {
  provider                       = databricks.account
  network_connectivity_config_id = databricks_mws_network_connectivity_config.ws2.network_connectivity_config_id
  workspace_id                   = databricks_mws_workspaces.ws2.workspace_id
}

resource "databricks_mws_ncc_private_endpoint_rule" "s3" {
  count                          = length(var.ncc_s3_bucket_names) > 0 ? 1 : 0
  provider                       = databricks.account
  network_connectivity_config_id = databricks_mws_network_connectivity_config.ws2.network_connectivity_config_id
  endpoint_service               = "com.amazonaws.${var.region}.s3"
  resource_names                 = var.ncc_s3_bucket_names
  enabled                        = var.ncc_s3_rule_enabled
}

# =============================================================================
# Attach WS2 to the EXISTING metastore
# =============================================================================

data "databricks_metastore" "existing" {
  provider     = databricks.account
  metastore_id = var.metastore_id
}

resource "databricks_metastore_assignment" "ws2" {
  provider     = databricks.account
  workspace_id = databricks_mws_workspaces.ws2.workspace_id
  metastore_id = var.metastore_id

  lifecycle {
    precondition {
      condition     = data.databricks_metastore.existing.metastore_info[0].region == var.region
      error_message = "The metastore is not in var.region. WS2 must be in the same region as the shared metastore."
    }
  }

  depends_on = [databricks_mws_ncc_binding.ws2]
}

# =============================================================================
# Identity. Users and groups come from the account (SSO + SCIM at account level).
# =============================================================================

data "databricks_user" "admins" {
  for_each  = toset(var.workspace_admin_users)
  provider  = databricks.account
  user_name = each.value
}

resource "databricks_mws_permission_assignment" "admins" {
  for_each     = data.databricks_user.admins
  provider     = databricks.account
  workspace_id = databricks_mws_workspaces.ws2.workspace_id
  principal_id = each.value.id
  permissions  = ["ADMIN"]

  depends_on = [databricks_metastore_assignment.ws2]
}

data "databricks_group" "ws2" {
  for_each     = var.workspace_groups
  provider     = databricks.account
  display_name = each.key
}

resource "databricks_mws_permission_assignment" "groups" {
  for_each     = var.workspace_groups
  provider     = databricks.account
  workspace_id = databricks_mws_workspaces.ws2.workspace_id
  principal_id = data.databricks_group.ws2[each.key].id
  permissions  = [each.value]

  depends_on = [databricks_metastore_assignment.ws2]
}

resource "databricks_service_principal" "ws2" {
  for_each     = var.service_principals
  provider     = databricks.account
  display_name = each.value
}

resource "databricks_mws_permission_assignment" "service_principals" {
  for_each     = databricks_service_principal.ws2
  provider     = databricks.account
  workspace_id = databricks_mws_workspaces.ws2.workspace_id
  principal_id = each.value.id
  permissions  = ["USER"]

  depends_on = [databricks_metastore_assignment.ws2]
}
