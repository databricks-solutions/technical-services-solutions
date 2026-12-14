# ---- Hand to stack 03 (workspace) ----

output "workspace_id" {
  value = databricks_mws_workspaces.ws2.workspace_id
}

output "workspace_url" {
  description = "After the PAS is attached, nslookup should show <label>.privatelink.cloud.databricks.com and a private IP."
  value       = databricks_mws_workspaces.ws2.workspace_url
}

output "public_access_enabled" {
  value = databricks_mws_private_access_settings.ws2.public_access_enabled
}

output "service_principal_application_ids" {
  description = "Create OAuth secrets for these in the account console and keep them in your secret manager."
  value       = { for k, sp in databricks_service_principal.ws2 : k => sp.application_id }
}

# ---- Hand back to the customer AWS team (bucket policies are theirs) ----

output "ncc_id" {
  value = databricks_mws_network_connectivity_config.ws2.network_connectivity_config_id
}

output "ncc_s3_rule_state" {
  description = "Set ncc_s3_rule_enabled = true only once connection_state = ESTABLISHED. vpc_endpoint_id can be empty right after creation: run terraform refresh."
  value = try({
    connection_state = databricks_mws_ncc_private_endpoint_rule.s3[0].connection_state
    vpc_endpoint_id  = databricks_mws_ncc_private_endpoint_rule.s3[0].vpc_endpoint_id
    enabled          = databricks_mws_ncc_private_endpoint_rule.s3[0].enabled
  }, null)
}

output "ncc_s3_bucket_policy_statement" {
  description = "For the customer AWS team: MERGE this into each bucket policy. If a policy denies unless aws:SourceVpce matches, add this VPC endpoint ID to that condition too."
  value = try(jsonencode({
    Sid       = "AllowDatabricksWS2ServerlessViaNccVpce"
    Effect    = "Allow"
    Principal = "*"
    Action    = "s3:*"
    Resource = flatten([for b in var.ncc_s3_bucket_names : [
      "arn:aws:s3:::${b}",
      "arn:aws:s3:::${b}/*",
    ]])
    Condition = {
      StringEquals = { "aws:SourceVpce" = databricks_mws_ncc_private_endpoint_rule.s3[0].vpc_endpoint_id }
    }
  }), null)
}
