// Firestore refusing calls or being slow (DevOps release review 2026-12-27, O-08). Everything the API does goes through Firestore, and
// the API's own alerts say only that something is wrong, not that it is Firestore. Prod only: two conditions, free until 2027-09-01, then
// about $0.70 a month together.

variable "enable_firestore_health_alert" {
  description = "Create the Firestore health alert: failed calls and slow writes. Two conditions, free until 2027-09-01, then about $0.35 each a month."
  type        = bool
  default     = false
}

variable "firestore_errors_per_10min" {
  description = "Firestore calls in 10 minutes that ended unavailable, out of time, over quota or with an internal error, above which the alert fires. Single ones are normal and are retried by the client library."
  type        = number
  default     = 20
}

variable "firestore_latency_p95_seconds" {
  description = "p95 of Firestore's own latency for non-streaming calls (commits and transactions) above which the alert fires, 15 minutes in a row."
  type        = number
  default     = 1
}

resource "google_monitoring_alert_policy" "firestore_health" {
  count        = var.enable_firestore_health_alert ? 1 : 0
  project      = var.project_id
  display_name = "Firestore failing or slow (${var.env})"
  combiner     = "OR"

  conditions {
    display_name = "failed Firestore calls, 10 min sum above ${var.firestore_errors_per_10min}"
    condition_threshold {
      # Not found, already exists, aborted and failed precondition are answers the code expects.
      filter          = "metric.type=\"firestore.googleapis.com/api/request_count\" resource.type=\"firestore.googleapis.com/Database\" metric.label.\"response_code\"=monitoring.regex.full_match(\"(?i)(unavailable|deadline_exceeded|resource_exhausted|internal|unknown|permission_denied)\")"
      comparison      = "COMPARISON_GT"
      threshold_value = var.firestore_errors_per_10min
      duration        = "0s"
      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }
  conditions {
    display_name = "Firestore p95 above ${var.firestore_latency_p95_seconds} s for 15 min"
    condition_threshold {
      filter          = "metric.type=\"firestore.googleapis.com/api/request_latencies\" resource.type=\"firestore.googleapis.com/Database\" metric.label.\"service\"=\"firestore.googleapis.com\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.firestore_latency_p95_seconds
      duration        = "900s"
      aggregations {
        alignment_period     = "600s"
        per_series_aligner   = "ALIGN_DELTA"
        cross_series_reducer = "REDUCE_PERCENTILE_95"
      }
    }
  }

  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]
  documentation {
    mime_type = "text/markdown"
    content   = "Look at the Google Cloud status page for Firestore first. Permission denied: the API's service account lost its role. Resource exhausted: a quota or a hot document; the Firestore usage page and Key Visualizer show which. Slow writes without errors: many writers on one document."
  }
  alert_strategy {
    auto_close = "3600s"
  }
}
