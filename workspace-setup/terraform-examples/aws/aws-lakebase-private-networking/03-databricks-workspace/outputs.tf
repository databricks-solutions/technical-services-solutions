output "lakebase_project" {
  description = "Lakebase project resource name."
  value       = one(databricks_postgres_project.this[*].name)
}

output "lakebase_host" {
  description = "Lakebase read-write host. From the app VPC it should resolve through the Service Direct endpoint. Connect with sslmode=require and an OAuth token."
  value       = try(databricks_postgres_endpoint.primary[0].status.hosts.host, null)
}

output "synced_tables" {
  description = "Synced tables created in WS2. Check they reach ONLINE in Catalog Explorer."
  value       = keys(databricks_postgres_synced_table.this)
}

output "postgres_grant_sql" {
  description = "Run as the project owner once the syncs are ONLINE, to give consumer roles read access to the synced schemas."
  value = join("\n", flatten([
    for role_id, app_id in var.lakebase_consumer_sps : [
      for s in distinct([for k in keys(var.synced_tables) : split(".", k)[1]]) : [
        "GRANT USAGE ON SCHEMA \"${s}\" TO \"${app_id}\";",
        "GRANT SELECT ON ALL TABLES IN SCHEMA \"${s}\" TO \"${app_id}\";",
        "ALTER DEFAULT PRIVILEGES IN SCHEMA \"${s}\" GRANT SELECT ON TABLES TO \"${app_id}\";",
      ]
    ]
  ]))
}
