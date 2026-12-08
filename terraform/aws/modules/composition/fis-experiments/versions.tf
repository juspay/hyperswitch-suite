terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }
    awscc = {
      source  = "hashicorp/awscc"
      version = "= 1.111.0"
    }
  }
}
