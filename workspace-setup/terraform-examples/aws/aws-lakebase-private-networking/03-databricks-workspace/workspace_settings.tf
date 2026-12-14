# =============================================================================
# WS2 security settings, applied through the WS2 workspace provider.
# =============================================================================

# Compliance Security Profile. Also turns on enhanced security monitoring.
# Lakebase pgaudit (SQL audit to system.access.audit) is applied only with the HIPAA standard.
resource "databricks_compliance_security_profile_workspace_setting" "ws2" {
  count    = var.enable_compliance_security_profile ? 1 : 0
  provider = databricks.ws2

  compliance_security_profile_workspace {
    is_enabled           = true
    compliance_standards = var.compliance_standards
  }
}

# OAuth only: turn off personal access tokens.
resource "databricks_workspace_conf" "ws2" {
  count    = var.disable_personal_access_tokens ? 1 : 0
  provider = databricks.ws2

  custom_config = {
    "enableTokensConfig" = "false"
  }
}
