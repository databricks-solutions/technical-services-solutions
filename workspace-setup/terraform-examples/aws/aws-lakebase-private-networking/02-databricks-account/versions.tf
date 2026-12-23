terraform {
  required_version = ">= 1.5.0"

  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = ">= 1.147.0, < 2.0.0"
    }
  }
}

# Account-level only (accounts.cloud.databricks.com): this stack never calls the WS2 workspace URL,
# so it keeps working from anywhere after WS2's public access is blocked.
# No AWS credentials are used here.
#   export DATABRICKS_CLIENT_ID=<account-admin SP application ID>
#   export DATABRICKS_CLIENT_SECRET=<OAuth secret>
provider "databricks" {
  alias      = "account"
  host       = "https://accounts.cloud.databricks.com"
  account_id = var.databricks_account_id
}
