// One dashboard (5 charts from free-tier-budget §5), one uptime check, and a
// small handful of alert policies. Free at Stage 0 volumes, with approved exceptions: the auth-admin log-based metric +
// alert policy (~$0.40/month), and the prod ops alerts for dead-lettered messages, failing Scheduler jobs and the
// daily-maintenance heartbeat (founder-approved 2026-11-04), the media-screen saturation alert (KK, 2026-12-10), and the
// creator insights staging budget alert (KK, 2026-12-12, prod), and the Firestore writes and deletes alerts (KK, 2026-12-20, audit
// Milestone 1). The monthly spend budget (section 3c) is free. Pending the owner's cost approval: the session-revoke failure
// alert (prod) and the E2EE epoch order fallback alert (dev and prod), sections 10 and 11, and the two message alerts (prod),
// section 20. Each billable resource carries a cost-approved marker.

resource "google_monitoring_notification_channel" "email" {
  for_each = toset(var.founder_emails)

  project      = var.project_id
  type         = "email"
  display_name = "Founder alert: ${each.value}"

  labels = {
    email_address = each.value
  }
}

locals {
  # Each chart: title, metric type, aligner, alignment period (seconds as a string+"s").
  charts = [
    {
      title   = "Firestore reads/day"
      metric  = "firestore.googleapis.com/document/read_count"
      aligner = "ALIGN_SUM"
      period  = "86400s"
    },
    {
      title   = "Firestore writes/day"
      metric  = "firestore.googleapis.com/document/write_count"
      aligner = "ALIGN_SUM"
      period  = "86400s"
    },
    {
      title   = "Cloud Run requests (rate)"
      metric  = "run.googleapis.com/request_count"
      aligner = "ALIGN_RATE"
      period  = "60s"
    },
    {
      title   = "Cloud Run instance count"
      metric  = "run.googleapis.com/container/instance_count"
      aligner = "ALIGN_MEAN"
      period  = "60s"
    },
    {
      title   = "Cloud Run request latency p95 by revision (ms)"
      metric  = "run.googleapis.com/request_latencies"
      aligner = "ALIGN_PERCENTILE_95"
      period  = "60s"
    },
    {
      title   = "Cloud Run request latency p99 by revision (ms)"
      metric  = "run.googleapis.com/request_latencies"
      aligner = "ALIGN_PERCENTILE_99"
      period  = "60s"
    },
  ]

  # The Monitoring API drops position fields equal to 0 and adds targetAxis = "Y1" on read-back. Mirror that
  # normalized form here (omit zero xPos/yPos, set targetAxis) so provider upgrades do not leave a perpetual plan diff.
  chart_tiles = [
    for i, c in local.charts : merge({
      width  = 6
      height = 4
      widget = {
        title = c.title
        xyChart = {
          dataSets = [{
            timeSeriesQuery = {
              timeSeriesFilter = {
                filter = "metric.type=\"${c.metric}\" resource.type=\"${startswith(c.metric, "run.googleapis.com/") ? "cloud_run_revision" : "firestore_instance"}\""
                aggregation = {
                  alignmentPeriod  = c.period
                  perSeriesAligner = c.aligner
                }
              }
            }
            plotType   = "LINE"
            targetAxis = "Y1"
          }]
        }
      }
      },
      (i % 2) * 6 == 0 ? {} : { xPos = (i % 2) * 6 },
      floor(i / 2) * 4 == 0 ? {} : { yPos = floor(i / 2) * 4 },
    )
  ]

  egress_tile = {
    width  = 12
    height = 4
    yPos   = 12
    widget = {
      title = "GCS egress (network sent bytes, media bucket)"
      xyChart = {
        dataSets = [{
          timeSeriesQuery = {
            timeSeriesFilter = {
              filter = "metric.type=\"storage.googleapis.com/network/sent_bytes_count\" resource.type=\"gcs_bucket\""
              aggregation = {
                alignmentPeriod  = "3600s"
                perSeriesAligner = "ALIGN_SUM"
              }
            }
          }
          plotType   = "LINE"
          targetAxis = "Y1"
        }]
      }
    }
  }

  # Messages that exhausted retries, per subscription (dead-lettered). Any non-zero bar needs a look;
  # the daily-maintenance backstop re-publishes stuck jobs.
  dlq_tile = {
    width  = 12
    height = 4
    yPos   = 16
    widget = {
      title = "Pub/Sub DLQ: dead-lettered messages"
      xyChart = {
        dataSets = [{
          timeSeriesQuery = {
            timeSeriesFilter = {
              filter = "metric.type=\"pubsub.googleapis.com/subscription/dead_letter_message_count\" resource.type=\"pubsub_subscription\""
              aggregation = {
                alignmentPeriod  = "3600s"
                perSeriesAligner = "ALIGN_SUM"
              }
            }
          }
          plotType   = "LINE"
          targetAxis = "Y1"
        }]
      }
    }
  }
}

resource "google_monitoring_dashboard" "free_tier" {
  project = var.project_id

  dashboard_json = jsonencode({
    displayName = "Cost & usage (${var.env})"
    mosaicLayout = {
      columns = 12
      tiles   = concat(local.chart_tiles, [local.egress_tile, local.dlq_tile])
    }
  })
}

// ---------------------------------------------------------------------------
// Uptime check on /health (run.app reserves paths ending in "z", e.g. /healthz, at the Google front end)
// ---------------------------------------------------------------------------
resource "google_monitoring_uptime_check_config" "healthz" {
  project      = var.project_id
  display_name = "api /health (${var.env})"
  timeout      = "10s"
  period       = "300s"

  http_check {
    path         = "/health"
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = var.api_hostname
    }
  }
}

// ---------------------------------------------------------------------------
// Alert policies — kept to a small handful.
// ---------------------------------------------------------------------------

// The three ops alert policies became conditional (R4, founder decision 2026-10-10: prod only). These keep the
// existing prod state addresses so the change is a no-op there.
moved {
  from = google_monitoring_alert_policy.uptime_failing
  to   = google_monitoring_alert_policy.uptime_failing[0]
}

moved {
  from = google_monitoring_alert_policy.run_5xx_rate
  to   = google_monitoring_alert_policy.run_5xx_rate[0]
}

moved {
  from = google_monitoring_alert_policy.firestore_reads_near_quota
  to   = google_monitoring_alert_policy.firestore_reads_near_quota[0]
}

// 1. Uptime check fails for 5 minutes.
resource "google_monitoring_alert_policy" "uptime_failing" {
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "api /health uptime check failing (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "failing from more than one place"
    condition_threshold {
      filter          = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" resource.type=\"uptime_url\" metric.label.\"check_id\"=\"${google_monitoring_uptime_check_config.healthz.uptime_check_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 1
      duration        = "300s"

      # Count the places that fail: one of Google's checkers losing its own network used to open an incident.
      aggregations {
        alignment_period     = "1200s" # each place's newest answer
        per_series_aligner   = "ALIGN_NEXT_OLDER"
        cross_series_reducer = "REDUCE_COUNT_FALSE"
        group_by_fields      = ["resource.label.host"]
      }
    }
  }

  notification_channels = local.page_channels

  alert_strategy {
    auto_close = "1800s"
  }
}

// 2. Cloud Run 5xx count: a plain number of failures in 10 minutes, summed across revisions, not a percentage. A rate
// threshold needs steady traffic: at launch volumes a full outage never reached 0.05 failures/s. A ratio is no better
// here, because one failed request out of two is 50%. Raise run_5xx_per_10min as traffic grows.
resource "google_monitoring_alert_policy" "run_5xx_rate" {
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Cloud Run 5xx > ${var.run_5xx_per_10min} in 10 min (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "5xx responses, 10 min sum, per service"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/request_count\" resource.type=\"cloud_run_revision\" metric.label.\"response_code_class\"=\"5xx\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.run_5xx_per_10min
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["resource.label.service_name"]
      }
    }
  }

  notification_channels = local.page_channels

  alert_strategy {
    auto_close = "1800s"
  }
}

// 2b. media-screen turning work away: Cloud Run answers 429 when every instance (max 3, one clip each) is busy, and the
// app then sees MEDIA_NOT_READY and retries. A few are normal at a burst; a steady stream means the cap is too low.
// Its 5xx are already in alert 2, which counts every service in the project.
resource "google_monitoring_alert_policy" "media_screen_saturated" { # cost-approved: KK 2026-12-10 (media-screen plan)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "media-screen 429 > ${var.media_screen_429_per_10min} in 10 min (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "429 responses, 10 min sum, media-screen"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/request_count\" resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=\"media-screen\" metric.label.\"response_code\"=\"429\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.media_screen_429_per_10min
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  alert_strategy {
    auto_close = "1800s"
  }
}

