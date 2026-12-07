resource "aws_secretsmanager_secret" "application" {
  count = var.application_secret.create ? 1 : 0

  name        = var.application_secret.name
  description = coalesce(var.application_secret.description, "Optional KMS-encrypted bootstrap configuration for ${local.name_prefix}")
  kms_key_id = (
    var.application_secret.kms_key_id != null
    ? var.application_secret.kms_key_id
    : local.kms_key_arn
  )
  recovery_window_in_days = var.application_secret.recovery_window_in_days

  force_overwrite_replica_secret = var.application_secret.force_overwrite_replica_secret

  dynamic "replica" {
    for_each = var.application_secret.replicas
    content {
      region     = replica.key
      kms_key_id = replica.value.kms_key_id
    }
  }

  lifecycle {
    precondition {
      condition     = !contains(keys(var.application_secret.replicas), local.region)
      error_message = "A secret replica must be in a different region from the primary secret."
    }
  }

  tags = merge(local.common_tags, var.application_secret.tags)

  depends_on = [terraform_data.application_secret_validation]
}
