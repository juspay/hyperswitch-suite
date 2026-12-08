# ============================================================================
# Outputs
# ============================================================================

output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = var.eks_cluster_name
}

output "region" {
  description = "AWS region"
  value       = var.region
}

output "lb_security_group_id" {
  description = "ID of the created load balancer security group"
  value       = aws_security_group.lb_security_group[*].id
}

output "host_domains_map" {
  description = "Map of environment names to list of host domains for Istio Gateway"
  value       = var.host_domains
}

output "ingress_hostname" {
  description = "Regional Istio ingress DNS hostname for Helm tfstate consumers"
  value       = var.ingress_hostname
}
