mock_provider "google" {}
variables {
  project_id     = "demo-billing-local"
  env            = "test"
  api_hostname   = "api.example.com"
  founder_emails = ["owner@example.com"]
}

run "dev_counts_and_never_alerts" {
  command = plan
  variables {
    enable_ops_alerts = false
  }
  assert {
    condition     = length(google_monitoring_alert_policy.billing_verification_unavailable) == 0
    error_message = "The Plus checks alert is one of the prod ops alerts."
  }
  assert {
    condition     = join(",", keys(google_logging_metric.billing_access_changed.label_extractors)) == "environment,to"
    error_message = "The count of started and ended subscriptions carries the tier and the environment, and nothing about the person."
  }
}

run "prod_alerts_on_unavailable_only" {
  command = plan
  variables {
    enable_ops_alerts = true
  }
  assert {
    condition     = length(google_monitoring_alert_policy.billing_verification_unavailable) == 1 && strcontains(google_monitoring_alert_policy.billing_verification_unavailable[0].conditions[0].condition_threshold[0].filter, "\"outcome\"=\"unavailable\"")
    error_message = "One alert, and a reused or verified answer never counts."
  }
  assert {
    condition     = google_monitoring_alert_policy.billing_verification_unavailable[0].conditions[0].condition_threshold[0].threshold_value == 10
    error_message = "More than 10 in 15 minutes."
  }
}
