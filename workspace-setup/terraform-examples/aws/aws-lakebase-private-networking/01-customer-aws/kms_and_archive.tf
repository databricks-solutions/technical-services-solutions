data "aws_caller_identity" "current" {}

# =============================================================================
# KMS key for WS2 managed services. Lives in the customer account; Databricks only gets
# kms:Encrypt / kms:Decrypt, limited to the customer's Databricks account ID. Stack 02 registers it.
# Best set when WS2 is created (it can also be added later through the Account API).
# =============================================================================

data "aws_iam_policy_document" "cmk" {
  count   = var.create_managed_services_cmk ? 1 : 0
  version = "2012-10-17"

  statement {
    sid    = "Enable IAM User Permissions"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
    actions   = ["kms:*"]
    resources = ["*"]
  }

  statement {
    sid    = "Allow Databricks to use KMS key for control plane managed services"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::414351767826:root"] # Databricks control plane account
    }
    actions   = ["kms:Encrypt", "kms:Decrypt"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/DatabricksAccountId"
      values   = [var.databricks_account_id]
    }
  }
}

resource "aws_kms_key" "managed_services" {
  count                   = var.create_managed_services_cmk ? 1 : 0
  description             = "Databricks WS2 managed services CMK (${var.prefix})"
  policy                  = data.aws_iam_policy_document.cmk[0].json
  enable_key_rotation     = true
  deletion_window_in_days = 30

  lifecycle {
    precondition {
      condition     = can(regex("^[0-9a-f-]{36}$", var.databricks_account_id))
      error_message = "Set databricks_account_id (UUID): the Databricks statement in the key policy is scoped to it."
    }
  }
}

resource "aws_kms_alias" "managed_services" {
  count         = var.create_managed_services_cmk ? 1 : 0
  name          = "alias/${var.prefix}-managed-services"
  target_key_id = aws_kms_key.managed_services[0].key_id
}

# =============================================================================
# Compliance archive: WORM bucket for audit logs and Lakebase telemetry exports.
# Object Lock can only be turned on when the bucket is created.
# =============================================================================

locals {
  archive_bucket_name = var.compliance_archive_bucket_name != "" ? var.compliance_archive_bucket_name : "${var.prefix}-compliance-archive-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket" "compliance_archive" {
  count               = var.create_compliance_archive ? 1 : 0
  bucket              = local.archive_bucket_name
  object_lock_enabled = true

  # Protects the compliance archive. For dev/test teardown, remove this block and run `terraform apply`
  # before `terraform destroy`. Object Lock retention can still block deleting locked objects.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "compliance_archive" {
  count  = var.create_compliance_archive ? 1 : 0
  bucket = aws_s3_bucket.compliance_archive[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_object_lock_configuration" "compliance_archive" {
  count  = var.create_compliance_archive ? 1 : 0
  bucket = aws_s3_bucket.compliance_archive[0].id

  rule {
    default_retention {
      mode = var.compliance_object_lock_mode
      days = var.compliance_retention_days
    }
  }

  depends_on = [aws_s3_bucket_versioning.compliance_archive]
}

resource "aws_s3_bucket_public_access_block" "compliance_archive" {
  count                   = var.create_compliance_archive ? 1 : 0
  bucket                  = aws_s3_bucket.compliance_archive[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "compliance_archive" {
  count  = var.create_compliance_archive ? 1 : 0
  bucket = aws_s3_bucket.compliance_archive[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
