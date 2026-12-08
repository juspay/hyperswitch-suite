# Provider releases selected before the December 5, 2026 incident.
terraform {
  required_providers {
    archive = {
      source  = "hashicorp/archive"
      version = "= 2.8.1"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }
  }
}
