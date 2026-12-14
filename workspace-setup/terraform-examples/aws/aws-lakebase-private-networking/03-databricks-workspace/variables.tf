# ---- From stack 02 outputs ----

variable "ws2_workspace_id" {
  description = "WS2 workspace ID (stack 02 output workspace_id)."
  type        = string
}

variable "ws2_workspace_url" {
  description = "WS2 URL (stack 02 output workspace_url)."
  type        = string
}

variable "databricks_account_id" {
  description = "Databricks account ID (Enterprise tier)."
  type        = string
  sensitive   = true
}

variable "ws1_workspace_url" {
  description = "URL of the existing WS1 (for example https://dbc-xxxx.cloud.databricks.com). Used for UC bindings and grants on existing objects."
  type        = string
}

variable "prefix" {
  description = "Name prefix for Databricks and AWS objects."
  type        = string
  default     = "ws2-lakebase"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.prefix))
    error_message = "prefix must be 3-24 characters: lowercase letters, digits and hyphens (the NCC name limit is 30)."
  }
}

variable "tags" {
  description = "Tags on the Lakebase project."
  type        = map(string)
  default = {
    project = "lakebase_feature_serving"
  }
}

variable "enable_compliance_security_profile" {
  description = "Turn on the Compliance Security Profile for WS2. Lakebase pgaudit SQL audit logging is applied only when the HIPAA standard is selected. Decide with InfoSec."
  type        = bool
  default     = false
}

variable "compliance_standards" {
  description = "Compliance standards for the CSP, for example [\"HIPAA\"] (enables Lakebase pgaudit), [\"PCI_DSS\"] or [\"NONE\"]."
  type        = list(string)
  default     = ["NONE"]
}

variable "disable_personal_access_tokens" {
  description = "Turn off PATs in WS2 so only OAuth is used."
  type        = bool
  default     = true
}

variable "catalog_bindings" {
  description = "ISOLATED catalogs to bind to WS2, mapped to BINDING_TYPE_READ_ONLY or BINDING_TYPE_READ_WRITE. Sources can be read-only; the synced-table target and storage catalogs must be read-write. OPEN catalogs need no binding."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for b in values(var.catalog_bindings) : contains(["BINDING_TYPE_READ_ONLY", "BINDING_TYPE_READ_WRITE"], b)])
    error_message = "catalog_bindings values must be BINDING_TYPE_READ_ONLY or BINDING_TYPE_READ_WRITE."
  }
}

variable "storage_credential_bindings" {
  description = "Isolated storage credentials (used by the feature tables) to bind to WS2."
  type        = list(string)
  default     = []
}

variable "external_location_bindings" {
  description = "Isolated external locations (used by the feature tables) to bind to WS2."
  type        = list(string)
  default     = []
}

variable "sync_principal" {
  description = "Application ID of the identity that creates the synced tables (the Terraform service principal). The sync pipelines run as this identity, so it gets the UC grants."
  type        = string
}

variable "sync_storage_catalog" {
  description = "Regular UC catalog (not a Lakebase catalog) for synced-table pipeline metadata."
  type        = string
}

variable "sync_storage_schema" {
  description = "Schema in sync_storage_catalog for pipeline metadata."
  type        = string
  default     = "lakebase_sync_meta"
}

variable "create_sync_storage_schema" {
  description = "Create sync_storage_schema. Set false if it already exists."
  type        = bool
  default     = true
}

variable "create_synced_table_target_schemas" {
  description = "Create the UC schemas that the synced_tables keys point to (catalog.schema). Set false if they already exist."
  type        = bool
  default     = false
}

variable "system_schemas" {
  description = "System schemas to turn on for the metastore, for example [\"access\"]. Leave empty if they're already enabled for WS1 (they're metastore-wide)."
  type        = list(string)
  default     = []
}

variable "create_lakebase" {
  description = "Create the Lakebase project and synced tables in WS2."
  type        = bool
  default     = true
}

