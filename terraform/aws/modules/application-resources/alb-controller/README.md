This module creates AWS IAM resources only. Deploy the controller and its service account through ArgoCD. Pass `oidc_provider_arn` directly from the EKS module outputs.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | = 6.75.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_aws_load_balancer_controller_irsa"></a> [aws\_load\_balancer\_controller\_irsa](#module\_aws\_load\_balancer\_controller\_irsa) | terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks | ~> 5.0 |

## Resources

| Name | Type |
|------|------|
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_cluster_service_accounts"></a> [cluster\_service\_accounts](#input\_cluster\_service\_accounts) | Map of cluster names to OIDC provider ARN and service accounts. Pass OIDC ARNs directly from EKS outputs. | <pre>map(object({<br/>    oidc_provider_arn = string<br/>    service_accounts = list(object({<br/>      namespace = string<br/>      name      = string<br/>    }))<br/>  }))</pre> | n/a | yes |
| <a name="input_common_tags"></a> [common\_tags](#input\_common\_tags) | Common tags to apply to all resources | `map(string)` | `{}` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Environment name (e.g., sandbox, dev, prod) | `string` | n/a | yes |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | Project name for resource naming and tagging | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_alb_controller_role_arn"></a> [alb\_controller\_role\_arn](#output\_alb\_controller\_role\_arn) | The ARN of the AWS Load Balancer Controller IAM role |
| <a name="output_region"></a> [region](#output\_region) | AWS region where resources are created |
<!-- END_TF_DOCS -->

## Cluster service accounts

This release replaces single-cluster OIDC and service-account inputs with an explicit map. There are no EKS/OIDC lookup data sources. IAM resource addresses and naming are unchanged.

```hcl
cluster_service_accounts = {
  prod-management-cluster-01 = {
    oidc_provider_arn = dependency.eks.outputs.oidc_provider_arn
    service_accounts = [
      { namespace = "kube-system", name = "aws-load-balancer-controller-sa" }
    ]
  }
}
```

Add another map entry to trust another cluster on the same role. Each statement keeps its OIDC provider and service-account subjects together.
