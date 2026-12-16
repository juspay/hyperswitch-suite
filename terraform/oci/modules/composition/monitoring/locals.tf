locals {
  name_prefix = "${var.environment}-${var.region}-${var.project_name}"
  severity_map = {
    sev1 = "CRITICAL"
    sev2 = "ERROR"
    sev3 = "WARNING"
  }
  common_tags = merge({
    Environment = var.environment
    Project     = var.project_name
    Region      = var.region
    Component   = "monitoring"
    ManagedBy   = "terraform"
  }, var.freeform_tags)

  rules = merge(
    { for key, rule in var.classified_metric_alarms : key => rule if rule.dimension_group == null },
    [
      for key, rule in var.classified_metric_alarms : {
        for member, dimensions in var.dimension_groups[rule.dimension_group] :
        "${key}-${member}" => merge(rule, { dimensions = dimensions })
      } if rule.dimension_group != null
    ]...
  )

  dimensions = {
    for key, rule in local.rules :
    key => length(rule.dimensions) > 0 ? rule.dimensions : lookup(var.dimension_map, coalesce(rule.dimension_key, "-"), {})
  }

  metric_selectors = {
    for key, rule in local.rules :
    key => join("", [
      "${rule.metric_name}[${rule.interval}]",
      length(local.dimensions[key]) == 0 ? "" : format("{%s}", join(", ", [
        for dimension, value in local.dimensions[key] : "${dimension} = ${jsonencode(value)}"
      ])),
      length(rule.group_by) == 0 ? "" : ".groupBy(${join(", ", rule.group_by)})",
    ])
  }

  classified_alarms = merge([
    for key, rule in local.rules : {
      for severity, config in rule.severities : "${key}-${severity}" => {
        name                  = "${severity}-${local.name_prefix}-${key}"
        classification        = rule.classification
        severity              = severity
        oci_severity          = local.severity_map[severity]
        description           = config.description
        namespace             = rule.namespace
        enabled               = rule.enabled
        metric_compartment_id = coalesce(rule.metric_compartment_id, var.compartment_id)
        dimensions_resolved   = (rule.dimension_key == null && rule.dimension_group == null) || length(local.dimensions[key]) > 0
        topic_ocid            = lookup(var.topic_ocids, severity, "")
        query = config.query != null ? config.query : (
          config.absence_duration != null
          ? "${local.metric_selectors[key]}.absent(${config.absence_duration})"
          : "${local.metric_selectors[key]}.${rule.statistic}() ${config.comparison} ${config.threshold}"
        )
        pending_duration    = config.pending_duration
        split_notifications = rule.split_notifications
      }
    }
  ]...)

  alarms_by_classification = {
    for key, alarm in local.classified_alarms : alarm.classification => key...
  }
}
