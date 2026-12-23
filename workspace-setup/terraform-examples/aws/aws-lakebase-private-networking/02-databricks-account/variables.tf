variable "databricks_account_id" {
  description = "Databricks account ID (Enterprise tier)."
  type        = string
  sensitive   = true
}

variable "region" {
  description = "Region for WS2 and the NCC. Must match the existing UC metastore."
  type        = string
}

variable "prefix" {
  description = "Name prefix for Databricks account objects."
  type        = string
  default     = "ws2-lakebase"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.prefix))
    error_message = "prefix must be 3-24 characters: lowercase letters, digits and hyphens (the NCC name limit is 30)."
  }
}

variable "workspace_name" {
  description = "Display name of WS2."
  type        = string
  default     = "ws2-lakebase-private"
}

variable "workspace_custom_tags" {
  description = "Tags on WS2. They can be changed later but never fully removed."
  type        = map(string)
  default = {
    project = "lakebase_feature_serving"
  }
}

variable "metastore_id" {
  description = "ID of the EXISTING metastore that WS1 uses. This stack never creates a metastore."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f-]{36}$", var.metastore_id))
    error_message = "metastore_id must be the UUID of the existing metastore."
  }
}

# ---- Handoff from stack 01 (customer AWS) ----

variable "frontend_aws_vpc_endpoint_id" {
  description = "AWS ID (vpce-...) of the front-end endpoint, from stack 01 output handoff_to_databricks."
  type        = string

  validation {
    condition     = startswith(var.frontend_aws_vpc_endpoint_id, "vpce-")
    error_message = "frontend_aws_vpc_endpoint_id must be an AWS VPC endpoint ID (vpce-...)."
  }
}

variable "service_direct_aws_vpc_endpoint_id" {
  description = "AWS ID (vpce-...) of the Lakebase Service Direct endpoint, from stack 01. Empty if not used."
  type        = string
  default     = ""
}

variable "managed_services_kms_key_arn" {
  description = "ARN of the KMS key from stack 01. Empty = no CMK. Best set when WS2 is created; it can also be added later through the Account API."
  type        = string
  default     = ""
}

variable "managed_services_kms_key_alias" {
  description = "Alias of the KMS key from stack 01 (alias/...)."
  type        = string
  default     = ""
}

# ---- Access ----

variable "public_access_enabled" {
  description = "Public access to WS2. true in phase 1 (bootstrap), false in the final phase after private DNS is tested."
  type        = bool
  default     = true
}

# ---- NCC ----

variable "ncc_s3_bucket_names" {
  description = "Feature-table buckets (same region) whose policies restrict by VPC endpoint / network. An NCC S3 private endpoint rule is created for them. Leave empty if not needed."
  type        = list(string)
  default     = []
}

variable "ncc_s3_rule_enabled" {
  description = "Set true only after the customer has merged the bucket policy statement and connection_state is ESTABLISHED."
  type        = bool
  default     = false
}

# ---- Identity ----

variable "workspace_admin_users" {
  description = "Account users (emails) to make WS2 admins."
  type        = list(string)
  default     = []
}

variable "workspace_groups" {
  description = "Account groups (synced via SCIM) to add to WS2, mapped to USER or ADMIN."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for p in values(var.workspace_groups) : contains(["USER", "ADMIN"], p)])
    error_message = "workspace_groups values must be USER or ADMIN."
  }
}

variable "service_principals" {
  description = "Service principals to create and add to WS2 as USER, keyed by short name, valued by display name."
  type        = map(string)
  default     = {}
}
