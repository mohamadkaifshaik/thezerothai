mock_provider "google" {}
variables {
  project_id     = "demo-firestore-local"
  env            = "test"
  api_hostname   = "api.example.com"
  founder_emails = ["owner@example.com"]
}

run "off_by_default" {
  command = plan
  assert {
    condition     = length(google_monitoring_alert_policy.firestore_health) == 0
    error_message = "A billable alert is an explicit opt-in."
  }
}

run "on" {
  command = plan
  variables {
    enable_firestore_health_alert = true
  }
  assert {
    condition     = length(google_monitoring_alert_policy.firestore_health[0].conditions) == 2
    error_message = "Errors and latency."
  }
}
