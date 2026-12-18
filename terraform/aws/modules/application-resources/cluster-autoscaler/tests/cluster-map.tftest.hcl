provider "aws" {
  region                      = "us-east-1"
  access_key                  = "testing"
  secret_key                  = "testing"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

variables {
  environment  = "prod"
  project_name = "management"
  cluster_service_accounts = {
    new-cluster = {
      oidc_provider_arn = "arn:aws:iam::997208230940:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/NEW"
      service_accounts  = [{ namespace = "kube-system", name = "new-autoscaler" }]
    }
  }
}

run "one_cluster" {
  command = plan
  assert {
    condition     = aws_iam_role.this.name == "prod-management-cluster-autoscaler"
    error_message = "The map interface must not change IAM role naming."
  }
  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 1 && length(jsondecode(data.aws_iam_policy_document.cluster_autoscaler.json).Statement) == 2
    error_message = "One cluster needs one trust statement, discovery and one scaling statement."
  }
}

run "two_clusters_multiple_service_accounts" {
  command = plan
  variables {
    cluster_service_accounts = {
      new-cluster = {
        oidc_provider_arn = "arn:aws:iam::997208230940:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/NEW"
        service_accounts = [
          { namespace = "kube-system", name = "new-autoscaler" },
          { namespace = "operations", name = "other-autoscaler" }
        ]
      }
      old-cluster = {
        oidc_provider_arn = "arn:aws:iam::997208230940:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/OLD"
        service_accounts  = [{ namespace = "legacy", name = "old-autoscaler" }]
      }
    }
  }
  assert {
    condition = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 2 && alltrue([
      for s in jsondecode(aws_iam_role.this.assume_role_policy).Statement :
      s.Principal.Federated == "arn:aws:iam::997208230940:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/OLD" ? (
        s.Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/OLD:sub"] == ["system:serviceaccount:legacy:old-autoscaler"]
        ) : (
        s.Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/NEW:sub"] == ["system:serviceaccount:kube-system:new-autoscaler", "system:serviceaccount:operations:other-autoscaler"]
      )
    ])
    error_message = "Each OIDC provider must trust only its own cluster's service accounts."
  }
  assert {
    condition = alltrue([
      for cluster in ["old-cluster", "new-cluster"] : length([
        for s in jsondecode(data.aws_iam_policy_document.cluster_autoscaler.json).Statement : s
        if try(s.Condition.StringEquals["autoscaling:ResourceTag/k8s.io/cluster-autoscaler/${cluster}"], null) == "owned"
      ]) == 1
    ])
    error_message = "Scaling permissions must use a separate tag condition for each cluster."
  }
}

run "separate_roles_shared_policy" {
  command = plan
  variables {
    additional_scaling_cluster_names = ["old-cluster"]
    policy_description               = "Existing policy description"
  }
  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 1 && length(jsondecode(data.aws_iam_policy_document.cluster_autoscaler.json).Statement) == 3
    error_message = "Additional scaling clusters must not receive trust on this role."
  }
  assert {
    condition     = aws_iam_policy.cluster_autoscaler.description == "Existing policy description"
    error_message = "The policy description must be preservable during import."
  }
}

run "empty_map_rejected" {
  command = plan
  variables {
    cluster_service_accounts = {}
  }
  expect_failures = [var.cluster_service_accounts]
}

run "empty_service_accounts_rejected" {
  command = plan
  variables {
    cluster_service_accounts = {
      invalid = {
        oidc_provider_arn = "arn:aws:iam::997208230940:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/INVALID"
        service_accounts  = []
      }
    }
  }
  expect_failures = [var.cluster_service_accounts]
}
