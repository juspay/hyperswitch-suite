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

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_iam_policy.cluster_autoscaler](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/resources/iam_policy) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.additional](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.cluster_autoscaler](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_policy_document.cluster_autoscaler](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/data-sources/iam_policy_document) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/6.75.0/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_additional_policy_arns"></a> [additional\_policy\_arns](#input\_additional\_policy\_arns) | Additional IAM policy ARNs to attach to the role | `list(string)` | `[]` | no |
| <a name="input_additional_scaling_cluster_names"></a> [additional\_scaling\_cluster\_names](#input\_additional\_scaling\_cluster\_names) | Other clusters whose ASG tags the shared policy permits, without granting them role trust | `set(string)` | `[]` | no |
| <a name="input_cluster_service_accounts"></a> [cluster\_service\_accounts](#input\_cluster\_service\_accounts) | Map of cluster names to OIDC provider ARN and service accounts. Pass OIDC ARNs directly from EKS outputs. | <pre>map(object({<br/>    oidc_provider_arn = string<br/>    service_accounts = list(object({<br/>      namespace = string<br/>      name      = string<br/>    }))<br/>  }))</pre> | n/a | yes |
| <a name="input_common_tags"></a> [common\_tags](#input\_common\_tags) | Common tags to apply to all resources | `map(string)` | `{}` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Environment name (e.g., sandbox, integ, prod) | `string` | n/a | yes |
| <a name="input_max_session_duration"></a> [max\_session\_duration](#input\_max\_session\_duration) | Maximum session duration (in seconds) for the IAM role | `number` | `3600` | no |
| <a name="input_policy_description"></a> [policy\_description](#input\_policy\_description) | Existing policy description to preserve during imports; IAM policy description changes force replacement | `string` | `null` | no |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | Project name for resource naming and tagging | `string` | n/a | yes |
| <a name="input_role_description"></a> [role\_description](#input\_role\_description) | Description of the IAM role | `string` | `"IAM role for the Cluster Autoscaler (IRSA)"` | no |
| <a name="input_role_name"></a> [role\_name](#input\_role\_name) | Name of the IAM role. Defaults to <environment>-<project\_name>-cluster-autoscaler when null. | `string` | `null` | no |
| <a name="input_role_path"></a> [role\_path](#input\_role\_path) | Path for the IAM role and policy | `string` | `"/"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_cluster_service_accounts"></a> [cluster\_service\_accounts](#output\_cluster\_service\_accounts) | Cluster map of OIDC providers and authorized service accounts |
| <a name="output_policy_arn"></a> [policy\_arn](#output\_policy\_arn) | ARN of the Cluster Autoscaler IAM policy |
| <a name="output_region"></a> [region](#output\_region) | AWS region where resources are created |
| <a name="output_role_arn"></a> [role\_arn](#output\_role\_arn) | ARN of the Cluster Autoscaler IAM role, consumed by the Helm chart service account annotation |
| <a name="output_role_name"></a> [role\_name](#output\_role\_name) | Name of the Cluster Autoscaler IAM role |
<!-- END_TF_DOCS -->

## Cluster service accounts

This release replaces single-cluster OIDC and service-account inputs with an explicit map. There are no EKS/OIDC lookup data sources. IAM resource addresses and naming are unchanged.

```hcl
cluster_service_accounts = {
  prod-management-cluster-01 = {
    oidc_provider_arn = dependency.eks.outputs.oidc_provider_arn
    service_accounts = [
      { namespace = "kube-system", name = "cluster-autoscaler" }
    ]
  }
}
```

Add another map entry to trust another cluster on the same role. Each statement keeps its OIDC provider and service-account subjects together.

For separate roles sharing the same policy, put only the new cluster in `cluster_service_accounts` and list the old cluster under `additional_scaling_cluster_names`. This expands scaling permissions without expanding role trust. When importing an existing policy, set `policy_description` to its current description to avoid replacement. The scalar `namespace` and `service_account_name` outputs are replaced by `cluster_service_accounts`.

Example for the existing US policy handoff:

```hcl
additional_scaling_cluster_names = [dependency.legacy_eks.outputs.cluster_name]
policy_description = "Permissions for the Cluster Autoscaler to scale node groups of prd-management-cluster-01"
```