variable "lakebase_project_id" {
  description = "Lakebase project ID (1-63 chars, lowercase letters, digits, hyphens; starts with a letter)."
  type        = string
  default     = "feature-serving"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,62}$", var.lakebase_project_id))
    error_message = "lakebase_project_id must start with a lowercase letter and contain only lowercase letters, digits and hyphens (max 63)."
  }
}

variable "lakebase_min_cu" {
  description = "Minimum CU for the primary endpoint (about 2 GB RAM per CU). Size from read QPS and p99."
  type        = number
  default     = 4
}

variable "lakebase_max_cu" {
  description = "Maximum CU for the primary endpoint. max - min must not exceed 16."
  type        = number
  default     = 8
}

variable "lakebase_scale_to_zero" {
  description = "Allow scale-to-zero. Keep false for production feature serving. Must be false when HA is on."
  type        = bool
  default     = false
}

variable "lakebase_ha_computes" {
  description = "Computes behind the primary endpoint: 1 = no HA, 2-4 = primary + 1-3 secondaries for failover."
  type        = number
  default     = 2

  validation {
    condition     = var.lakebase_ha_computes >= 1 && var.lakebase_ha_computes <= 4
    error_message = "lakebase_ha_computes must be between 1 and 4."
  }
}

variable "lakebase_readable_secondaries" {
  description = "Allow read-only connections to the HA secondaries."
  type        = bool
  default     = false
}

variable "lakebase_read_replicas" {
  description = "Number of separate read-only endpoints (read replicas)."
  type        = number
  default     = 0
}

variable "lakebase_pitr_retention" {
  description = "Point-in-time recovery window, whole seconds between 172800s (2 days) and 3024000s (35 days)."
  type        = string
  default     = "2592000s" # 30 days
}

variable "lakebase_postgres_database" {
  description = "Postgres database that receives the synced tables."
  type        = string
  default     = "databricks_postgres"
}

variable "lakebase_consumer_sps" {
  description = "Service principals that read Lakebase directly over Service Direct, keyed by Postgres role_id, valued by application ID. Table-level GRANTs are then run in SQL (see outputs)."
  type        = map(string)
  default     = {}
}

variable "synced_tables" {
  description = <<-EOT
    Synced tables, keyed by the 3-part UC name of the synced table (catalog.schema.table) in a catalog bound read-write to WS2.
    The Postgres table is created as <schema>.<table> in lakebase_postgres_database.
    Source tables need a primary key, and Change Data Feed for TRIGGERED or CONTINUOUS.
    ltap_direct_writes turns on LTAP Direct Writes (spec.accelerated_sync). Bulk loads write straight to the branch's
    storage layer instead of going through the live Postgres endpoint. It speeds up the initial load in every mode, and
    every sync in SNAPSHOT mode. It needs PG 16–18. It can only be set when the synced table is created: changing it
    later means deleting and recreating the table. Only B-tree indexes keep later full loads on Direct Writes.
  EOT
  type = map(object({
    source_table        = string
    primary_key_columns = list(string)
    scheduling_policy   = optional(string, "TRIGGERED")
    ltap_direct_writes  = optional(bool, false)
  }))
  default = {}

  validation {
    condition     = alltrue([for t in values(var.synced_tables) : contains(["SNAPSHOT", "TRIGGERED", "CONTINUOUS"], t.scheduling_policy)])
    error_message = "scheduling_policy must be SNAPSHOT, TRIGGERED or CONTINUOUS."
  }

  validation {
    condition     = alltrue([for k, t in var.synced_tables : length(split(".", k)) == 3 && length(split(".", t.source_table)) == 3])
    error_message = "synced_tables keys and source_table values must be 3-part names (catalog.schema.table)."
  }
}

variable "lakebase_uc_catalog_name" {
  description = "Optional: register the Lakebase database as this UC catalog (MD Phase 6). Empty = don't register. Needs CREATE CATALOG on the metastore."
  type        = string
  default     = ""
}
