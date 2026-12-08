terraform {
  required_version = ">= 1.5.0"

  required_providers {
    tls = {
      source  = "hashicorp/tls"
      version = "= 4.4.2"
    }

    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }
  }
}
