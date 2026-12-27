// Reliability alerts and the availability SLO (DevOps release review 2026-12-27, O-08 and O-12). The older alerts count failures
// that were logged; these notice an API that is slow, out of memory or out of instances, work that waits, a web address that does
// not answer, and an error rate that uses up the month's allowance.
//
// Prod only (enable_reliability_alerts). Google charges nothing for alerting until 2027-09-01, then about $0.35 per condition
// a month: the 13 conditions here would be about $4.55. The log-based metrics and the SLO itself are free.

variable "enable_reliability_alerts" {
  description = "Create the reliability alerts of reliability.tf: latency, timeouts, memory, CPU, instance limits, Pub/Sub backlog, background work, App Check failures, the web address and the SLO burn rate. 13 conditions, free until 2027-09-01, then about $0.35 each a month."
  type        = bool
  default     = false
}

variable "page_channel_ids" {
  description = "Extra notification channels (projects/<p>/notificationChannels/<id>) for the alerts that must not wait for someone to read email: outage, error rate, SLO burn and an urgent report. Create them by hand in Monitoring > Alerting > Edit notification channels (the Cloud Console app, SMS or PagerDuty; SMS needs a code sent to the phone, so Terraform cannot), then list their ids here."
  type        = list(string)
  default     = []
  validation {
    condition     = alltrue([for c in var.page_channel_ids : can(regex("^projects/[^/]+/notificationChannels/[0-9]+$", c))])
    error_message = "Each entry must look like projects/<project>/notificationChannels/<number>."
  }
}

variable "web_hostname" {
  description = "The web app's public host (e.g. dzeroth.com). Its uptime check goes through DNS, the certificate, Firebase Hosting and the rewrite to the API, which the run.app check does not. Empty: no check."
  type        = string
  default     = ""
}

variable "api_max_instances" {
  description = "max_instance_count of the api service. The limit alert fires when all of them are busy."
  type        = number
  default     = 6
}

variable "api_latency_p95_ms" {
  description = "p95 of the api's request latency over 10 minutes above which the latency alert fires (15 minutes in a row)."
  type        = number
  default     = 3000
}

variable "api_deadline_exceeded_per_10min" {
  description = "API calls that ran out of time (code deadline_exceeded) in 10 minutes above which the timeout alert fires."
  type        = number
  default     = 10
}

variable "app_check_failures_per_hour" {
  description = "Calls without a valid App Check token in 1 hour above which the App Check alert fires. Old installed apps cause some; size it from the app_check_failed metric before enforcing."
  type        = number
  default     = 200
}

variable "slo_availability_goal" {
  description = "Share of api requests that must not end in a 5xx, over 28 days."
  type        = number
  default     = 0.995
}

locals {
  email_channel_ids = [for c in google_monitoring_notification_channel.email : c.id]
  page_channels     = concat(local.email_channel_ids, var.page_channel_ids)
  reliability       = var.enable_reliability_alerts ? 1 : 0
  run_services      = "resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=one_of(\"api\", \"media-screen\")"
}

// --- the web address -------------------------------------------------------------------------------------------------------------
resource "google_monitoring_uptime_check_config" "web" {
  count        = var.web_hostname == "" ? 0 : 1
  project      = var.project_id
  display_name = "web /api/health (${var.env})"
  timeout      = "10s"
  period       = "300s"

  http_check {
    path         = "/api/health"
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }
  content_matchers {
    content = "ok"
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = var.web_hostname
    }
  }
}

resource "google_monitoring_alert_policy" "web_uptime_failing" {
  count        = var.enable_reliability_alerts && var.web_hostname != "" ? 1 : 0
  project      = var.project_id
  display_name = "${var.web_hostname} is not answering (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "web uptime check failing from more than one place"
    condition_threshold {
      filter          = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" resource.type=\"uptime_url\" metric.label.\"check_id\"=\"${google_monitoring_uptime_check_config.web[0].uptime_check_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 1
      duration        = "300s"
      aggregations {
        alignment_period     = "1200s" # each place's newest answer
        per_series_aligner   = "ALIGN_NEXT_OLDER"
        cross_series_reducer = "REDUCE_COUNT_FALSE"
        group_by_fields      = ["resource.label.host"]
      }
    }
  }

  notification_channels = local.page_channels
  documentation {
    mime_type = "text/markdown"
    content   = "The public address fails from more than one location. If the `api /health` alert is quiet, the API is fine: look at DNS, the certificate and Firebase Hosting. Runbook: docs/runbooks/api-outage.md."
  }
  alert_strategy {
    auto_close = "1800s"
  }
}

