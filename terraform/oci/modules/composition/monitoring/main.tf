resource "oci_monitoring_alarm" "classified_alarms" {
  for_each = local.classified_alarms

  compartment_id                                = var.compartment_id
  metric_compartment_id                         = each.value.metric_compartment_id
  display_name                                  = each.value.name
  body                                          = each.value.description
  namespace                                     = each.value.namespace
  query                                         = each.value.query
  pending_duration                              = each.value.pending_duration
  severity                                      = each.value.oci_severity
  destinations                                  = [each.value.topic_ocid]
  is_enabled                                    = var.is_enabled && each.value.enabled
  is_notifications_per_metric_dimension_enabled = each.value.split_notifications

  freeform_tags = merge(local.common_tags, {
    Classification = each.value.classification
    Severity       = each.value.severity
  })

  lifecycle {
    precondition {
      condition     = each.value.dimensions_resolved
      error_message = "Alarm ${each.key} references a missing or empty dimension set."
    }

    precondition {
      condition     = startswith(each.value.topic_ocid, "ocid1.onstopic.")
      error_message = "Alarm ${each.key} has no Notifications topic OCID for ${each.value.severity}."
    }
  }
}
