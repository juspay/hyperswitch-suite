variable "environment" {
  type        = string
  description = "Environment used in alarm names and tags."
}

variable "project_name" {
  type        = string
  description = "Project used in alarm names and tags."
}

variable "region" {
  type        = string
  description = "Region used in alarm names and tags; the provider selects the API region."
}

variable "compartment_id" {
  type        = string
  description = "Compartment containing the alarms and, by default, the metrics."
}

variable "is_enabled" {
  type        = bool
  default     = false
  description = "Enable alarm evaluation after the queries and notification subscriptions are verified."
}

variable "freeform_tags" {
  type        = map(string)
  default     = {}
  description = "Additional tags applied to every alarm."
}

variable "topic_ocids" {
  type        = map(string)
  default     = {}
  description = "Notifications topic OCIDs keyed by severity, shared by all classifications."
}

variable "dimension_map" {
  type        = map(map(string))
  default     = {}
  description = "Named dimension sets resolved from the monitored resources by the caller."
}

variable "dimension_groups" {
  type        = map(map(map(string)))
  default     = {}
  description = "Named groups of resources, keyed by stable resource name within each group. Empty groups emit no alarms."
}

variable "classified_metric_alarms" {
  description = "Alarm rules keyed by logical name, with one OCI alarm per severity. Explicit dimensions override dimension_key. Each severity uses a threshold, a dedicated absence predicate, or a full MQL query."
  type = map(object({
    classification        = string
    namespace             = string
    metric_name           = string
    metric_compartment_id = optional(string)
    dimension_key         = optional(string)
    dimension_group       = optional(string)
    dimensions            = optional(map(string), {})
    interval              = optional(string, "1m")
    statistic             = optional(string, "mean")
    enabled               = optional(bool, true)
    group_by              = optional(list(string), [])
    split_notifications   = optional(bool, false)
    severities = map(object({
      description      = string
      threshold        = optional(number)
      comparison       = optional(string, ">=")
      absence_duration = optional(string)
      query            = optional(string)
      pending_duration = optional(string, "PT1M")
    }))
  }))
  default = {}

  validation {
    condition = alltrue([
      for rule in values(var.classified_metric_alarms) : contains(keys(rule.severities), "sev1") && alltrue([
        for severity in keys(rule.severities) : contains(["sev1", "sev2", "sev3"], severity)
      ])
    ])
    error_message = "Every classified rule must define sev1 and may also define sev2 and sev3."
  }

  validation {
    condition = alltrue([
      for rule in values(var.classified_metric_alarms) :
      rule.dimension_group == null || (rule.dimension_key == null && length(rule.dimensions) == 0)
    ])
    error_message = "A rule using dimension_group cannot also specify dimension_key or dimensions."
  }

  validation {
    condition = alltrue(flatten([
      for rule in values(var.classified_metric_alarms) : [
        for severity in values(rule.severities) :
        length(compact([severity.threshold == null ? null : "threshold", severity.absence_duration, severity.query])) == 1 &&
        contains([">", ">=", "<", "<=", "==", "!="], severity.comparison)
      ]
    ]))
    error_message = "Each severity requires exactly one of threshold, absence_duration, or query, and a valid comparison operator."
  }
}
