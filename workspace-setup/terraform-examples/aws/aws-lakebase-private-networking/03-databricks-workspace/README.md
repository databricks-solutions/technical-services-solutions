# Stack 03: WS2 and Unity Catalog

**Run by:** platform / metastore admin and ML lead. **Credentials:** a service principal that is a user in WS1 and WS2.
No AWS credentials. See [../README.md](../README.md) for the full run order.

| File | Builds |
|---|---|
| `workspace_settings.tf` | Compliance Security Profile, PATs off (WS2) |
| `unity_catalog.tf` | Workspace bindings, pipeline storage schema, target schemas, least-privilege grants, system schemas (run through **WS1**, so it isn't affected by WS2 going private) |
| `lakebase.tf` | Lakebase project (`prevent_destroy`), protected `production` branch, HA primary endpoint, read replicas, OAuth Postgres roles, synced tables, optional UC catalog for the Lakebase DB |

**Prerequisites**
- The SP has ownership or `MANAGE` on the catalogs, credentials and locations you bind, and on the source tables;
  `USE CATALOG` + `CREATE SCHEMA` on the storage and target catalogs; `CREATE CATALOG` if `lakebase_uc_catalog_name` is set.
- Source tables have a `PRIMARY KEY` and Change Data Feed (for TRIGGERED / CONTINUOUS). No null bytes in strings.
- The storage catalog is a regular UC catalog (not a Lakebase catalog) where the SP can create tables.

```bash
cp terraform.tfvars.example terraform.tfvars   # paste stack 02's workspace_id / workspace_url
terraform init && terraform apply
```
- *"conflicting operations in progress"*: Lakebase allows one change per branch at a time. Run `apply` again, or use `-parallelism=1`.
- Once the synced tables are ONLINE, run `postgres_grant_sql` as the project owner.
- `ltap_direct_writes` (LTAP Direct Writes, `accelerated_sync`) is fixed when a synced table is created. Choose it
  before the first apply. Changing it later means deleting and recreating the synced table, which triggers a full reload.
- Direct Writes uploads to the Lakebase storage bucket through serverless egress. If WS2 later gets a *restricted*
  serverless network policy, allow that bucket, or the initial load fails with an S3 `Connection reset`
  ("SNI not allowed by network policy").
- After WS2's public access is blocked, run this stack from a network that reaches WS2 privately.
