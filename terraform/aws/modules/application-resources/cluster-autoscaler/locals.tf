locals {
  name_prefix = "${var.environment}-${var.project_name}-cluster-autoscaler"

  common_tags = merge(
    {
      "Environment" = var.environment
      "Project"     = var.project_name
      "Component"   = "cluster-autoscaler"
      "ManagedBy"   = "terraform"
    },
    var.common_tags
  )

  role_name = coalesce(var.role_name, "${local.name_prefix}")

}

locals {
  scaling_cluster_names = setunion(toset(keys(var.cluster_service_accounts)), var.additional_scaling_cluster_names)
}
