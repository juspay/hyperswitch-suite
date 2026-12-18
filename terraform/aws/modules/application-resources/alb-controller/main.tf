# IAM resources only. Workloads and service accounts are deployed by ArgoCD.
data "aws_region" "current" {}

module "aws_load_balancer_controller_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "${local.name_prefix}-role"

  attach_load_balancer_controller_policy = true

  oidc_providers = {
    for cluster_name, cluster in var.cluster_service_accounts : cluster_name => {
      provider_arn               = cluster.oidc_provider_arn
      namespace_service_accounts = [for sa in cluster.service_accounts : "${sa.namespace}:${sa.name}"]
    }
  }
}
