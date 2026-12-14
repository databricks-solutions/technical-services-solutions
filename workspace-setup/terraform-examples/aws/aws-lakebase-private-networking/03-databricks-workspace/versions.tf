terraform {
  required_version = ">= 1.5.0"

  required_providers {
    databricks = {
      source = "databricks/databricks"
      # 1.113.0+ for databricks_postgres_synced_table, 1.112.0+ for databricks_postgres_role.
      version = ">= 1.147.0, < 2.0.0"
    }
  }
}

# No AWS credentials are used here.
#   export DATABRICKS_CLIENT_ID=<SP application ID>  (must be a user in WS1 and WS2, with the UC privileges in the README)
#   export DATABRICKS_CLIENT_SECRET=<OAuth secret>

# WS2 (private): CSP, PAT setting, Lakebase, synced tables.
# Once WS2's public access is blocked, run this stack from a network that reaches WS2 privately.
provider "databricks" {
  alias      = "ws2"
  host       = var.ws2_workspace_url
  account_id = var.databricks_account_id
}

# WS1 (existing, public): metastore-level UC work on existing objects (bindings, grants, schemas, system schemas).
provider "databricks" {
  alias      = "ws1"
  host       = var.ws1_workspace_url
  account_id = var.databricks_account_id
}
