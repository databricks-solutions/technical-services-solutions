# AWS: private serverless Lakebase workspace (front-end PrivateLink + Service Direct)

Terraform for a private serverless workspace that hosts Lakebase next to an existing workspace on the same
Unity Catalog metastore. In this README:

- **WS1** is the existing workspace (for example a public one that writes the Delta source tables). Nothing in WS1 changes.
- **WS2** is the new serverless workspace, on the **same UC metastore**, with **public access denied**. It owns the
  Lakebase project, the synced-table pipelines and serving. Synced tables can only be created from WS2.
- Users and apps reach WS2 through a **front-end PrivateLink** endpoint; direct Postgres clients use a
  **Lakebase Service Direct** endpoint. Pipeline → Lakebase traffic stays on the Databricks internal network.

## Who does what: three separate stacks

| Stack | Runs in | Run by | Credentials | Builds |
|---|---|---|---|---|
| [`01-customer-aws`](01-customer-aws) | **Customer AWS account** | Customer cloud / network team | Customer AWS role only. **No Databricks credentials** | Endpoint VPC, security groups, front-end + Service Direct VPC endpoints, Transit Gateway attachment, Route 53 private DNS, Resolver, KMS key, compliance archive bucket |
| [`02-databricks-account`](02-databricks-account) | **Databricks account** (accounts.cloud.databricks.com) | Databricks account admin | Account-admin service principal (OAuth). **No AWS credentials** | Endpoint + KMS registration, Private Access Settings, serverless WS2, NCC, metastore assignment, users / groups / SPs |
| [`03-databricks-workspace`](03-databricks-workspace) | **WS2 and WS1** (workspace APIs) | Platform / metastore admin, ML lead | Service principal that is a user in WS1 and WS2. **No AWS credentials** | CSP, PATs off, UC bindings + grants + schemas (via WS1), Lakebase project, HA endpoint, roles, synced tables |

**How AWS is handled:** Databricks never receives AWS credentials. WS2 is serverless, so there is no cross-account IAM
role, no root bucket and no compute VPC. The customer keeps stack 01 and its state in their own AWS account. The only
things that cross between the customer and Databricks are IDs:

| From → To | Value | Where |
|---|---|---|
| 01 → 02 | front-end VPC endpoint ID, Service Direct VPC endpoint ID, KMS key ARN + alias | `handoff_to_databricks` output |
| 02 → 03 | WS2 workspace ID and URL | `workspace_id`, `workspace_url` outputs |
| 02 → customer AWS | bucket policy statement for the NCC S3 endpoint (only if buckets restrict by VPC endpoint) | `ncc_s3_bucket_policy_statement` output |

Keep each stack's state separate (for example, stack 01 in the customer's S3 backend). You can wire the handoff with
`terraform_remote_state` later, but plain variables keep the two organisations independent.

## Run order

| Step | Stack | Command / action |
|---|---|---|
| 1 | 01 | `terraform apply` with `create_dns_records = false`, then send `terraform output handoff_to_databricks` to the Databricks account admin |
| 2 | 02 | `terraform apply` with `public_access_enabled = true`. Hand `workspace_id` / `workspace_url` to stack 03 |
| 3 | Customer AWS | If stack 02 returns `ncc_s3_bucket_policy_statement`, merge it into the listed bucket policies |
| 4 | 01 | `terraform apply -var create_dns_records=true` (private zones and records) |
| 5 | Tests | Run the checks below from an app VPC or VPN client |
| 6 | 03 | `terraform apply` (workspace settings, UC bindings and grants, Lakebase, synced tables) |
| 7 | 02 | `terraform apply -var public_access_enabled=false` to lock WS2 to PrivateLink only |

**Tests (step 5):**
```bash
nslookup <ws2 host>                    # expect <databricks-region-label>.privatelink.cloud.databricks.com and a private IP
curl -sI https://<ws2 host>            # UI over the front-end endpoint
nslookup <aws-region>.service-direct.privatelink.cloud.databricks.com   # Service Direct private IP
nslookup <lakebase_host>; nc -vz <lakebase_host> 5432
```
After step 7, the same `curl` from the internet must fail.

**Teardown (dev/test):** the Lakebase project (stack 03) and the compliance archive bucket (stack 01) use
`prevent_destroy = true`, so `terraform destroy` fails until you remove those `lifecycle` blocks and run `terraform apply`.
Destroy in reverse order: 03, then 02, then 01.

Not covered by Terraform: TGW route tables and app-VPC routes, cross-account DNS zone associations and corporate DNS
forwarders (network team), SSO / SCIM (account level), model serving, orchestration jobs and telemetry export (use DABs),
and load and failover testing.

## Not validated against a live account

`terraform fmt` and `terraform validate` pass for every stack, and every argument was checked against the Databricks
provider v1.147.1 docs, but `terraform plan` / `apply` haven't been run against a live account. Run them per stack in a
sandbox account first.
These are examples for review, not a supported product.
