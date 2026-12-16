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

variable "external_dns_hosted_zone_arns" {
  description = "List of Route53 hosted zone ARNs external-dns is allowed to manage records in"
  type        = list(string)
}

variable "external_dns_namespace" {
  description = "Namespace external-dns is installed on"
  type        = string
  default     = "kube-system"
}

variable "external_dns_service_account_name" {
  description = "Service Account Name of external-dns"
  type        = string
  default     = "external-dns-sa"
}

variable "domain_filters" {
  description = "List of domains external-dns is allowed to manage records for (--domain-filter)"
  type        = list(string)
  default     = []
}

variable "aws_zone_type" {
  description = "Which zone type external-dns should manage records in (public, private, or empty for both)"
  type        = string
  default     = "public"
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
