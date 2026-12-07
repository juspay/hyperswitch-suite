mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_region" {
    defaults = { region = "ap-south-2" }
  }
}

variables {
  environment                       = "sandbox"
  project_name                      = "hyperswitch"
  region                            = "ap-south-2"
  kms                               = { create = true, multi_region = true }
  create_iam_role                   = true
  enable_application_kms_decryption = true
  cluster_service_accounts = {
    c1 = {
      oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.ap-south-2.amazonaws.com/id/X"
      service_accounts  = [{ namespace = "invokr", name = "invokr" }]
    }
  }
}

run "default_no_secret_read" {
  command = plan
  assert {
    condition     = length(aws_iam_role_policy.application_secret_read) == 0
    error_message = "secret read policy must be off by default"
  }
}

run "external_secret_by_name" {
  command = plan
  variables {
    application_secret = { enable_read = true, name = "sandbox/invokr" }
  }
  assert {
    condition     = jsondecode(aws_iam_role_policy.application_secret_read[0].policy).Statement[0].Resource == "arn:aws:secretsmanager:ap-south-2:123456789012:secret:sandbox/invokr-??????"
    error_message = "unexpected resource: ${aws_iam_role_policy.application_secret_read[0].policy}"
  }
  assert {
    condition     = length(aws_secretsmanager_secret.application) == 0
    error_message = "must not create the secret"
  }
}

run "created_secret" {
  command = plan
  variables {
    application_secret = { enable_read = true, create = true, name = "sandbox/invokr" }
  }
  assert {
    condition     = length(aws_iam_role_policy.application_secret_read) == 1
    error_message = "policy expected"
  }
}

run "missing_name_rejected" {
  command = plan
  variables {
    application_secret = { enable_read = true }
  }
  expect_failures = [terraform_data.application_secret_read_validation]
}

run "missing_role_rejected" {
  command = plan
  variables {
    application_secret = { enable_read = true, name = "sandbox/invokr" }
    create_iam_role    = false
  }
  expect_failures = [terraform_data.application_secret_read_validation]
}

run "regional_replica" {
  command = plan
  variables {
    application_secret = {
      create = true
      name   = "sandbox/invokr"
      replicas = {
        "ap-south-1" = { kms_key_id = "alias/replica" }
      }
    }
  }
  assert {
    condition     = one(aws_secretsmanager_secret.application[0].replica).region == "ap-south-1"
    error_message = "Secret must replicate to the requested region."
  }
}

run "replica_without_primary_rejected" {
  command = plan
  variables {
    application_secret = { replicas = { "ap-south-1" = {} } }
  }
  expect_failures = [var.application_secret]
}

run "existing_secret" {
  command = plan
  variables {
    application_secret = { arn = "arn:aws:secretsmanager:ap-south-2:123456789012:secret:sandbox/invokr-abcdef", enable_read = true }
  }
  assert {
    condition     = length(aws_secretsmanager_secret.application) == 0 && length(aws_iam_role_policy.application_secret_read) == 1
    error_message = "An existing secret must grant access without creating a secret."
  }
}
