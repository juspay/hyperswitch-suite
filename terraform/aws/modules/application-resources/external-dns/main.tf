# IAM resources only. Workloads and service accounts are deployed by ArgoCD.
data "aws_region" "current" {}

module "external_dns_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "${local.name_prefix}-role"

  attach_external_dns_policy    = true
  external_dns_hosted_zone_arns = var.external_dns_hosted_zone_arns

  oidc_providers = {
    for cluster_name, cluster in var.cluster_service_accounts : cluster_name => {
      provider_arn               = cluster.oidc_provider_arn
      namespace_service_accounts = [for sa in cluster.service_accounts : "${sa.namespace}:${sa.name}"]
    }
  }
}