// --- slow, or out of a resource ----------------------------------------------------------------------------------------------------
resource "google_logging_metric" "api_deadline_exceeded" { # free log-based metric
  project     = var.project_id
  name        = "api_deadline_exceeded"
  description = "API calls that ran out of time."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"request\" AND jsonPayload.code=\"deadline_exceeded\""
  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_logging_metric" "run_out_of_memory" { # free log-based metric
  project     = var.project_id
  name        = "run_out_of_memory"
  description = "Cloud Run instances ended for passing their memory limit."
  filter      = "resource.type=\"cloud_run_revision\" AND severity>=ERROR AND textPayload:\"Memory limit of\""
  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_monitoring_alert_policy" "api_slow" {
  count        = local.reliability
  project      = var.project_id
  display_name = "API slow or timing out (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "p95 latency above ${var.api_latency_p95_ms} ms for 15 min"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/request_latencies\" resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=\"api\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.api_latency_p95_ms
      duration        = "900s"
      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_DELTA"
        cross_series_reducer = "REDUCE_PERCENTILE_95"
      }
    }
  }
  conditions {
    display_name = "calls out of time, 10 min sum above ${var.api_deadline_exceeded_per_10min}"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.api_deadline_exceeded.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.api_deadline_exceeded_per_10min
      duration        = "0s"
      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = local.email_channel_ids
  documentation {
    mime_type = "text/markdown"
    content   = "Find the slow calls: the `request` log lines have `rpc` and `latency_ms`. Then look at Firestore's own latency and at a revision that just took traffic. Runbook: docs/runbooks/api-outage.md."
  }
  alert_strategy {
    auto_close = "3600s"
  }
}

resource "google_monitoring_alert_policy" "run_saturated" {
  count        = local.reliability
  project      = var.project_id
  display_name = "Cloud Run out of memory, CPU or instances (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "memory p99 above 90% for 10 min, per service"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/container/memory/utilizations\" ${local.run_services}"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.9
      duration        = "600s"
      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_DELTA"
        cross_series_reducer = "REDUCE_PERCENTILE_99"
        group_by_fields      = ["resource.label.service_name"]
      }
    }
  }
  conditions {
    display_name = "CPU p95 above 90% for 15 min, api"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/container/cpu/utilizations\" resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=\"api\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0.9
      duration        = "900s"
      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_DELTA"
        cross_series_reducer = "REDUCE_PERCENTILE_95"
      }
    }
  }
  conditions {
    display_name = "every api instance busy (${var.api_max_instances}) for 10 min"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/container/instance_count\" resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=\"api\" metric.label.\"state\"=\"active\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.api_max_instances - 0.5
      duration        = "600s"
      aggregations {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_MAX"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }
  conditions {
    display_name = "an instance ended out of memory"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.run_out_of_memory.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"
      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["resource.label.service_name"]
      }
    }
  }

  notification_channels = local.email_channel_ids
  documentation {
    mime_type = "text/markdown"
    content   = "The service is at a limit Terraform sets (memory, cpu, max_instance_count). Rule out a flood first (docs/runbooks/abuse-spike.md) and a leak in the newest revision; only then raise the limit, which costs money."
  }
  alert_strategy {
    auto_close = "3600s"
  }
}

// --- work that waits or fails in the background -----------------------------------------------------------------------------------
// A step that rides on another job's request (sweeps, folds, rollups) answers for that job, so the Scheduler alert never sees it
// fail. Each reports its failure as an Error Reporting entry whose rpc is the step's name; an app call's rpc starts with a slash.
resource "google_logging_metric" "background_step_failed" { # free log-based metric
  project     = var.project_id
  name        = "background_step_failed"
  description = "Failed background steps, by step."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND severity>=ERROR AND jsonPayload.\"@type\"=\"type.googleapis.com/google.devtools.clouderrorreporting.v1beta1.ReportedErrorEvent\" AND jsonPayload.rpc!~\"^/\""
  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
    labels {
      key         = "step"
      value_type  = "STRING"
      description = "The step's name."
    }
  }
  label_extractors = {
    "step" = "EXTRACT(jsonPayload.rpc)"
  }
}

// The month's image checks are used up: every photo and video upload is refused until the next month.
resource "google_logging_metric" "vision_month_refused" { # free log-based metric
  project     = var.project_id
  name        = "vision_month_refused"
  description = "Uploads refused because the monthly image check limit is reached."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"request\" AND jsonPayload.limit_name=\"media_vision_units_monthly\""
  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_monitoring_alert_policy" "background_work" {
  count        = local.reliability
  project      = var.project_id
  display_name = "Background work waiting or failing (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "oldest Pub/Sub message waits over 10 min, per subscription"
    condition_threshold {
      filter          = "metric.type=\"pubsub.googleapis.com/subscription/oldest_unacked_message_age\" resource.type=\"pubsub_subscription\""
      comparison      = "COMPARISON_GT"
      threshold_value = 600
      duration        = "300s"
      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_MAX"
        cross_series_reducer = "REDUCE_MAX"
        group_by_fields      = ["resource.label.subscription_id"]
      }
    }
  }
  conditions {
    display_name = "a background step failed 3 times in 6 h, per step"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.background_step_failed.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = 2
      duration        = "0s"
      aggregations {
        alignment_period     = "21600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.step"]
      }
    }
  }
  conditions {
    display_name = "uploads refused: the month's image checks are used up"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.vision_month_refused.name}\" resource.type=\"cloud_run_revision\""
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

  notification_channels = local.email_channel_ids
  documentation {
    mime_type = "text/markdown"
    content   = "Pub/Sub: a push endpoint refuses or fails deliveries; they are dead-lettered after 5 tries. Look for `internal_auth_rejected` and the job's own error (docs/runbooks/pubsub-dead-letters.md). Step: open Error Reporting for the step's name; the job that carries it still looks healthy. Uploads refused: raise the monthly image check limit, which costs money, or wait for the next month."
  }
  alert_strategy {
    auto_close = "21600s"
  }
}

