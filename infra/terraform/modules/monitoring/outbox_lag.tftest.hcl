mock_provider "google" {}
variables {
  project_id     = "demo-outbox-local"
  env            = "test"
  api_hostname   = "api.example.com"
  founder_emails = []
}

run "disabled_by_default" {
  command = plan
  assert {
    condition     = length(google_logging_metric.outbox_lag) == 0 && length(google_monitoring_alert_policy.outbox_lag) == 0
    error_message = "Lag monitoring requires explicit opt-in."
  }
}

run "one_incident_after_three_ticks" {
  command = plan
  variables {
    enable_outbox_lag_alert = true
    outbox_tick_minutes     = 2
  }
  assert {
    condition     = strcontains(google_logging_metric.outbox_lag[0].filter, "oldest_due_seconds>240") && strcontains(google_logging_metric.outbox_lag[0].filter, "jsonPayload.outcome=\"partial\"") && strcontains(google_logging_metric.outbox_lag[0].filter, "jsonPayload.deferred>0")
    error_message = "Only overdue partial sweeps with deferred items count."
  }
  assert {
    condition     = google_monitoring_alert_policy.outbox_lag[0].conditions[0].condition_threshold[0].duration == "240s" && google_monitoring_alert_policy.outbox_lag[0].conditions[0].condition_threshold[0].aggregations[0].alignment_period == "120s" && google_monitoring_alert_policy.outbox_lag[0].conditions[0].condition_threshold[0].evaluation_missing_data == "EVALUATION_MISSING_DATA_INACTIVE"
    error_message = "Require a positive window for two more ticks and recover on silence."
  }
}
