terraform {
  required_version = ">= 1.5.7"

  required_providers {
    cloudinit = {
      source  = "hashicorp/cloudinit"
      version = "= 2.4.1"
    }
    null = {
      source  = "hashicorp/null"
      version = "= 3.3.2"
    }
  }
}
