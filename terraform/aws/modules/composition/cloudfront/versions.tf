terraform {
  required_version = ">= 1.5.7"

  required_providers {
    null = {
      source  = "hashicorp/null"
      version = "= 3.3.2"
    }

    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }

    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }

    tls = {
      source  = "hashicorp/tls"
      version = "= 4.4.2"
    }
  }
}