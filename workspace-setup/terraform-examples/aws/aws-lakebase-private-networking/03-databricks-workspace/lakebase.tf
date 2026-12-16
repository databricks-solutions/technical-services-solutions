# =============================================================================
# Lakebase project in WS2. Created in WS2 so it's private and the WS2 pipelines can use it.
# Lakebase allows one operation at a time per branch: endpoints and roles below are chained with depends_on.
# =============================================================================

resource "databricks_postgres_project" "this" {
  count      = var.create_lakebase ? 1 : 0
  provider   = databricks.ws2
  project_id = var.lakebase_project_id

  spec = {
    pg_version                 = 17
    display_name               = "${var.prefix} feature serving"
    history_retention_duration = var.lakebase_pitr_retention
    custom_tags                = [for k, v in var.tags : { key = k, value = v }]
    default_endpoint_settings = {
      autoscaling_limit_min_cu = var.lakebase_min_cu
      autoscaling_limit_max_cu = var.lakebase_max_cu
      no_suspension            = var.lakebase_scale_to_zero ? null : true
      suspend_timeout_duration = var.lakebase_scale_to_zero ? "300s" : null
    }
  }

  # Protects production data. For dev/test teardown, remove this block and run `terraform apply`
  # before `terraform destroy`, or destroy fails with "Instance cannot be destroyed".
  lifecycle {
    prevent_destroy = true
  }

  depends_on = [
    databricks_compliance_security_profile_workspace_setting.ws2,
  ]
}

# The 'production' branch is created with the project; adopt it and protect it.
resource "databricks_postgres_branch" "production" {
  count            = var.create_lakebase ? 1 : 0
  provider         = databricks.ws2
  branch_id        = "production"
  parent           = databricks_postgres_project.this[0].name
  replace_existing = true

  spec = {
    no_expiry    = true
    is_protected = true
  }
}

# The 'primary' read-write endpoint is created with the branch; adopt it and size it.
resource "databricks_postgres_endpoint" "primary" {
  count            = var.create_lakebase ? 1 : 0
  provider         = databricks.ws2
  endpoint_id      = "primary"
  parent           = databricks_postgres_branch.production[0].name
  replace_existing = true

  spec = {
    endpoint_type            = "ENDPOINT_TYPE_READ_WRITE"
    autoscaling_limit_min_cu = var.lakebase_min_cu
    autoscaling_limit_max_cu = var.lakebase_max_cu
    no_suspension            = var.lakebase_scale_to_zero ? null : true
    suspend_timeout_duration = var.lakebase_scale_to_zero ? "300s" : null
    group = var.lakebase_ha_computes > 1 ? {
      min                         = var.lakebase_ha_computes
      max                         = var.lakebase_ha_computes
      enable_readable_secondaries = var.lakebase_readable_secondaries
    } : null
  }

  lifecycle {
    precondition {
      condition     = !(var.lakebase_ha_computes > 1 && var.lakebase_scale_to_zero)
      error_message = "High availability requires scale-to-zero to be off: set lakebase_scale_to_zero = false."
    }
    precondition {
      condition     = var.lakebase_max_cu - var.lakebase_min_cu <= 16 && var.lakebase_min_cu <= var.lakebase_max_cu
      error_message = "lakebase_min_cu must be <= lakebase_max_cu, and max - min must not exceed 16."
    }
  }
}

resource "databricks_postgres_endpoint" "read_replica" {
  count       = var.create_lakebase ? var.lakebase_read_replicas : 0
  provider    = databricks.ws2
  endpoint_id = "read-replica-${count.index + 1}"
  parent      = databricks_postgres_branch.production[0].name

  spec = {
    endpoint_type            = "ENDPOINT_TYPE_READ_ONLY"
    autoscaling_limit_min_cu = var.lakebase_min_cu
    autoscaling_limit_max_cu = var.lakebase_max_cu
    no_suspension            = var.lakebase_scale_to_zero ? null : true
    suspend_timeout_duration = var.lakebase_scale_to_zero ? "300s" : null
  }

  depends_on = [databricks_postgres_endpoint.primary]
}

# OAuth-backed Postgres roles for direct-SQL consumers over Service Direct.
# No superuser membership: table access is granted in SQL (see output postgres_grant_sql).
resource "databricks_postgres_role" "consumers" {
  for_each = var.create_lakebase ? var.lakebase_consumer_sps : {}
  provider = databricks.ws2
  role_id  = each.key
  parent   = databricks_postgres_branch.production[0].name

  spec = {
    identity_type = "SERVICE_PRINCIPAL"
    postgres_role = each.value
    auth_method   = "LAKEBASE_OAUTH_V1"
  }

  depends_on = [databricks_postgres_endpoint.primary, databricks_postgres_endpoint.read_replica]
}

# =============================================================================
# Synced tables, created FROM WS2. The pipelines run serverless in WS2 and reach Lakebase
# over the Databricks internal network, so they need no customer networking.
# =============================================================================

resource "databricks_postgres_synced_table" "this" {
  for_each        = var.create_lakebase ? var.synced_tables : {}
  provider        = databricks.ws2
  synced_table_id = each.key

  spec = {
    source_table_full_name             = each.value.source_table
    primary_key_columns                = each.value.primary_key_columns
    scheduling_policy                  = each.value.scheduling_policy
    accelerated_sync                   = each.value.ltap_direct_writes # LTAP Direct Writes; fixed at creation
    postgres_database                  = var.lakebase_postgres_database
    branch                             = databricks_postgres_branch.production[0].name
    create_database_objects_if_missing = true
    new_pipeline_spec = {
      storage_catalog = var.sync_storage_catalog
      storage_schema  = var.sync_storage_schema
    }
  }

  depends_on = [
    databricks_postgres_endpoint.primary,
    databricks_postgres_role.consumers,
    databricks_workspace_binding.catalogs,
    databricks_workspace_binding.storage_credentials,
    databricks_workspace_binding.external_locations,
    databricks_grant.sync_catalogs,
    databricks_grant.sync_schemas,
    databricks_grant.sync_source_tables,
    databricks_schema.sync_storage,
    databricks_schema.sync_targets,
  ]
}

# =============================================================================
# Optional: register the Lakebase database as a UC catalog for governance and discovery (MD Phase 6).
# Not needed for synced tables. Needs CREATE CATALOG on the metastore.
# =============================================================================

resource "databricks_postgres_catalog" "this" {
  count      = var.create_lakebase && var.lakebase_uc_catalog_name != "" ? 1 : 0
  provider   = databricks.ws2
  catalog_id = var.lakebase_uc_catalog_name

  spec = {
    postgres_database          = var.lakebase_postgres_database
    branch                     = databricks_postgres_branch.production[0].name
    create_database_if_missing = true
  }

  depends_on = [databricks_postgres_endpoint.primary, databricks_postgres_synced_table.this]
}
