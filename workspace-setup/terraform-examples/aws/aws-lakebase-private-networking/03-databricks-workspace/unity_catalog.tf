# =============================================================================
# Unity Catalog on the SHARED metastore, run through WS1 (public) so it keeps working after WS2 goes private.
# The Terraform principal needs ownership or MANAGE on these catalogs, credentials and locations.
# =============================================================================

# ---- Workspace bindings. Only needed for ISOLATED securables. ----

resource "databricks_workspace_binding" "catalogs" {
  for_each       = var.catalog_bindings
  provider       = databricks.ws1
  securable_type = "catalog"
  securable_name = each.key
  workspace_id   = var.ws2_workspace_id
  binding_type   = each.value
}

resource "databricks_workspace_binding" "storage_credentials" {
  for_each       = toset(var.storage_credential_bindings)
  provider       = databricks.ws1
  securable_type = "storage_credential"
  securable_name = each.value
  workspace_id   = var.ws2_workspace_id
  binding_type   = "BINDING_TYPE_READ_WRITE" # the only type supported for credentials
}

resource "databricks_workspace_binding" "external_locations" {
  for_each       = toset(var.external_location_bindings)
  provider       = databricks.ws1
  securable_type = "external_location"
  securable_name = each.value
  workspace_id   = var.ws2_workspace_id
  binding_type   = "BINDING_TYPE_READ_WRITE" # the only type supported for locations
}

# ---- Storage schema for synced-table pipeline metadata ----

resource "databricks_schema" "sync_storage" {
  count        = var.create_sync_storage_schema ? 1 : 0
  provider     = databricks.ws1
  catalog_name = var.sync_storage_catalog
  name         = var.sync_storage_schema
  comment      = "Synced-table pipeline metadata for WS2 Lakebase (managed by Terraform)"
}

# UC schemas that hold the synced-table entries (the keys of var.synced_tables).
resource "databricks_schema" "sync_targets" {
  for_each = var.create_synced_table_target_schemas ? toset([
    for s in distinct([for k in keys(var.synced_tables) : join(".", slice(split(".", k), 0, 2))]) : s
    if s != "${var.sync_storage_catalog}.${var.sync_storage_schema}"
  ]) : toset([])
  provider     = databricks.ws1
  catalog_name = split(".", each.value)[0]
  name         = split(".", each.value)[1]
  comment      = "Lakebase synced tables for WS2 (managed by Terraform)"
}

# ---- Least-privilege grants for the sync principal ----
# Sources: USE CATALOG, USE SCHEMA and SELECT on each source table.
# Targets and storage: USE CATALOG, plus USE SCHEMA and CREATE TABLE on the schema.
# databricks_grant is non-authoritative: other principals' grants are left alone.

locals {
  src_tables  = toset([for t in values(var.synced_tables) : t.source_table])
  src_schemas = toset([for t in local.src_tables : join(".", slice(split(".", t), 0, 2))])
  tgt_schemas = toset(concat(
    [for k in keys(var.synced_tables) : join(".", slice(split(".", k), 0, 2))],
    ["${var.sync_storage_catalog}.${var.sync_storage_schema}"],
  ))
  grant_catalogs = toset([for s in setunion(local.src_schemas, local.tgt_schemas) : split(".", s)[0]])

  schema_privileges = {
    for s in setunion(local.src_schemas, local.tgt_schemas) : s => distinct(concat(
      ["USE_SCHEMA"],
      contains(local.tgt_schemas, s) ? ["CREATE_TABLE"] : [],
    ))
  }
}

resource "databricks_grant" "sync_catalogs" {
  for_each   = local.grant_catalogs
  provider   = databricks.ws1
  catalog    = each.value
  principal  = var.sync_principal
  privileges = ["USE_CATALOG"]
}

resource "databricks_grant" "sync_schemas" {
  for_each   = local.schema_privileges
  provider   = databricks.ws1
  schema     = each.key
  principal  = var.sync_principal
  privileges = each.value

  depends_on = [databricks_schema.sync_storage, databricks_schema.sync_targets]
}

resource "databricks_grant" "sync_source_tables" {
  for_each   = local.src_tables
  provider   = databricks.ws1
  table      = each.value
  principal  = var.sync_principal
  privileges = ["SELECT"]
}

# ---- System schemas for audit and observability. Metastore-wide. ----

resource "databricks_system_schema" "this" {
  for_each = toset(var.system_schemas)
  provider = databricks.ws1
  schema   = each.value
}
