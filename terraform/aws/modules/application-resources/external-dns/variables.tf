# ============================================================================
# Environment & Project Configuration
# ============================================================================
variable "environment" {
  description = "Environment name (e.g., sandbox, dev, prod)"
  type        = string
}

variable "project_name" {
  description = "Project name for resource naming and tagging"
  type        = string
}

variable "external_dns_hosted_zone_arns" {
  description = "List of Route53 hosted zone ARNs external-dns is allowed to manage records in"
  type        = list(string)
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
