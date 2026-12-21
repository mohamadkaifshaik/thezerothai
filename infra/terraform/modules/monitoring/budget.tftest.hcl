mock_provider "google" {}
variables {
  project_id     = "demo-budget-local"
  env            = "test"
  api_hostname   = "api.example.com"
  founder_emails = ["founder@example.com"]
}

run "no_budget_by_default" {
  command = plan
  assert {
    condition     = length(google_billing_budget.monthly) == 0
    error_message = "A budget needs an amount and a billing account."
  }
}

run "budget_with_amount_and_account" {
  command = plan
  variables {
    billing_account       = "000000-000000-000000"
    monthly_budget_amount = 20
  }
  assert {
    condition     = length(google_billing_budget.monthly) == 1 && google_billing_budget.monthly[0].amount[0].specified_amount[0].units == "20"
    error_message = "The monthly budget should be planned for 20 units."
  }
  assert {
    condition     = length(google_billing_budget.monthly[0].threshold_rules) == 4
    error_message = "The budget should warn at 5%, 25%, 100% and on a forecast overrun."
  }
}

run "write_and_delete_alerts_follow_ops_alerts" {
  command = plan
  variables {
    enable_ops_alerts = false
  }
  assert {
    condition     = length(google_monitoring_alert_policy.firestore_writes_near_quota) == 0 && length(google_monitoring_alert_policy.firestore_deletes_near_quota) == 0
    error_message = "The write and delete alerts are ops alerts."
  }
}
