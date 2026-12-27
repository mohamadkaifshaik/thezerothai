mock_provider "google" {}
variables {
  project_id     = "demo-reliability-local"
  env            = "test"
  api_hostname   = "api.example.com"
  founder_emails = ["owner@example.com"]
}

run "off_by_default" {
  command = plan
  assert {
    condition     = length(google_monitoring_alert_policy.api_slow) + length(google_monitoring_alert_policy.run_saturated) + length(google_monitoring_alert_policy.background_work) + length(google_monitoring_alert_policy.app_check_failures) + length(google_monitoring_alert_policy.slo_burn) + length(google_monitoring_alert_policy.web_uptime_failing) + length(google_monitoring_slo.api_availability) == 0
    error_message = "The reliability alerts are billable from 2027-09-01: explicit opt-in."
  }
}

run "alerts" {
  command = apply
  variables {
    enable_reliability_alerts = true
    web_hostname              = "example.com"
    page_channel_ids          = ["projects/p/notificationChannels/1"]
  }
  assert {
    condition     = sum([for p in concat(google_monitoring_alert_policy.api_slow, google_monitoring_alert_policy.run_saturated, google_monitoring_alert_policy.background_work, google_monitoring_alert_policy.app_check_failures, google_monitoring_alert_policy.slo_burn, google_monitoring_alert_policy.web_uptime_failing) : length(p.conditions)]) == 13
    error_message = "Thirteen conditions, as the cost note says."
  }
  assert {
    condition     = alltrue([for p in [google_monitoring_alert_policy.slo_burn[0], google_monitoring_alert_policy.web_uptime_failing[0], google_monitoring_alert_policy.uptime_failing[0], google_monitoring_alert_policy.run_5xx_rate[0], google_monitoring_alert_policy.moderation_urgent_report[0]] : contains(p.notification_channels, "projects/p/notificationChannels/1")])
    error_message = "An outage, the error rate and an urgent report reach the paging channel."
  }
  assert {
    condition     = !contains(google_monitoring_alert_policy.api_slow[0].notification_channels, "projects/p/notificationChannels/1")
    error_message = "A slow API does not page."
  }
}

run "a_channel_must_be_a_channel" {
  command = plan
  variables {
    page_channel_ids = ["+919999999999"]
  }
  expect_failures = [var.page_channel_ids]
}