// 3. Firestore reads > 40k in a day — 80% of the 50k/day free quota, early
// cost warning.
// The threshold is a variable (250k/day in credit mode, back to 40k on 2026-12-22). The display name is
// unchanged at the default so Stage 0 plans show no diff.
resource "google_monitoring_alert_policy" "firestore_reads_near_quota" {
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = var.firestore_reads_alert_per_day == 40000 ? "Firestore reads > 40k/day, 80% of free quota (${var.env})" : "Firestore reads > ${var.firestore_reads_alert_per_day}/day (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "Firestore document reads, daily sum"
    condition_threshold {
      filter          = "metric.type=\"firestore.googleapis.com/document/read_count\" resource.type=\"firestore_instance\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.firestore_reads_alert_per_day
      duration        = "0s"

      aggregations {
        alignment_period   = "86400s"
        per_series_aligner = "ALIGN_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  alert_strategy {
    auto_close = "86400s"
  }
}

// 3b. Firestore writes and deletes > 16k in a day: 80% of each free 20k/day quota, the tighter quotas (audit M10).
resource "google_monitoring_alert_policy" "firestore_writes_near_quota" { # cost-approved: KK 2026-12-20 (audit Milestone 1, task 1.2)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Firestore writes > ${var.firestore_writes_alert_per_day}/day (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "Firestore document writes, daily sum"
    condition_threshold {
      filter          = "metric.type=\"firestore.googleapis.com/document/write_count\" resource.type=\"firestore_instance\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.firestore_writes_alert_per_day
      duration        = "0s"

      aggregations {
        alignment_period   = "86400s"
        per_series_aligner = "ALIGN_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  alert_strategy {
    auto_close = "86400s"
  }
}

resource "google_monitoring_alert_policy" "firestore_deletes_near_quota" { # cost-approved: KK 2026-12-20 (audit Milestone 1, task 1.2)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Firestore deletes > ${var.firestore_deletes_alert_per_day}/day (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "Firestore document deletes, daily sum"
    condition_threshold {
      filter          = "metric.type=\"firestore.googleapis.com/document/delete_count\" resource.type=\"firestore_instance\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.firestore_deletes_alert_per_day
      duration        = "0s"

      aggregations {
        alignment_period   = "86400s"
        per_series_aligner = "ALIGN_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  alert_strategy {
    auto_close = "86400s"
  }
}

// 3c. Monthly spend budget (audit H2): the only alert on money itself. Free. It emails the founder channels (and the billing
// account's admins) at 5%, 25% and 100% of monthly_budget_amount, and when the month is forecast to pass it. It only warns:
// nothing is stopped. Applying it needs billing.budgets.create on the billing account (Billing Account Costs Manager).
data "google_project" "budget" {
  count      = var.monthly_budget_amount > 0 && var.billing_account != "" ? 1 : 0
  project_id = var.project_id
}

resource "google_billing_budget" "monthly" {
  count           = var.monthly_budget_amount > 0 && var.billing_account != "" ? 1 : 0
  billing_account = var.billing_account
  display_name    = "dzeroth ${var.env} monthly spend"

  budget_filter {
    projects        = ["projects/${data.google_project.budget[0].number}"]
    calendar_period = "MONTH"
  }

  amount {
    specified_amount {
      currency_code = var.monthly_budget_currency
      units         = tostring(var.monthly_budget_amount)
    }
  }

  threshold_rules {
    threshold_percent = 0.05
  }
  threshold_rules {
    threshold_percent = 0.25
  }
  threshold_rules {
    threshold_percent = 1.0
  }
  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }

  all_updates_rule {
    monitoring_notification_channels = [for c in google_monitoring_notification_channel.email : c.id]
    disable_default_iam_recipients   = false
  }
}

// 4. Control C4: unexpected Firebase Auth mutation volume. The runtime SA holds a custom role that can
// disable/delete ANY Auth user (IAM cannot scope it to one uid); code controls C1-C3 limit it to the caller's own
// uid, and this alert detects misuse after the fact. Expected ~9 deletions/month; the metric counts successful deletes (op=delete, outcome=ok: one per deletion) plus ERROR refusals. The read-only `get` op (export, M2 sign-up check) never matches.
// Since H1 (security review L3) it also counts session revokes: op=revoke_sessions with outcome=ok (one per REMOTE device
// removal that cut sessions; RevokeRefreshTokens on the caller's own uid) and outcome=capped (WARN, a revoke skipped by the
// per-uid daily cap KEYS_SESSION_REVOKES_PER_DAY). A revoke that fails (outcome=error) has its own alert below
// (keys_session_revoke_failed). not_found never matches. See auth_admin_alert_per_hour for why the threshold moved.
// Response: remove the accountLifecycleAuth binding (stops every Auth delete and revoke; deletion jobs then fail and retry
// until it is restored, while new deletion requests are still accepted), investigate. FEATURE_ACCOUNT_LIFECYCLE=off pauses
// exports only: DeleteAccount is never flag-gated.
// Cost: the only recurring charge of account lifecycle, ~$0.40/month TOTAL, prod only (var.enable_auth_admin_alert; dev has no
// alert and relies on log inspection). The label-free log-based counter is inside the free metric ingestion
// allotment, so it stays in both envs at $0. Founder-approved 2026-10-07, prod-only 2026-10-08.
resource "google_logging_metric" "auth_admin_mutations" { # cost-approved: ADR-0011
  project     = var.project_id
  name        = "auth_admin_mutations"
  description = "Successful Firebase Auth delete calls (one per deletion), session revokes (revoke_sessions ok, plus capped by the daily cap) and C1 refusals (ERROR auth_admin_refused) made by the api (ADR-0011 C3/C1, H1)."
  filter      = "resource.type=\"cloud_run_revision\" AND ((jsonPayload.auth_admin_op=\"delete\" AND jsonPayload.outcome=\"ok\") OR (jsonPayload.auth_admin_op=\"revoke_sessions\" AND (jsonPayload.outcome=\"ok\" OR jsonPayload.outcome=\"capped\")) OR (severity=ERROR AND jsonPayload.outcome=\"refused\"))"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_monitoring_alert_policy" "auth_admin_mutations" { # cost-approved: ADR-0011
  count        = var.enable_auth_admin_alert ? 1 : 0
  project      = var.project_id
  display_name = "Firebase Auth mutations > ${var.auth_admin_alert_per_hour}/hour (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "auth_admin_mutations, 1 h sum"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.auth_admin_mutations.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.auth_admin_alert_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Unexpected volume of Firebase Auth disable/delete/revoke calls (ADR-0011 C4, H1). Logs Explorer: jsonPayload.auth_admin_op:* shows op, outcome and uid_hash; many revoke_sessions lines or any outcome=\"capped\" point at device-removal abuse or a client retry loop, many deletes at account lifecycle. Remove the accountLifecycleAuth IAM binding on the api runtime SA (stops every Auth delete and revoke; deletion jobs retry until it is restored, and new deletion requests are still accepted), then investigate. FEATURE_ACCOUNT_LIFECYCLE=off pauses exports only: account deletion is never flag-gated. (account lifecycle)."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 5. Request-flood detector. Cloud Run bills every request that reaches the container, even
// ones our limiters answer with 429, and requests are not capped by max-instances: a 1,000 req/s flood is about
// INR 3,283/day. This metric lags by minutes. Default 50,000 requests/hour is about
// 14 req/s, 10x the 3k-DAU average. Alerting is not charged before 2027-09-01 (pricing page, 2026-10-23).
// Off by default (var.enable_request_flood_alert); prod turns it on.
resource "google_monitoring_alert_policy" "request_flood" {
  count        = var.enable_request_flood_alert ? 1 : 0
  project      = var.project_id
  display_name = "api requests > ${var.request_flood_per_hour}/hour, flood or abuse (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "Cloud Run request count, 1 h sum, all revisions"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/request_count\" resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=\"api\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.request_flood_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Request volume above the flood threshold. Requests are billed even when answered 429, Fastest cost stop: remove the allUsers run.invoker binding on the api service (IAM-denied requests are not billed; lever L2). Then investigate the abuse or cost spike. Restore the invoker afterwards."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 6. Dead-lettered Pub/Sub messages: a delivery that used up its retries. Most of these are account deletions, exports and
// post-delete cleanup, so a silent DLQ is a privacy problem as well as a bug. The metric covers every push subscription.
resource "google_monitoring_alert_policy" "dead_lettered_messages" { # cost-approved: founder 2026-11-04 (prod ops alerts)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Pub/Sub messages dead-lettered (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "dead_letter_message_count, per subscription"
    condition_threshold {
      filter          = "metric.type=\"pubsub.googleapis.com/subscription/dead_letter_message_count\" resource.type=\"pubsub_subscription\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["resource.label.subscription_id"]
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "A message used up its delivery attempts and went to the `<topic>-dlq` topic, which keeps it for 7 days. Find the cause in Error Reporting. To replay, create a subscription on that topic and seek it back. The daily-maintenance backstop republishes stuck account jobs."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 7. Cloud Scheduler attempts that failed. The docs name the AttemptFinished entry and show debugInfo on failures, but state
// no severity for it, so the filter accepts either signal. Free log-based metric, like auth_admin_mutations above.
resource "google_logging_metric" "scheduler_failed_attempts" { # cost-approved: founder 2026-11-04 (prod ops alerts)
  project     = var.project_id
  name        = "scheduler_failed_attempts"
  description = "Cloud Scheduler attempts that did not get a success answer from the api."
  filter      = "resource.type=\"cloud_scheduler_job\" AND jsonPayload.\"@type\"=\"type.googleapis.com/google.cloud.scheduler.logging.AttemptFinished\" AND (severity>=ERROR OR jsonPayload.debugInfo:*)"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

// Per job: 4 attempts per run (retry_count = 3), so more than 3 failures in an hour means a run used up its retries, or
// an often-run job keeps failing; one attempt that a retry recovered stays quiet. This sees only attempts that were made and
// failed. It does not see a job that never fired, or a step that failed while the route still answered 2xx.
resource "google_monitoring_alert_policy" "scheduler_failed_attempts" { # cost-approved: founder 2026-11-04 (prod ops alerts)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Cloud Scheduler job failing (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "scheduler_failed_attempts, 1 h sum"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.scheduler_failed_attempts.name}\" resource.type=\"cloud_scheduler_job\""
      comparison      = "COMPARISON_GT"
      threshold_value = 3
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["resource.label.job_id"]
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "A Cloud Scheduler job is failing: the incident names it. daily-maintenance is the account-deletion backstop, so treat it first. Logs Explorer: resource.type=\"cloud_scheduler_job\", then the api's Error Reporting entries for the cron route."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 8. The daily-maintenance heartbeat: its success line proves the path end to end (Scheduler, OIDC, Cloud Run, Firestore
// reads), whatever the feature flags say and with no user traffic. /health proves none of that, and section 7 cannot see a
// job that never fired. The line is written by the backstop step, so the later steps of the route are not covered. The
// api writes it from CronHandler; a test there pins it. Free log-based metric, like the ones above.
resource "google_logging_metric" "daily_maintenance_success" { # cost-approved: founder 2026-11-04 (prod ops alerts)
  project     = var.project_id
  name        = "daily_maintenance_success"
  description = "Runs of the account-deletion backstop in daily-maintenance that finished without error."
  filter      = "resource.type=\"cloud_run_revision\" AND jsonPayload.account_job=\"backstop\" AND jsonPayload.outcome=\"ok\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

// A threshold condition, not metric absence: absence can look back 1 day at most (alignment plus duration), which leaves a
// daily job no slack, while a threshold condition goes to 25 hours (Monitoring quotas). The window is 24 h 50 m: alignment
// plus duration must stay within 25 h and leave room for ingestion delay. evaluation_missing_data needs a duration of at
// least 60 s, or it is ignored. Not yet seen firing, and it exists only where enable_ops_alerts is on (prod): after the
// first apply, watch the first missed run, or pause the job for a day, and confirm it opens. A new log metric has no
// history, so the first hours after the apply may open it once before the first run lands.
resource "google_monitoring_alert_policy" "daily_maintenance_missing" { # cost-approved: founder 2026-11-04 (prod ops alerts)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "daily-maintenance backstop has not succeeded in 25 hours (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "daily_maintenance_success, 24 h 50 m sum"
    condition_threshold {
      filter                  = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.daily_maintenance_success.name}\" resource.type=\"cloud_run_revision\""
      comparison              = "COMPARISON_LT"
      threshold_value         = 1
      duration                = "60s"
      evaluation_missing_data = "EVALUATION_MISSING_DATA_ACTIVE"

      aggregations {
        alignment_period     = "89400s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "No successful daily-maintenance backstop run in about 25 hours. It is the account-deletion backstop. Check the Cloud Scheduler job first, then the api's Error Reporting entries for cron/daily-maintenance, then Firestore. There is one data point a day, so a lost log-metric point can open this falsely: if the job shows a good run, it closes after the next one."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 9. Outbox items that used up their retries. The api writes one ERROR `outbox_item_stuck` line per item that crossed the
// attempt threshold (kind, uid_hash, scrubbed cause); the logger renames slog's msg key to `message`. The metric is labelled
// by kind only: uid_hash and cause are never labels (cardinality, and they stay out of metric data). Free log-based
// metric, like the ones above; the alert is part of the prod ops alerts (enable_ops_alerts), so dev has the metric only.
resource "google_logging_metric" "outbox_item_stuck" { # cost-approved: founder 2026-11-09 (outbox stuck alert)
  project     = var.project_id
  name        = "outbox_item_stuck"
  description = "Outbox items that exhausted their retries (ERROR outbox_item_stuck from the api), by kind."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND severity>=ERROR AND jsonPayload.message=\"outbox_item_stuck\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "kind"
      value_type  = "STRING"
      description = "Outbox item kind (e.g. post_delete)."
    }
  }

  label_extractors = {
    "kind" = "EXTRACT(jsonPayload.kind)"
  }
}

// Any occurrence opens an incident: a stuck item is a durable job (e.g. post-delete cleanup) that is not completing. The
// log line is written once per item, so a count above 0 in 10 minutes is a new stuck item; the incident auto-closes after
// an hour without one. Grouped by kind so each kind gets its own incident.
resource "google_monitoring_alert_policy" "outbox_item_stuck" { # cost-approved: founder 2026-11-09 (outbox stuck alert)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Outbox item stuck after retries (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "outbox_item_stuck, 10 min sum, per kind"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.outbox_item_stuck.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.kind"]
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "An outbox item used up its retries and is stuck; the incident names its kind. Logs Explorer: resource.type=\"cloud_run_revision\" jsonPayload.message=\"outbox_item_stuck\" shows kind, uid_hash and the scrubbed cause, and the api's Error Reporting has a matching entry (outbox sweep). Find and fix the cause in the logged cause field, then check the item is processed or replay it. A privacy-relevant kind such as post_delete cleanup should not be left stuck."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 10. Session revokes that keep failing (H1). A REMOTE device removal revokes the account's Firebase refresh tokens after
// the session cut; when the revoke (stage=revoke) or its note on the removal mark (stage=mark) fails after the one inline
// retry, keys writes one WARN `keys_session_revoke_failed` line (uid_hash, fixed stage, gRPC code; never the error text)
// and answers a retryable UNAVAILABLE before the sweep. The removal stays pending and the lost device's refresh token is
// not revoked until a retry succeeds. The logger renames slog's msg key to `message` (pkg/platform/logger, replaceAttr),
// as in outbox_item_stuck. Label-free counter, free like the metrics above; it exists in both envs.
resource "google_logging_metric" "keys_session_revoke_failed" { # cost-approved: founder 2026-11-28 (PR #1139) (free log-based metric)
  project     = var.project_id
  name        = "keys_session_revoke_failed"
  description = "REMOTE device removals whose Firebase refresh-token revoke or revokeDone note failed after the inline retry (WARN keys_session_revoke_failed from the api, H1)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"keys_session_revoke_failed\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

// More than 3 in an hour: one failed removal is retried by the client, so a single Auth blip writes one or two lines and
// stays quiet; a steady stream means Auth or the accountLifecycleAuth binding is broken for everyone. Prod only, with the
// C4 alert (enable_auth_admin_alert); dev keeps the metric for Logs Explorer and the metric explorer.
resource "google_monitoring_alert_policy" "keys_session_revoke_failed" { # cost-approved: founder 2026-11-28 (PR #1139) (~$0.20/month, prod only)
  count        = var.enable_auth_admin_alert ? 1 : 0
  project      = var.project_id
  display_name = "Session revoke failures (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "keys_session_revoke_failed, 1 h sum > 3"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.keys_session_revoke_failed.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 3
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "REMOTE device removals cannot revoke Firebase refresh tokens (H1): the lost device can keep minting ID tokens until a retry succeeds. Logs Explorer: resource.type=\"cloud_run_revision\" jsonPayload.message=\"keys_session_revoke_failed\" shows uid_hash, stage (revoke or mark) and grpc_code. stage=revoke: check the accountLifecycleAuth binding on the api runtime SA and Firebase Auth status. stage=mark: check Firestore. The removals stay pending and the client retries."
  }

  alert_strategy {
    auto_close = "1800s"
  }
}

// 10b. Session revokes skipped by the daily revoke cap (KEYS_SESSION_REVOKES_PER_DAY, per (uid, cut) and per uid). The
// removal and its cut still succeed, but Firebase refresh tokens issued before the cut stay valid and nothing replays the
// revoke later, so every capped line is worth a look (security review of the revoke cap: threshold 1). Keys writes one
// WARN line per capped removal: message keys_session_revoke_capped, uid_hash, cap=cut|uid. Prod only, with C4.
resource "google_logging_metric" "keys_session_revoke_capped" { # cost-approved: founder 2026-11-28 (PR #1139) (free log-based metric)
  project     = var.project_id
  name        = "keys_session_revoke_capped"
  description = "REMOTE device removals whose Firebase refresh-token revoke was skipped by the daily revoke cap (WARN keys_session_revoke_capped from the api)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"keys_session_revoke_capped\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_monitoring_alert_policy" "keys_session_revoke_capped" { # cost-approved: founder 2026-11-28 (PR #1139) (~$0.20/month, prod only)
  count        = var.enable_auth_admin_alert ? 1 : 0
  project      = var.project_id
  display_name = "Session revoke skipped by the cap (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "keys_session_revoke_capped, 1 h sum > 0"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.keys_session_revoke_capped.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "A REMOTE device removal skipped the Firebase refresh-token revoke because of the daily revoke cap: refresh tokens issued before the cut are still valid at Firebase (the cut still refuses them at our API, but they can reach Identity Toolkit, e.g. to link a sign-in method). Logs Explorer: jsonPayload.message=\"keys_session_revoke_capped\" shows uid_hash and cap (cut or uid). Check for abuse (many removals of unknown devices) and revoke that account's sessions manually."
  }

  alert_strategy {
    auto_close = "1800s"
  }
}

// 11. The ordered epoch listing fell back (E2EE receive walks). ListEpochMessages orders by (mlsKey ASC, createdAt ASC),
// which needs a composite index. When Firestore answers FAILED_PRECONDITION (index missing or not READY), messaging fails
// closed with an empty page and writes one ERROR `messaging_epoch_order_fallback` line per request (epoch_order_fallback=true,
// conversation hash, kind; no uid). The request line also carries epoch_order_fallback=true, so the filter matches the
// message, not the field, to count each request once. Any line means the index is not serving: E2EE DM receivers see no
// new messages. The 5a ledger asks for this alert in dev and prod before any prod E2EE_DM change. Free label-free metric.
resource "google_logging_metric" "epoch_order_fallback" { # cost-approved: founder 2026-11-28 (PR #1139) (free log-based metric)
  project     = var.project_id
  name        = "epoch_order_fallback"
  description = "ListEpochMessages requests that fell back because the messages (mlsKey, createdAt) index is missing or not READY (ERROR messaging_epoch_order_fallback from the api)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND severity>=ERROR AND jsonPayload.message=\"messaging_epoch_order_fallback\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

// Any occurrence in a rolling hour opens it (sum > 0). The window is a sliding one, so the incident opens within minutes
// of the first line; the hour only keeps it open while fallbacks continue. Dev and prod (enable_epoch_order_fallback_alert):
// dev is where a new index lands first, and a dev index that never became READY is the regression this catches.
resource "google_monitoring_alert_policy" "epoch_order_fallback" { # cost-approved: founder 2026-11-28 (PR #1139) (~$0.20/month per env, dev and prod)
  count        = var.enable_epoch_order_fallback_alert ? 1 : 0
  project      = var.project_id
  display_name = "E2EE epoch order index fallback (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "epoch_order_fallback, 1 h sum > 0"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.epoch_order_fallback.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "ListEpochMessages fell back: the Firestore composite index on messages (mlsKey ASC, createdAt ASC) is missing or not READY, so E2EE DM receivers get empty pages. Check the index in the Firestore console (or gcloud firestore indexes composite list) and deploy firebase/firestore.indexes.json if it is absent. Logs Explorer: resource.type=\"cloud_run_revision\" jsonPayload.message=\"messaging_epoch_order_fallback\" shows the conversation hash and kind. It closes an hour after the last fallback."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 10. The daily rankings rollup heartbeat. The api writes one `rankings_rollup_success` line per finished rollup
// (rankings/rollup.go); the rollup rides the hourly trends-refresh tick and runs once per day from 02:30 IST, retrying on
// the next tick when a run fails or does not fit. The metric is free; the alert is behind enable_rankings_rollup_alert
// (default off), which an env turns on together with FEATURE_RANKINGS. Same 24 h 50 m threshold shape as section 8.
resource "google_logging_metric" "rankings_rollup_success" {
  project     = var.project_id
  name        = "rankings_rollup_success"
  description = "Daily rankings rollups that finished without error."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"rankings_rollup_success\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_monitoring_alert_policy" "rankings_rollup_missing" {
  count        = var.enable_rankings_rollup_alert ? 1 : 0
  project      = var.project_id
  display_name = "Rankings rollup has not succeeded in 25 hours (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "rankings_rollup_success, 24 h 50 m sum"
    condition_threshold {
      filter                  = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.rankings_rollup_success.name}\" resource.type=\"cloud_run_revision\""
      comparison              = "COMPARISON_LT"
      threshold_value         = 1
      duration                = "60s"
      evaluation_missing_data = "EVALUATION_MISSING_DATA_ACTIVE"

      aggregations {
        alignment_period     = "89400s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "No successful rankings rollup in about 25 hours, so the City, State and Country boards are stale. The rollup rides the hourly trends-refresh tick: check that Scheduler job first, then Logs Explorer for jsonPayload.message=\"rankings_rollup_step\" (outcome failed or skipped_deadline). A run can be forced with POST /internal/cron/rankings-rollup. It closes after the next successful run."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// F2 creator insights staging cost (identity/daily_stats.go, stage report). dailyStats is written for every author once
// FEATURE_CREATOR_INSIGHTS leaves off, not only for the authors who can see insights, so they have history when they get
// it. Each api instance logs creator_insights_stats_staged once per 1000 dailyStats writes of an audience (enabled or
// not_enabled): this metric x 1000 estimates staging attempts. The metric is free. The budget alert below is
// on in prod (enable_creator_insights_staging_alert); the go/no-go numbers for the global rollout are in
// docs/runbooks/creator-insights-rollout.md.
resource "google_logging_metric" "creator_insights_stats_staged" {
  project     = var.project_id
  name        = "creator_insights_stats_staged"
  description = "Estimated staging volume by audience. One event per 1000 attempted dailyStats writes per process."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"creator_insights_stats_staged\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "audience"
      value_type  = "STRING"
      description = "enabled (the author can see insights) or not_enabled."
    }
  }

  label_extractors = {
    "audience" = "EXTRACT(jsonPayload.audience)"
  }
}

// F2 creator insights staging budget (P1-5). Fires when the api staged more than creator_insights_staged_per_day x 1000
// dailyStats staging attempts in a day across both audiences, subject to rounding and retries. ~$0.20/month (one
// condition), prod only: enable_creator_insights_staging_alert defaults to false and prod turns it on.
resource "google_monitoring_alert_policy" "creator_insights_stats_staged_budget" { # cost-approved: KK 2026-12-12 (creator insights staging budget)
  count        = var.enable_creator_insights_staging_alert ? 1 : 0
  project      = var.project_id
  display_name = "Creator insights staging estimate > ${var.creator_insights_staged_per_day}k writes/day (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "Estimated staging batches, 24 h sum > ${var.creator_insights_staged_per_day}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.creator_insights_stats_staged.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.creator_insights_staged_per_day
      duration        = "0s"

      aggregations {
        alignment_period     = "86400s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "The dailyStats staging estimate crossed the review threshold. Each event counts 1000 attempts per process and audience. Retries can inflate it and restarts can lose partial counts. Hold expansion and reconcile with committed operations and Firestore write_count using docs/runbooks/creator-insights-rollout.md before changing the flag."
  }

  alert_strategy {
    auto_close = "86400s"
  }
}

// 14. Reports that need a moderator now (Posts audit P1-4). ReportContent writes one INFO `moderation_report_opened`
// line per report it creates or reopens: priority=urgent for an urgent reason (self-harm, illegal, violence, credible
// threat; moderation.UrgentReasons) from an account at least a week old and for CHILD_SAFETY from anyone, high for an
// urgent reason from a newer account, normal otherwise; enums only, no ids. Free log-based metric in every env; the alert is
// part of the prod ops alerts (enable_ops_alerts).
resource "google_logging_metric" "moderation_report_opened" {
  project     = var.project_id
  name        = "moderation_report_opened"
  description = "Reports created or reopened by ReportContent, by priority (urgent or normal)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"moderation_report_opened\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "priority"
      value_type  = "STRING"
      description = "urgent, high or normal (see moderation.reportPriority)."
    }
  }

  label_extractors = {
    "priority" = "EXTRACT(jsonPayload.priority)"
  }
}

// Every urgent report opens an incident, so a self-harm or illegal-content report does not wait for someone to run
// `opsctl reports list`. ~$0.20/month (one condition), prod only.
resource "google_monitoring_alert_policy" "moderation_urgent_report" {
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Urgent report waiting for a moderator (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "moderation_report_opened priority=urgent, 10 min sum"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.moderation_report_opened.name}\" resource.type=\"cloud_run_revision\" metric.label.priority=\"urgent\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = local.page_channels

  documentation {
    mime_type = "text/markdown"
    content   = "An urgent report was opened (child safety, self-harm, a credible threat, illegal content or violence). Open the moderator console (Settings > Moderation, Urgent filter) or run `opsctl reports list --project <project>`: urgent cases are listed first. A child-safety case is under a preservation hold; follow docs/runbooks/moderation-staff-and-audit.md for evidence handling and any legal reporting duty. A self-harm report can mean a person is at risk, so look at it first."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 15. Post counters left too high after a delete (Posts audit P2-4). When a deleted post's parent reply count, quoted
// post's quote count or repost release fails after the delete commits, posts writes one WARN line
// (posts_reply_count_release_failed, posts_quote_count_release_failed, posts_repost_release_failed). Free log-based
// metric labelled by which line; the alert is part of the prod ops alerts.
resource "google_logging_metric" "posts_counter_release_failed" {
  project     = var.project_id
  name        = "posts_counter_release_failed"
  description = "Post counter releases that failed after a delete, by log line."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND severity>=WARNING AND jsonPayload.message=(\"posts_reply_count_release_failed\" OR \"posts_quote_count_release_failed\" OR \"posts_repost_release_failed\")"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "line"
      value_type  = "STRING"
      description = "The log line (which counter failed to release)."
    }
  }

  label_extractors = {
    "line" = "EXTRACT(jsonPayload.message)"
  }
}

// A failure leaves a visible count one too high until `opsctl recount-replies` / `recount-quotes` repairs it. One
// incident per hour with any failure; ~$0.20/month, prod only.
resource "google_monitoring_alert_policy" "posts_counter_release_failed" {
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Post counter release failed after a delete (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "posts_counter_release_failed, 1 h sum"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.posts_counter_release_failed.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.line"]
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "A deleted post's parent reply count, quoted post's quote count or a repost was not released, so a visible count is one too high. Logs Explorer: jsonPayload.message=\"posts_reply_count_release_failed\" (or the quote and repost lines) shows the redacted cause. Repair with `opsctl recount-replies --post <parent>` or `opsctl recount-quotes --post <quoted>` once the cause (usually Firestore contention or an outage) has passed."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 16. Moderation decisions: throughput, time to action and appeal outcomes. The admin service writes one INFO line per
// decision: moderation_case_resolved (action, case_severity, target, latency_s from the first report), moderation_enforcement_issued
// (kind), moderation_appeal_submitted (kind) and moderation_appeal_decided (kind, decision, latency_s from the appeal).
// Enums and durations only, never ids. Free log-based metrics in every env.
resource "google_logging_metric" "moderation_decisions" {
  project     = var.project_id
  name        = "moderation_decisions"
  description = "Moderation decisions by log line, severity, action, enforcement kind and appeal decision."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=(\"moderation_case_resolved\" OR \"moderation_enforcement_issued\" OR \"moderation_appeal_submitted\" OR \"moderation_appeal_decided\") AND NOT jsonPayload.replay=true"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "line"
      value_type  = "STRING"
      description = "The log line (which decision)."
    }
    labels {
      key         = "severity"
      value_type  = "STRING"
      description = "Case severity (resolved cases)."
    }
    labels {
      key         = "action"
      value_type  = "STRING"
      description = "DISMISS or TAKEDOWN (resolved cases)."
    }
    labels {
      key         = "kind"
      value_type  = "STRING"
      description = "Enforcement kind (enforcements and appeals)."
    }
    labels {
      key         = "decision"
      value_type  = "STRING"
      description = "UPHOLD or OVERTURN (decided appeals)."
    }
  }

  label_extractors = {
    "line"     = "EXTRACT(jsonPayload.message)"
    "severity" = "EXTRACT(jsonPayload.case_severity)"
    "action"   = "EXTRACT(jsonPayload.action)"
    "kind"     = "EXTRACT(jsonPayload.kind)"
    "decision" = "EXTRACT(jsonPayload.decision)"
  }
}

// Time from a case's first report to its resolution, by severity: the queue's latency SLO (p50/p95 on a dashboard,
// the alert below for urgent cases).
resource "google_logging_metric" "moderation_time_to_action" {
  project     = var.project_id
  name        = "moderation_time_to_action"
  description = "Seconds from a case's first report to its resolution, by severity."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"moderation_case_resolved\" AND NOT jsonPayload.replay=true"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "DISTRIBUTION"
    unit        = "s"

    labels {
      key         = "severity"
      value_type  = "STRING"
      description = "URGENT, HIGH or NORMAL."
    }
  }

  value_extractor = "EXTRACT(jsonPayload.latency_s)"
  label_extractors = {
    "severity" = "EXTRACT(jsonPayload.case_severity)"
  }

  // 60 s to ~12 days.
  bucket_options {
    exponential_buckets {
      num_finite_buckets = 20
      growth_factor      = 2
      scale              = 60
    }
  }
}

// Urgent cases resolved more than an hour after the first report: the on-call is not keeping up. One incident per day
// with a slow p95; ~$0.20/month, prod only.
resource "google_monitoring_alert_policy" "moderation_urgent_slow" {
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Urgent moderation cases take over an hour (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "moderation_time_to_action severity=URGENT, p95 over 1 day"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.moderation_time_to_action.name}\" resource.type=\"cloud_run_revision\" metric.label.severity=\"URGENT\""
      comparison      = "COMPARISON_GT"
      threshold_value = 3600
      duration        = "0s"

      aggregations {
        alignment_period     = "86400s"
        per_series_aligner   = "ALIGN_PERCENTILE_95"
        cross_series_reducer = "REDUCE_MAX"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Over the last day the 95th percentile of urgent cases took more than an hour from the first report to a decision. Check that the urgent-report alert reaches someone, that enough staff hold a moderator role (`opsctl staff list`), and the console's Urgent queue."
  }

  alert_strategy {
    auto_close = "86400s"
  }
}

// 17. Moderation steps that failed after their main write committed: a preservation hold that did not reach every
// report (moderation_hold_apply_failed, ERROR; evidence may still expire), a takedown whose copies were not all cleaned
// (moderation_copy_cleanup_incomplete) and the urgent-first listing falling back without its index
// (moderation_urgent_index_missing). Free log-based metric; the alert is part of the prod ops alerts.
resource "google_logging_metric" "moderation_step_failed" {
  project     = var.project_id
  name        = "moderation_step_failed"
  description = "Moderation follow-up steps that failed, by log line."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND severity>=WARNING AND jsonPayload.message=(\"moderation_hold_apply_failed\" OR \"moderation_copy_cleanup_incomplete\" OR \"moderation_urgent_index_missing\")"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "line"
      value_type  = "STRING"
      description = "The log line (which step failed)."
    }
  }

  label_extractors = {
    "line" = "EXTRACT(jsonPayload.message)"
  }
}

resource "google_monitoring_alert_policy" "moderation_step_failed" {
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Moderation follow-up step failed (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "moderation_step_failed, 1 h sum"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.moderation_step_failed.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.line"]
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "A moderation step failed after its main write. moderation_hold_apply_failed: a preservation hold did not reach every report; run `opsctl reports hold --id <case> --note retry` (Logs Explorer shows the case id) before the evidence TTL removes anything. moderation_copy_cleanup_incomplete: a taken-down post's denormalised copies remain; re-run the takedown. moderation_urgent_index_missing: deploy the Firestore indexes (`firebase deploy --only firestore:indexes`)."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// Accounts audit P2-8: sign-in health. The api logs why it refused a token (request field auth_fail: missing, expired,
// revoked, disabled, invalid, uid_format), when a sensitive action needed a fresh sign-in (reauth_required) and when a
// session cut refused an older token (session_cut_refused). Three free log-based counters let a dashboard or Logs
// Explorer chart them; auth_fail carries the reason as its one label (six values).
resource "google_logging_metric" "auth_token_rejected" { # free log-based metric
  project     = var.project_id
  name        = "auth_token_rejected"
  description = "Requests the api refused at the ID-token check, by reason (request field auth_fail)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.auth_fail:*"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key        = "reason"
      value_type = "STRING"
    }
  }

  label_extractors = {
    "reason" = "EXTRACT(jsonPayload.auth_fail)"
  }
}

resource "google_logging_metric" "reauth_required" { # free log-based metric
  project     = var.project_id
  name        = "reauth_required"
  description = "Sensitive actions refused with REAUTH_REQUIRED because the caller's sign-in was not recent (request field reauth_required)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.reauth_required=true"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_logging_metric" "session_cut_refused" { # free log-based metric
  project     = var.project_id
  name        = "session_cut_refused"
  description = "Requests refused with SESSION_ENDED because the token predates the user's session cut (request field session_cut_refused)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.session_cut_refused=true"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

// A spike of refused tokens: forged or replayed tokens, or a client bug that sends expired ones. Off by default
// (var.enable_auth_failure_alert) because alert policies are billable; the counters above cost nothing.
resource "google_monitoring_alert_policy" "auth_token_rejected_spike" {
  count        = var.enable_auth_failure_alert ? 1 : 0
  project      = var.project_id
  display_name = "Refused sign-in tokens > ${var.auth_token_rejected_per_10min} in 10 min (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "auth_token_rejected, 10 min sum, all reasons"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.auth_token_rejected.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.auth_token_rejected_per_10min
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Many requests were refused at the ID-token check. Logs Explorer: jsonPayload.auth_fail:* shows the reason. Mostly expired: look for a client release that stopped refreshing tokens. Mostly invalid or uid_format: forged or replayed tokens, so check the source IPs and consider tightening RATE_LIMIT_PRE_AUTH_IP_PER_MIN. Many reauth_required or session_cut_refused lines alongside point at a stolen session being refused."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// Auth Phase 4: the two signals the refused-token counters above do not cover.
//   - revocation_refused: a sensitive procedure (or, with AUTH_REVOCATION_CHECK=all, any procedure) refused a token
//     that Firebase had revoked (request field revocation_refused, authn/revocation.go). Each one is a token that
//     outlived a password change, a console revoke or an account disable and was then used for a sensitive action.
//   - auth_sessions_started: the api's PII-safe sign-in record (auth_event=session_started, authn/session_audit.go),
//     labelled by provider. At least one line per instance per session, so read it as a trend, not an exact count.
// Both counters are free. Their alert is off by default with the refused-token alert (var.enable_auth_failure_alert),
// because alert policies are billable.
resource "google_logging_metric" "auth_revocation_refused" { # free log-based metric
  project     = var.project_id
  name        = "auth_revocation_refused"
  description = "Requests the api refused with SESSION_ENDED because Firebase had revoked the caller's token (request field revocation_refused)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.revocation_refused=true"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_logging_metric" "auth_sessions_started" { # free log-based metric
  project     = var.project_id
  name        = "auth_sessions_started"
  description = "Sign-ins first seen by an api instance (auth_event=session_started), by sign-in provider. No uid, no email."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.auth_event=\"session_started\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key        = "provider"
      value_type = "STRING"
    }
  }

  label_extractors = {
    "provider" = "EXTRACT(jsonPayload.provider)"
  }
}

// A burst of new sessions (credential stuffing that works, a leaked token replayed from many places, a bot sign-up
// wave) or of revoked tokens still being used. Off by default: billable (two metric references, ~$0.70/month).
resource "google_monitoring_alert_policy" "auth_session_anomaly" {
  count        = var.enable_auth_failure_alert ? 1 : 0
  project      = var.project_id
  display_name = "Auth session anomaly (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "auth_sessions_started > ${var.auth_sessions_started_per_hour} in 1 h"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.auth_sessions_started.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.auth_sessions_started_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  conditions {
    display_name = "auth_revocation_refused > ${var.auth_revocation_refused_per_hour} in 1 h"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.auth_revocation_refused.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.auth_revocation_refused_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Unusual sign-in or revoked-token activity. Logs Explorer: jsonPayload.auth_event=\"session_started\" shows new sessions (uid_hash, provider); jsonPayload.revocation_refused=true shows revoked tokens used on sensitive actions. Many sessions from one provider point at a sign-up or stuffing wave: check the Identity Platform usage page and consider ENFORCED App Check. Repeated revocation_refused for one uid_hash is a stolen token still being tried: follow docs/runbooks/auth-production-signoff.md, section Compromised account."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 11. The notification pipeline (audit P1-12). The api writes one WARN line per lost or degraded delivery step, all named
// notification_* and carrying hashes and fixed codes only (never a token, a uid or text):
//   - notification_publish_failed: a Pub/Sub publish failed (a row-bearing event is then staged in the outbox);
//   - notification_event_stage_failed: that outbox stage failed too, so the event is lost;
//   - notification_delivery_failed (ERROR): the fan-out handler failed and Pub/Sub will redeliver (DLQ after 5);
//   - notification_push_failed: an FCM send failed for one device (fcm_code label);
//   - notification_devices_failed: the recipient's devices could not be read (push retried);
//   - notification_fanout_capped / notification_recipients_truncated: the per-actor cap or the per-emit cut dropped
//     recipients (abuse signal or a producer bug).
// One label-extracting counter keeps it to one metric, free like the others. The alert is behind
// enable_notification_alerts (default off): it is billable and needs a cost approval before an env sets it.
resource "google_logging_metric" "notification_pipeline" {
  project     = var.project_id
  name        = "notification_pipeline"
  description = "Notification pipeline failures and drops by event (publish, outbox stage, fan-out handler, FCM send, device read, recipient cap, recipient cut) and FCM code."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND severity>=WARNING AND jsonPayload.message=(\"notification_publish_failed\" OR \"notification_event_stage_failed\" OR \"notification_delivery_failed\" OR \"notification_push_failed\" OR \"notification_devices_failed\" OR \"notification_fanout_capped\" OR \"notification_recipients_truncated\")"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "event"
      value_type  = "STRING"
      description = "The log line (e.g. notification_push_failed)."
    }
    labels {
      key         = "fcm_code"
      value_type  = "STRING"
      description = "FCM error code on notification_push_failed (e.g. UNAVAILABLE); empty otherwise."
    }
  }

  label_extractors = {
    "event"    = "EXTRACT(jsonPayload.message)"
    "fcm_code" = "EXTRACT(jsonPayload.fcm_code)"
  }
}

// Two conditions on the one metric: any lost event (outbox stage failed) or failed fan-out in 10 minutes, and a burst of
// FCM send failures (a credentials, quota or FCM outage problem, not one dead phone).
resource "google_monitoring_alert_policy" "notification_pipeline" {
  count        = var.enable_notification_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Notification pipeline failing (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "lost or failed notification events, 10 min sum"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.notification_pipeline.name}\" resource.type=\"cloud_run_revision\" metric.label.event=monitoring.regex.full_match(\"notification_(event_stage|delivery)_failed\")"
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.event"]
      }
    }
  }

  conditions {
    display_name = "FCM send failures, 10 min sum above ${var.notification_push_failure_threshold}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.notification_pipeline.name}\" resource.type=\"cloud_run_revision\" metric.label.event=\"notification_push_failed\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.notification_push_failure_threshold
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.fcm_code"]
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Notifications are failing. Logs Explorer: resource.type=\"cloud_run_revision\" jsonPayload.message=~\"^notification_\" severity>=WARNING. notification_event_stage_failed means an event was lost (its Pub/Sub publish and its outbox stage both failed). notification_delivery_failed means the fan-out handler is failing and Pub/Sub is redelivering; check the notifications-fanout DLQ. A burst of notification_push_failed grouped by fcm_code points at FCM: THIRD_PARTY_AUTH_ERROR or SENDER_ID_MISMATCH is configuration (APNs key, project), QUOTA_EXCEEDED or UNAVAILABLE is FCM-side (pushes retry on the first attempts). Logs carry hashes only."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 18. Happening nearby without its composite index (location audit P1, 2026-12-18). When Firestore answers
// FAILED_PRECONDITION for the Nearby query (index missing or still building), the api writes one WARN
// `beacons_nearby_index_not_ready` line (scope, query=list|count; no uid, no area) and answers an empty page, so users see
// "no plans nearby" and nothing else notices. Free label-free log-based metric in both envs; the alert is part of the prod
// ops alerts (enable_ops_alerts), so dev has the metric only.
resource "google_logging_metric" "beacons_nearby_index_not_ready" { # cost-approved: KK 2026-12-18 (location audit Phase B) (free log-based metric)
  project     = var.project_id
  name        = "beacons_nearby_index_not_ready"
  description = "Happening nearby queries answered empty because Firestore reported a missing or building index (WARN beacons_nearby_index_not_ready from the api)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"beacons_nearby_index_not_ready\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

// Any occurrence in 10 minutes opens an incident: every Nearby read is empty until the index is serving. An index that
// is still building after a deploy also fires once; the incident auto-closes an hour after the last line.
resource "google_monitoring_alert_policy" "beacons_nearby_index_not_ready" { # cost-approved: KK 2026-12-18 (location audit Phase B) (~$0.20/month, prod only)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Happening nearby index not ready (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "beacons_nearby_index_not_ready, 10 min sum > 0"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.beacons_nearby_index_not_ready.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Happening nearby is answering empty pages because Firestore reports its composite index as missing or still building. Logs Explorer: jsonPayload.message=\"beacons_nearby_index_not_ready\" shows scope and query (list or count). Check the beacons indexes in firebase/firestore.indexes.json against the Firestore console's Indexes page and deploy or wait for the build; nothing else is needed, and reads recover on their own once the index is serving."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 19. RevenueCat webhooks that fail, and webhook recovery that cannot finish (Premium audit P1-2, 2026-12-19). The api
// writes one `billing_webhook` line per delivery (outcome accepted | unauthorized | rejected | too_large |
// method_not_allowed | unavailable | other; no IDs) and one `billing_webhook_recovery` line per cron sweep. A rotated
// secret, a wrong app ID or a Firestore/RevenueCat outage used to leave nothing to notice while RevenueCat retried for
// about 80 minutes and then dropped the event. Free label-free log-based metric in both envs; the alert is part of the
// prod ops alerts (enable_ops_alerts). Method-not-allowed and oversized requests (crawlers) are left out.
resource "google_logging_metric" "billing_webhook_failed" { # cost-approved: KK 2026-12-19 (Premium audit Phase A) (free log-based metric)
  project     = var.project_id
  name        = "billing_webhook_failed"
  description = "RevenueCat webhook deliveries refused or not stored (billing_webhook outcome unauthorized, rejected, unavailable or other) and webhook recovery sweeps left with pending work (billing_webhook_recovery retry_pending or panic)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND ((jsonPayload.message=\"billing_webhook\" AND jsonPayload.outcome=(\"unauthorized\" OR \"rejected\" OR \"unavailable\" OR \"other\")) OR (jsonPayload.message=\"billing_webhook_recovery\" AND jsonPayload.outcome=(\"retry_pending\" OR \"panic\")))"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

// More than 3 in 30 minutes opens an incident: RevenueCat retries each failed event about 5 times, so a broken secret
// or an outage crosses it quickly, while one stray unauthenticated request does not. Auto-closes an hour after the last.
resource "google_monitoring_alert_policy" "billing_webhook_failed" { # cost-approved: KK 2026-12-19 (Premium audit Phase A) (~$0.20/month, prod only)
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "RevenueCat webhooks failing (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "billing_webhook_failed, 30 min sum > 3"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.billing_webhook_failed.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 3
      duration        = "0s"

      aggregations {
        alignment_period     = "1800s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "RevenueCat webhook deliveries are failing, so subscription changes (refunds, renewals, cancellations) reach Dzeroth only when each user next opens the app. Logs Explorer: jsonPayload.message=\"billing_webhook\" shows the outcome. unauthorized: the Authorization value or HMAC signing secret no longer matches the RevenueCat dashboard (check the pinned Secret Manager versions). rejected: the event's app ID or environment is not in REVENUECAT_WEBHOOK_APP_IDS / REVENUECAT_PURCHASE_ENVIRONMENT. unavailable, or billing_webhook_recovery retry_pending: Firestore or the RevenueCat API is failing; work is kept and the 5-minute cron retries it. Runbook: docs/runbooks/GOOGLE_PLAY_BILLING_SETUP.md."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// 19b. Paid checks (Plus build plan, Task 11). The api writes one `billing_verification` line each time it checks a
// subscriber before a paid action (outcome reused | verified | unavailable; nothing about the person). unavailable means a
// paying person was told to try again. Free log-based metric in both envs, one label with three values, so the share of
// failed checks can be read too; the alert is part of the prod ops alerts (enable_ops_alerts).
resource "google_logging_metric" "billing_verification" { # free log-based metric
  project     = var.project_id
  name        = "billing_verification"
  description = "Subscription checks before a paid action, by outcome (reused, verified, unavailable). No uid."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"billing_verification\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key        = "outcome"
      value_type = "STRING"
    }
  }

  label_extractors = {
    "outcome" = "EXTRACT(jsonPayload.outcome)"
  }
}

// Plus started or ended: one `billing_access_changed` line per committed tier change. to = plus counts new subscribers,
// to = free counts ended ones (cancelled, expired, refunded). Free log-based metric, no alert.
resource "google_logging_metric" "billing_access_changed" { # free log-based metric
  project     = var.project_id
  name        = "billing_access_changed"
  description = "Accounts whose paid access started (to = plus) or ended (to = free), by receipt environment. No uid."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"billing_access_changed\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key        = "to"
      value_type = "STRING"
    }
    labels {
      key        = "environment"
      value_type = "STRING"
    }
  }

  label_extractors = {
    "to"          = "EXTRACT(jsonPayload.to)"
    "environment" = "EXTRACT(jsonPayload.environment)"
  }
}

// More than 10 in 15 minutes: answers under 5 minutes old are reused, so a short RevenueCat or Firestore blip stays
// below it. Auto-closes an hour after the last.
resource "google_monitoring_alert_policy" "billing_verification_unavailable" { # ~$0.20/month like billing_webhook_failed, prod only
  count        = var.enable_ops_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Plus checks unavailable (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "billing_verification unavailable, 15 min sum > 10"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.billing_verification.name}\" resource.type=\"cloud_run_revision\" metric.label.\"outcome\"=\"unavailable\""
      comparison      = "COMPARISON_GT"
      threshold_value = 10
      duration        = "0s"

      aggregations {
        alignment_period     = "900s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Paying people are being told \"try again\" when they write a long post, publish an article or schedule a post, because their subscription cannot be checked. Nobody loses Plus. Check RevenueCat's status page and the api's Firestore errors first; if only new accounts fail, check that the pinned RevenueCat API key still works. There is no switch to turn: checks recover by themselves. Runbook: docs/runbooks/PLUS_OPERATIONS.md."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}


// 20. Encrypted groups (messages plan P0.6). The api writes one line when it refuses a commit
// (messaging_group_commit_refused, with the reason), when a device could not apply a stored one (messaging_group_bad_commit),
// when a device asks to be added again (messaging_group_rejoin, bad_commit or state_lost) and when an admin starts the
// encryption again (messaging_group_reset). One free label-extracting counter in every env. The labels are the line and an
// enum: no group, person or device, not even as a hash. Runbook: docs/runbooks/group-encryption.md.
resource "google_logging_metric" "messaging_group_repair" { # free log-based metric
  project     = var.project_id
  name        = "messaging_group_repair"
  description = "Encrypted group commits refused or not applicable, devices asking to be added again, and resets, by log line and reason."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=(\"messaging_group_commit_refused\" OR \"messaging_group_bad_commit\" OR \"messaging_group_rejoin\" OR \"messaging_group_reset\")"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "event"
      value_type  = "STRING"
      description = "The log line (e.g. messaging_group_bad_commit)."
    }
    labels {
      key         = "reason"
      value_type  = "STRING"
      description = "Why, on a refused commit (e.g. epoch_mismatch, stale_epoch) or a rejoin (bad_commit, state_lost); empty otherwise."
    }
  }

  label_extractors = {
    "event"  = "EXTRACT(jsonPayload.message)"
    "reason" = "EXTRACT(jsonPayload.reason)"
  }
}

// Every STALE_EPOCH answer, one-to-one and group, sends and commits: a device wrote with keys that had moved on (or before a
// removal was committed), and tries again by itself. Some are normal (two members act at once); many mean that devices do not catch up.
resource "google_logging_metric" "messaging_stale_epoch" { # free log-based metric
  project     = var.project_id
  name        = "messaging_stale_epoch"
  description = "Encrypted sends and commits answered STALE_EPOCH, by RPC."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"request\" AND jsonPayload.error_reason=\"STALE_EPOCH\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "rpc"
      value_type  = "STRING"
      description = "The method (e.g. SendGroupMessage)."
    }
  }

  label_extractors = {
    "rpc" = "REGEXP_EXTRACT(jsonPayload.rpc, \"([A-Za-z]+)$\")"
  }
}

// Reads refused by the caller's own per-minute bucket (RATE_LIMIT_MESSAGES_READ_PER_MIN, 30 a minute for each person on each
// instance). Open chats and groups poll in it, up to 15 calls a minute each without push (P0.5). The methods are the ones
// that share the bucket; a test keeps them equal to ratelimit_config.go. The address limit and the daily caps are not
// counted (rate_limit="ip", limit_name).
resource "google_logging_metric" "messaging_read_rate_limited" { # free log-based metric
  project     = var.project_id
  name        = "messaging_read_rate_limited"
  description = "Message reads refused by the caller's per-minute read limit (429), by RPC."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"request\" AND jsonPayload.rate_limit=\"user\" AND jsonPayload.rpc=~\"^/dzeroth[.]messaging[.]v1[.]MessagingService/(GetArchiveDownload|GetChatMediaDownload|GetGroup|ListArchives|ListBackups|ListConversations|ListGroupMessages|ListGroups|ListMessages)$\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"

    labels {
      key         = "rpc"
      value_type  = "STRING"
      description = "The method (e.g. ListGroupMessages)."
    }
  }

  label_extractors = {
    "rpc" = "REGEXP_EXTRACT(jsonPayload.rpc, \"([A-Za-z]+)$\")"
  }
}

// Groups that stop or may stop. One stored commit that a device cannot apply is enough by default: it can be that device's own
// state (its group adds it back), or a commit at which the whole group stops, and only the lines tell which. The other three
// are about many at once.
resource "google_monitoring_alert_policy" "messaging_group_repair" {
  count        = var.enable_messaging_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Encrypted groups need attention (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "a device could not apply a stored commit, 1 h sum above ${var.messaging_bad_commits_per_hour}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.messaging_group_repair.name}\" resource.type=\"cloud_run_revision\" metric.label.event=\"messaging_group_bad_commit\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.messaging_bad_commits_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  conditions {
    display_name = "commits refused as invalid, 1 h sum above ${var.messaging_commits_refused_per_hour}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.messaging_group_repair.name}\" resource.type=\"cloud_run_revision\" metric.label.event=\"messaging_group_commit_refused\" metric.label.reason!=\"stale_epoch\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.messaging_commits_refused_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  conditions {
    display_name = "devices asking to be added again, 1 h sum above ${var.messaging_rejoins_per_hour}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.messaging_group_repair.name}\" resource.type=\"cloud_run_revision\" metric.label.event=\"messaging_group_rejoin\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.messaging_rejoins_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  conditions {
    display_name = "encryption resets, 1 h sum above ${var.messaging_resets_per_hour}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.messaging_group_repair.name}\" resource.type=\"cloud_run_revision\" metric.label.event=\"messaging_group_reset\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.messaging_resets_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "Encrypted groups are stopping or being repaired. Logs Explorer: jsonPayload.message=~\"^messaging_group_(bad_commit|commit_refused|rejoin|reset)$\". bad_commit: a device could not apply a stored commit. One device alone is added back by its group, nothing to do; several with the same group_hash, generation and epoch mean the group stopped until an admin uses \"Reset encryption\"; one sender_device_hash across groups is a faulty or hostile app. commit_refused: an app build sends malformed commits; the groups are safe. rejoin with state_lost in numbers: devices lose their vault, check the last app release. Runbook: docs/runbooks/group-encryption.md."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}

// Messages that the server refuses in numbers although nobody did anything wrong.
resource "google_monitoring_alert_policy" "messaging_refusals" {
  count        = var.enable_messaging_alerts ? 1 : 0
  project      = var.project_id
  display_name = "Message calls refused in numbers (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "STALE_EPOCH answers, 1 h sum above ${var.messaging_stale_epoch_per_hour}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.messaging_stale_epoch.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.messaging_stale_epoch_per_hour
      duration        = "0s"

      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  conditions {
    display_name = "message reads over the per-minute limit, 10 min sum above ${var.messaging_read_429_per_10min}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.messaging_read_rate_limited.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.messaging_read_429_per_10min
      duration        = "0s"

      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    mime_type = "text/markdown"
    content   = "STALE_EPOCH: devices send with old keys and do not catch up; group the messaging_stale_epoch metric by rpc and compare it with the last app release. Read limit: chats update late, because polls of open chats and groups share RATE_LIMIT_MESSAGES_READ_PER_MIN (30 a minute for each person on each instance). Group messaging_read_rate_limited by rpc. A few people with many hits is a client that polls too often (jsonPayload.uid_hash on the request lines); many people is a limit that is too low. Runbook: docs/runbooks/group-encryption.md."
  }

  alert_strategy {
    auto_close = "3600s"
  }
}


// Disabled until normal traffic, the billable metric and the alert plan have
// been reviewed. This signal is independent of exhausted retry attempts.
variable "enable_outbox_lag_alert" {
  type    = bool
  default = false
}

variable "outbox_tick_minutes" {
  type    = number
  default = 5
  validation {
    condition     = var.outbox_tick_minutes >= 1 && var.outbox_tick_minutes <= 10 && floor(var.outbox_tick_minutes) == var.outbox_tick_minutes
    error_message = "Match the publish-scheduled cadence in whole minutes."
  }
}

locals {
  outbox_tick_seconds = 60 * var.outbox_tick_minutes
  outbox_lag_enabled  = var.enable_ops_alerts && var.enable_outbox_lag_alert
}

resource "google_logging_metric" "outbox_lag" {
  count   = local.outbox_lag_enabled ? 1 : 0
  project = var.project_id
  name    = "outbox_lag"
  filter  = <<-EOT
    resource.type="cloud_run_revision"
    resource.labels.service_name="api"
    jsonPayload.message="outbox_sweep"
    jsonPayload.outcome="partial"
    jsonPayload.deferred>0
    jsonPayload.oldest_due_seconds>${2 * local.outbox_tick_seconds}
  EOT
}

// One rolling tick must stay positive for two further ticks. Reducing across
// revisions avoids duplicate incidents during a rollout. Silence clears lag.
resource "google_monitoring_alert_policy" "outbox_lag" {
  count        = local.outbox_lag_enabled ? 1 : 0
  project      = var.project_id
  display_name = "Outbox deferral with sustained overdue work (${var.env})"
  combiner     = "OR"
  conditions {
    display_name = "Old work deferred for three consecutive sweeps"
    condition_threshold {
      filter                  = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.outbox_lag[0].name}\" resource.type=\"cloud_run_revision\""
      comparison              = "COMPARISON_GT"
      threshold_value         = 0
      duration                = "${2 * local.outbox_tick_seconds}s"
      evaluation_missing_data = "EVALUATION_MISSING_DATA_INACTIVE"
      aggregations {
        alignment_period     = "${local.outbox_tick_seconds}s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }
  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]
  documentation {
    mime_type = "text/markdown"
    content   = "Check outbox_sweep deferred and oldest_due_seconds, the publish job budget, handler latency and write errors. Confirm the backlog drains before replay."
  }
}
