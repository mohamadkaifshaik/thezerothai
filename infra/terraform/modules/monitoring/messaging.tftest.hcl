mock_provider "google" {}
variables {
  project_id     = "demo-messaging-local"
  env            = "test"
  api_hostname   = "api.example.com"
  founder_emails = ["owner@example.com"]
}

run "metrics_without_alerts_by_default" {
  command = plan
  assert {
    condition     = length(google_monitoring_alert_policy.messaging_group_repair) == 0 && length(google_monitoring_alert_policy.messaging_refusals) == 0
    error_message = "The message alerts are billable: explicit opt-in."
  }
  assert {
    condition     = alltrue([for line in ["commit_refused", "bad_commit", "rejoin", "reset"] : strcontains(google_logging_metric.messaging_group_repair.filter, "\"messaging_group_${line}\"")])
    error_message = "Every repair line counts."
  }
  assert {
    condition     = join(",", keys(google_logging_metric.messaging_group_repair.label_extractors)) == "event,reason" && join(",", keys(google_logging_metric.messaging_stale_epoch.label_extractors)) == "rpc" && join(",", keys(google_logging_metric.messaging_read_rate_limited.label_extractors)) == "rpc"
    error_message = "Labels are enums only: never a group, a person or a device."
  }
  assert {
    condition     = strcontains(google_logging_metric.messaging_read_rate_limited.filter, "jsonPayload.rate_limit=\"user\"") && strcontains(google_logging_metric.messaging_read_rate_limited.filter, "^/dzeroth[.]messaging[.]v1[.]MessagingService/(")
    error_message = "Only the caller's own limit on message reads counts."
  }
}

run "alerts" {
  command = plan
  variables {
    enable_messaging_alerts = true
  }
  assert {
    condition     = length(google_monitoring_alert_policy.messaging_group_repair[0].conditions) == 4 && length(google_monitoring_alert_policy.messaging_refusals[0].conditions) == 2
    error_message = "Six conditions, as the cost note says."
  }
  assert {
    condition     = google_monitoring_alert_policy.messaging_group_repair[0].conditions[0].condition_threshold[0].threshold_value == 0 && strcontains(google_monitoring_alert_policy.messaging_group_repair[0].conditions[0].condition_threshold[0].filter, "messaging_group_bad_commit")
    error_message = "One commit that cannot be applied stops a group: it opens an incident."
  }
  assert {
    condition     = strcontains(google_monitoring_alert_policy.messaging_group_repair[0].conditions[1].condition_threshold[0].filter, "metric.label.reason!=\"stale_epoch\"")
    error_message = "A lost race is not an invalid commit."
  }
}
