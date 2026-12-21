# ============================================================================
# Environment & Project Configuration
# ============================================================================
variable "environment" {
  description = "Environment name (e.g., sandbox, integ, prod)"
  type        = string
}

variable "project_name" {
  description = "Project name for resource naming and tagging"
  type        = string
}

# ============================================================================
# Service Account Configuration
# ============================================================================
# ============================================================================
# IAM Role Configuration
# ============================================================================
variable "role_name" {
  description = "Name of the IAM role. Defaults to <environment>-<project_name>-cluster-autoscaler when null."
  type        = string
  default     = null
}

variable "role_description" {
  description = "Description of the IAM role"
  type        = string
  default     = "IAM role for the Cluster Autoscaler (IRSA)"
}

variable "role_path" {
  description = "Path for the IAM role and policy"
  type        = string
  default     = "/"
}

variable "max_session_duration" {
  description = "Maximum session duration (in seconds) for the IAM role"
  type        = number
  default     = 3600
}

variable "additional_policy_arns" {
  description = "Additional IAM policy ARNs to attach to the role"
  type        = list(string)
  default     = []
}

# ============================================================================
# Tags
# ============================================================================
variable "common_tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "cluster_service_accounts" {
  description = "Map of cluster names to OIDC provider ARN and service accounts. Pass OIDC ARNs directly from EKS outputs."
  type = map(object({
    oidc_provider_arn = string
    service_accounts = list(object({
      namespace = string
      name      = string
    }))
  }))
  validation {
    condition = length(var.cluster_service_accounts) > 0 && alltrue([
      for cluster in values(var.cluster_service_accounts) : length(cluster.service_accounts) > 0
    ])
    error_message = "Provide at least one cluster and at least one service account per cluster."
  }
}

variable "additional_scaling_cluster_names" {
  description = "Other clusters whose ASG tags the shared policy permits, without granting them role trust"
  type        = set(string)
  default     = []
}

variable "policy_description" {
  description = "Existing policy description to preserve during imports; IAM policy description changes force replacement"
  type        = string
  default     = null
}
