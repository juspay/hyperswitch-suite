# ============================================================================
# Environment & Project Configuration
# ============================================================================
variable "region" {
  description = "AWS region"
  type        = string
}

variable "environment" {
  description = "Environment name (e.g., sandbox, dev, prod)"
  type        = string
}

variable "project_name" {
  description = "Project name for resource naming and tagging"
  type        = string
}

variable "eks_cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "alb_controller_namespace" {
  description = "Namespace ALB Controller is installed on"
  type        = string
  default     = "kube-system"
}

variable "alb_controller_service_account_name" {
  description = "Service Account Name of ALB Controller"
  type        = string
  default     = "aws-load-balancer-controller-sa"
}

# ============================================================================
# Tags
# ============================================================================
variable "common_tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# EKS outputs are supplied by the caller; no cluster/OIDC lookups are needed.
variable "oidc_provider_arn" {
  description = "OIDC provider ARN from the EKS module outputs"
  type        = string
}
