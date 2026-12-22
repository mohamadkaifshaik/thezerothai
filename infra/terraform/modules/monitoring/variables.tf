variable "project_id" {
  type = string
}

variable "env" {
  type = string
}

variable "founder_emails" {
  description = "Emails to receive uptime/error/cost alerts."
  type        = list(string)
}

variable "api_hostname" {
  description = "Hostname (no scheme) of the Cloud Run api service, e.g. api-xyz-uc.a.run.app, for the uptime check."
  type        = string
}

variable "enable_auth_admin_alert" {
  description = "ADR-0011 C4: create the (billable, ~$0.40/month) Auth-mutation alert policy, and with it the H1 session-revoke failure alert (~$0.20/month, cost approval pending). Prod only; the free log-based metrics exist regardless."
  type        = bool
  default     = false
}

# 20, raised from 5 when C4 started counting session revokes (H1). Why 20: deletions stay rare (~9/month), but every
# REMOTE device removal that cuts sessions now adds one revoke_sessions event, and one honest user tidying up old phones
# can remove several devices in a row. Session revokes are capped at 3/day per (uid, cut) with a per-uid daily backstop
# (KEYS_SESSION_REVOKES_PER_DAY = 50, #1147), both counted per instance (in memory: the prod ceiling is x6), after which capped events emit keys_session_revoke_capped (dedicated alert
# at threshold 1). 20 in an hour leaves headroom for honest device cleanup plus a few deletions/refusals without paging,
# while still paging on bursts or client retry loops. Lower it again if revokes move to their own alert.
variable "auth_admin_alert_per_hour" {
  description = "ADR-0011 control C4: alert when Firebase Auth mutations in a rolling hour exceed this. Counts one event per deletion (op=delete ok), per session revoke (op=revoke_sessions ok or capped, H1) and per C1 refusal. Deletions are ~9/month; revokes are capped at 3/day per (uid, cut) with a 50/day per-uid backstop (both per instance, so up to x6 across prod instances), so 20 in an hour is abnormal."
  type        = number
  default     = 20
}

variable "enable_epoch_order_fallback_alert" {
  description = "Create the E2EE epoch order fallback alert (any messaging_epoch_order_fallback line in a rolling hour: the messages (mlsKey, createdAt) index is missing or not READY). Billable like the other alert policies, so it needs the owner's cost approval; meant for dev and prod before any prod E2EE_DM change. The free log-based metric exists regardless."
  type        = bool
  default     = false
}

variable "enable_ops_alerts" {
  description = "Create the ops alert policies (uptime, 5xx count, Firestore reads, dead-lettered messages, failing Scheduler jobs, missed daily-maintenance, stuck outbox items). Billable under Cloud Monitoring alerting pricing (~$0.35 per metric reference per month), so prod only (ADR-0007 amendment 2026-10-10, R4). The dashboard and uptime check exist regardless."
  type        = bool
  default     = true
}

variable "enable_request_flood_alert" {
  description = "ADR-0022 D3: create the request-count flood alert (> request_flood_per_hour requests per hour). Prod, credit mode only; false keeps Stage 0 plans unchanged. Alerting is free before 2027-09-01."
  type        = bool
  default     = false
}

variable "request_flood_per_hour" {
  description = "Requests per rolling hour above which the flood alert fires (50,000 = about 14 req/s). Raise it as DAU grows."
  type        = number
  default     = 50000
}

variable "firestore_reads_alert_per_day" {
  description = "Daily Firestore reads above which the near-quota alert fires. 40000 = 80% of the free 50k (Stage 0). ADR-0022 D2 raises it to 250000 in credit mode until 2026-12-22."
  type        = number
  default     = 40000
}

variable "run_5xx_per_10min" {
  description = "5xx responses in 10 minutes above which the api 5xx alert fires. A count, so it works at low traffic: raise it as traffic grows."
  type        = number
  default     = 5
}

variable "media_screen_429_per_10min" {
  description = "media-screen 429 responses (every instance busy) in 10 minutes above which the saturation alert fires."
  type        = number
  default     = 10
}

variable "enable_rankings_rollup_alert" {
  description = "Alert when the daily rankings rollup has not succeeded in about 25 hours. Turn on only together with FEATURE_RANKINGS in the same env (the rollup does not run while the feature is globally off, so the alert would open). Billable like the other alert policies (~$0.35 per metric reference per month): needs a cost approval before prod sets it."
  type        = bool
  default     = false
}

variable "enable_creator_insights_staging_alert" {
  description = "Create the creator insights staging budget alert (billable, ~$0.20/month; cost-approved by KK 2026-12-12). Prod turns it on."
  type        = bool
  default     = false
}

