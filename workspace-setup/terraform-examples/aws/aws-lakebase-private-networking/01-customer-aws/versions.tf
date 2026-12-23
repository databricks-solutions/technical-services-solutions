terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.76, < 7.0"
    }
  }

  # Keep state in the CUSTOMER's AWS account, for example:
  # backend "s3" {
  #   bucket         = "<customer-tf-state-bucket>"
  #   key            = "databricks/ws2/01-customer-aws.tfstate"
  #   region         = "<aws-region>"
  #   dynamodb_table = "<lock-table>"
  #   encrypt        = true
  # }
}

# Only AWS credentials are used here (AWS_PROFILE or an assumed role in the customer account).
# No Databricks credentials are needed for this stack.
provider "aws" {
  region = var.region

  default_tags {
    tags = merge(var.tags, { ManagedBy = "Terraform", Component = "databricks-ws2-customer-aws" })
  }
}
