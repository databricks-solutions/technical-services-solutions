# Stack 02: Databricks account

**Run by:** Databricks account admin. **Credentials:** account-admin service principal (OAuth M2M), no AWS credentials.
Only calls accounts.cloud.databricks.com, so it works from anywhere, even after WS2 goes private.
See [../README.md](../README.md) for the full run order.

Builds: KMS key registration, front-end and Service Direct endpoint registration, Private Access
Settings at ENDPOINT level, serverless WS2, NCC + optional S3 private endpoint rule,
attachment to the existing metastore, and users / groups / service principals.

```bash
cp terraform.tfvars.example terraform.tfvars   # paste stack 01's handoff_to_databricks values
export DATABRICKS_CLIENT_ID=... DATABRICKS_CLIENT_SECRET=...
terraform init && terraform apply              # public_access_enabled = true
terraform output                               # workspace_id / workspace_url for stack 03
# final step, after the DNS tests pass:
terraform apply -var public_access_enabled=false
```

Notes:
- Set the CMK when WS2 is created. It can be added later through the Account API, but setting it up front avoids a change on a live workspace.
- `metastore_id` must be the existing metastore in the same region. This stack never creates one.
- Create OAuth secrets for `service_principal_application_ids` in the account console.