# 20 = 20,000 extra dailyStats writes a day, as much as the whole Firestore free write quota. See
# docs/runbooks/creator-insights-rollout.md for why, and when to move it.
variable "creator_insights_staged_per_day" {
  description = "Creator insights staging budget: batches of 1000 dailyStats writes per day, summed over instances and audiences, above which the staging alert fires."
  type        = number
  default     = 20
}


variable "enable_auth_failure_alert" {
  description = "Create the refused-token spike alert (accounts audit P2-8) and the auth session anomaly alert (auth Phase 4). Billable like the other alert policies (~$0.35 per metric reference per month, three references in all), so off until a cost approval. The auth_token_rejected, reauth_required, session_cut_refused, auth_revocation_refused and auth_sessions_started counters exist regardless at $0."
  type        = bool
  default     = false
}

variable "auth_token_rejected_per_10min" {
  description = "Refused ID tokens in 10 minutes, all instances and reasons, above which the refused-token alert fires."
  type        = number
  default     = 300
}

variable "auth_sessions_started_per_hour" {
  description = "New sessions seen by the api in 1 h, all instances and providers, above which the auth session anomaly alert fires. Size it from the auth_sessions_started chart before enabling the alert."
  type        = number
  default     = 500
}

variable "auth_revocation_refused_per_hour" {
  description = "Revoked tokens refused in 1 h above which the auth session anomaly alert fires. A handful is normal (a device that missed a password change)."
  type        = number
  default     = 20
}

variable "enable_notification_alerts" {
  description = "Alert on notification pipeline failures (lost events, a failing fan-out handler, an FCM send-failure burst; audit P1-12). Billable like the other alert policies (~$0.35 per metric reference per month, two references): needs a cost approval before an env sets it. The notification_pipeline metric exists regardless (free)."
  type        = bool
  default     = false
}

variable "notification_push_failure_threshold" {
  description = "FCM send failures (notification_push_failed) per 10 minutes, per FCM code, above which the notification alert opens."
  type        = number
  default     = 50
}

variable "firestore_writes_alert_per_day" {
  description = "Daily Firestore writes above which the near-quota alert fires (enable_ops_alerts). 16000 = 80% of the free 20k, the tighter Firestore quota (audit M10)."
  type        = number
  default     = 16000
}

variable "firestore_deletes_alert_per_day" {
  description = "Daily Firestore deletes above which the near-quota alert fires (enable_ops_alerts). 16000 = 80% of the free 20k (audit M10)."
  type        = number
  default     = 16000
}

variable "billing_account" {
  description = "Billing account ID (XXXXXX-XXXXXX-XXXXXX) for the monthly budget. Empty: no budget."
  type        = string
  default     = ""
}

variable "monthly_budget_amount" {
  description = "Monthly spend budget for this project, in monthly_budget_currency units, after credits. 0: no budget. Emails go to the founder channels at 5%, 25% and 100% of it, and when the month is forecast to pass it (audit H2). Budgets are free."
  type        = number
  default     = 0
}

variable "monthly_budget_currency" {
  description = "ISO 4217 code of monthly_budget_amount. It must be the billing account's own currency, or the apply fails."
  type        = string
  default     = "USD"
}

variable "enable_messaging_alerts" {
  description = "Create the two message alerts (messages plan P0.6): encrypted groups that stop or are repaired, and message calls refused in numbers. Six metric references: Google charges nothing for alerting until 2027-09-01, then $0.35 for each a month, $2.10 together, plus $0.50 per million points read (under $0.50 a month here). Needs a cost approval before an env sets it. The messaging_group_repair, messaging_stale_epoch and messaging_read_rate_limited metrics exist regardless (free)."
  type        = bool
  default     = false
}

variable "messaging_bad_commits_per_hour" {
  description = "Reports of a stored group commit that a device could not apply, in 1 h, above which the group alert fires. 0: every report. Raise it if single devices with a broken state of their own turn out to be common."
  type        = number
  default     = 0
}

variable "messaging_commits_refused_per_hour" {
  description = "Group commits refused as invalid (every reason but stale_epoch) in 1 h above which the group alert fires."
  type        = number
  default     = 5
}

variable "messaging_rejoins_per_hour" {
  description = "Devices that asked to be added to a group again in 1 h above which the group alert fires. Single ones are normal (a reinstalled app, one for each of its groups)."
  type        = number
  default     = 30
}

variable "messaging_resets_per_hour" {
  description = "Group encryption resets by admins in 1 h above which the group alert fires."
  type        = number
  default     = 3
}

variable "messaging_stale_epoch_per_hour" {
  description = "STALE_EPOCH answers in 1 h above which the refusals alert fires. Two members acting at once cause single ones. Size it from the messaging_stale_epoch metric once there is traffic."
  type        = number
  default     = 200
}

variable "messaging_read_429_per_10min" {
  description = "Message reads refused by the per-minute read limit in 10 minutes above which the refusals alert fires."
  type        = number
  default     = 60
}
