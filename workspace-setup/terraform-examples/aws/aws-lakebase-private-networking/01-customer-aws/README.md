# Stack 01: customer AWS account

**Run by:** customer cloud / network team. **Credentials:** customer AWS role only (no Databricks credentials).
See [../README.md](../README.md) for the full run order.

| File | Builds |
|---|---|
| `network.tf` | Endpoint VPC (new or existing), security groups, front-end and Service Direct VPC endpoints, optional TGW attachment |
| `dns.tf` | Private zones `privatelink.cloud.databricks.com` (record `<databricks-region-label>`) and `service-direct.privatelink.cloud.databricks.com` (record `<aws-region>`), optional Resolver inbound endpoint |
| `kms_and_archive.tf` | KMS key for WS2 managed services, Object Lock archive bucket (retention period is configurable) |

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply            # phase A: create_dns_records = false
terraform output handoff_to_databricks       # send to the Databricks account admin (IDs only, nothing secret)
# ...after stack 02 has registered the endpoints:
terraform apply -var create_dns_records=true # phase B
```

Notes:
- Private DNS on the VPC endpoints stays **off**: the private zones handle DNS, so the front-end and Service Direct
  names are routed separately. Never point `*.privatelink.cloud.databricks.com` at the Service Direct endpoint.
- Don't put the endpoints in WS1's classic compute VPC.
- VPCs in other AWS accounts: authorize and associate them with the two zones separately.
- If stack 02 returns `ncc_s3_bucket_policy_statement`, **merge** it into the listed bucket policies yourself.
- The archive bucket has `prevent_destroy` and Object Lock. Start with `GOVERNANCE` mode until retention is agreed.
  For dev/test teardown, delete its `lifecycle` block in `kms_and_archive.tf`, run `terraform apply`, then `terraform destroy`.