// --- App Check ---------------------------------------------------------------------------------------------------------------------
// Counts both modes: a failure that monitor mode lets through, and a refusal once it is enforced.
resource "google_logging_metric" "app_check_failed" { # free log-based metric
  project     = var.project_id
  name        = "app_check_failed"
  description = "API calls without a valid App Check token, by platform."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"api\" AND jsonPayload.message=\"request\" AND (jsonPayload.app_check_failed=true OR jsonPayload.error_reason=\"APP_CHECK_REQUIRED\")"
  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
    labels {
      key         = "platform"
      value_type  = "STRING"
      description = "android, web, ios or unknown."
    }
  }
  label_extractors = {
    "platform" = "EXTRACT(jsonPayload.client_platform)"
  }
}

resource "google_monitoring_alert_policy" "app_check_failures" {
  count        = local.reliability
  project      = var.project_id
  display_name = "App Check failures > ${var.app_check_failures_per_hour}/hour (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "app_check_failed, 1 h sum, per platform"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.app_check_failed.name}\" resource.type=\"cloud_run_revision\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.app_check_failures_per_hour
      duration        = "0s"
      aggregations {
        alignment_period     = "3600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.platform"]
      }
    }
  }

  notification_channels = local.email_channel_ids
  documentation {
    mime_type = "text/markdown"
    content   = "One platform alone: its attestation is broken (reCAPTCHA key, Play Integrity, or the API key's allowed services) and, once App Check is enforced, its users are locked out. Set `app_check_mode = \"monitor\"` and apply while you look. Unknown platform: calls from outside the app."
  }
  alert_strategy {
    auto_close = "3600s"
  }
}

// --- availability SLO --------------------------------------------------------------------------------------------------------------
resource "google_monitoring_custom_service" "api" {
  count        = local.reliability
  project      = var.project_id
  service_id   = "api-${var.env}"
  display_name = "api (${var.env})"
}

resource "google_monitoring_slo" "api_availability" {
  count               = local.reliability
  project             = var.project_id
  service             = google_monitoring_custom_service.api[0].service_id
  slo_id              = "api-availability-${var.env}"
  display_name        = "api requests without a 5xx, ${var.slo_availability_goal * 100}% over 28 days"
  goal                = var.slo_availability_goal
  rolling_period_days = 28

  request_based_sli {
    good_total_ratio {
      total_service_filter = "metric.type=\"run.googleapis.com/request_count\" resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=\"api\""
      bad_service_filter   = "metric.type=\"run.googleapis.com/request_count\" resource.type=\"cloud_run_revision\" resource.label.\"service_name\"=\"api\" metric.label.\"response_code_class\"=\"5xx\""
    }
  }
}

// The two windows and rates of the SRE workbook: 14.4 times the allowed rate for an hour spends 2% of the month's allowance; 6
// times for six hours spends 5%.
resource "google_monitoring_alert_policy" "slo_burn" {
  count        = local.reliability
  project      = var.project_id
  display_name = "API errors are using up the availability allowance (${var.env})"
  combiner     = "OR"

  dynamic "conditions" {
    for_each = { "1 h" = { lookback = "3600s", rate = 14.4 }, "6 h" = { lookback = "21600s", rate = 6 } }
    content {
      display_name = "burn rate above ${conditions.value.rate} over ${conditions.key}"
      condition_threshold {
        filter          = "select_slo_burn_rate(\"${google_monitoring_slo.api_availability[0].name}\", \"${conditions.value.lookback}\")"
        comparison      = "COMPARISON_GT"
        threshold_value = conditions.value.rate
        duration        = "0s"
      }
    }
  }

  notification_channels = local.page_channels
  documentation {
    mime_type = "text/markdown"
    content   = "Requests end in 5xx far more often than the goal allows. At low traffic a handful is enough: check the count first. Runbook: docs/runbooks/api-outage.md."
  }
  alert_strategy {
    auto_close = "3600s"
  }
}
