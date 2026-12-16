output "classified_alarm_ocids" {
  description = "OCI alarm OCIDs keyed by logical rule and severity."
  value       = { for key, alarm in oci_monitoring_alarm.classified_alarms : key => alarm.id }
}

output "classified_alarm_names" {
  description = "OCI alarm display names keyed by logical rule and severity."
  value       = { for key, alarm in oci_monitoring_alarm.classified_alarms : key => alarm.display_name }
}

output "alarms_by_classification" {
  description = "Alarm keys grouped by classification."
  value       = local.alarms_by_classification
}
