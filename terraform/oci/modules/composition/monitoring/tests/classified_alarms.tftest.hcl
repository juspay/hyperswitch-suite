mock_provider "oci" {}

variables {
  environment    = "sandbox"
  project_name   = "hyperswitch"
  region         = "us-phoenix-1"
  compartment_id = "ocid1.compartment.oc1..mock"
  dimension_map = {
    writer = { dbInstanceRole = "PRIMARY", resourceId = "ocid1.postgresqldbsystem.oc1.phx.mock" }
  }
  topic_ocids = {
    sev1 = "ocid1.onstopic.oc1.phx.mock-sev1"
    sev2 = "ocid1.onstopic.oc1.phx.mock-sev2"
  }
  dimension_groups = { optional = {} }
}

run "scoped_severity_routing" {
  command = plan

  variables {
    is_enabled = true
    classified_metric_alarms = {
      writer-cpu = {
        classification = "postgresql-alerts"
        metric_name    = "CpuUtilization"
        namespace      = "oci_postgresql"
        dimension_key  = "writer"
        severities = {
          sev1 = { threshold = 80, description = "Critical CPU" }
          sev2 = { threshold = 70, description = "Elevated CPU" }
        }
      }
      optional-worker = {
        classification  = "postgresql-alerts"
        metric_name     = "CpuUtilization"
        namespace       = "oci_postgresql"
        dimension_group = "optional"
        severities      = { sev1 = { threshold = 80, description = "Critical CPU" } }
      }
      kafka-cpu = {
        classification = "kafka-alerts"
        namespace      = "oci_computeagent"
        metric_name    = "CpuUtilization"
        enabled        = false
        dimensions     = { resourceId = "ocid1.instance.oc1.phx.mock-kafka" }
        severities     = { sev1 = { threshold = 80, description = "Critical CPU" } }
      }
    }
  }

  assert {
    condition = (
      length(oci_monitoring_alarm.classified_alarms) == 3 &&
      oci_monitoring_alarm.classified_alarms["writer-cpu-sev1"].display_name == "sev1-sandbox-us-phoenix-1-hyperswitch-writer-cpu" &&
      oci_monitoring_alarm.classified_alarms["writer-cpu-sev1"].query == "CpuUtilization[1m]{dbInstanceRole = \"PRIMARY\", resourceId = \"ocid1.postgresqldbsystem.oc1.phx.mock\"}.mean() >= 80" &&
      one(oci_monitoring_alarm.classified_alarms["writer-cpu-sev1"].destinations) == "ocid1.onstopic.oc1.phx.mock-sev1" &&
      one(oci_monitoring_alarm.classified_alarms["kafka-cpu-sev1"].destinations) == "ocid1.onstopic.oc1.phx.mock-sev1" &&
      one(oci_monitoring_alarm.classified_alarms["writer-cpu-sev2"].destinations) == "ocid1.onstopic.oc1.phx.mock-sev2" &&
      oci_monitoring_alarm.classified_alarms["writer-cpu-sev1"].is_enabled &&
      !oci_monitoring_alarm.classified_alarms["kafka-cpu-sev1"].is_enabled
    )
    error_message = "Expected scoped alarms with stable names, shared severity routing, and the per-rule evaluation setting preserved."
  }
}

run "missing_dimension_fails_closed" {
  command = plan

  variables {
    classified_metric_alarms = {
      writer-cpu = {
        classification = "postgresql-alerts"
        metric_name    = "CpuUtilization"
        namespace      = "oci_postgresql"
        dimension_key  = "typo"
        severities     = { sev1 = { threshold = 80, description = "Critical CPU" } }
      }
    }
  }

  expect_failures = [oci_monitoring_alarm.classified_alarms["writer-cpu-sev1"]]
}

run "missing_severity_topic_fails_closed" {
  command = plan

  variables {
    classified_metric_alarms = {
      writer-cpu = {
        classification = "postgresql-alerts"
        metric_name    = "CpuUtilization"
        namespace      = "oci_postgresql"
        dimension_key  = "writer"
        severities = {
          sev1 = { threshold = 80, description = "Critical CPU" }
          sev3 = { threshold = 60, description = "Elevated CPU" }
        }
      }
    }
  }

  expect_failures = [oci_monitoring_alarm.classified_alarms["writer-cpu-sev3"]]
}
