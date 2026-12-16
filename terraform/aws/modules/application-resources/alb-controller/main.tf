# IAM resources only. Workloads and service accounts are deployed by ArgoCD.
data "aws_region" "current" {}

module "aws_load_balancer_controller_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "${local.name_prefix}-role"

  attach_load_balancer_controller_policy = true

  oidc_providers = {
    main = {
      provider_arn               = var.oidc_provider_arn
      namespace_service_accounts = ["${var.alb_controller_namespace}:${var.alb_controller_service_account_name}"]
    }
  }
}
