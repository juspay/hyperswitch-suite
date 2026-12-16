# ============================================================================
# Outputs
# ============================================================================

output "alb_controller_role_arn" {
  description = "The ARN of the AWS Load Balancer Controller IAM role"
  value       = module.aws_load_balancer_controller_irsa.iam_role_arn
}

output "region" {
  description = "AWS region where resources are created"
  value       = data.aws_region.current.region
}
