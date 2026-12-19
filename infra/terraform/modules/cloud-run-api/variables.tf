variable "project_id" {
  type = string
}

variable "env" {
  type = string

  validation {
    condition     = contains(["dev", "prod"], var.env)
    error_message = "env must be dev or prod (the API refuses to start with any other ENV)."
  }
}

variable "region" {
  type    = string
  default = "asia-south1"
}

variable "service_name" {
  type    = string
  default = "api"
}

variable "runtime_service_account_email" {
  type = string
}

variable "pubsub_push_service_account_email" {
  type = string
}

variable "image" {
  description = <<-EOT
    Container image to deploy. On first `apply` (before CI has ever built
    anything) use a placeholder public image so the service can be created;
    CI overwrites this with real revisions afterwards (ignored by lifecycle).
  EOT
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "max_instance_count" {
  description = "Hard cap on concurrent instances — cost + blast-radius cap. Changing this needs a PR note with cost impact."
  type        = number
  # 6 (was 3): each instance screens one GIF or video at a time, so at the
  # cap uploads queue behind each other. This raises the ceiling for bursts;
  # request-based billing charges instances while they serve (and start and
  # stop), so steady work costs about the same, a burst may cost more.
  default = 6
}

variable "concurrency" {
  type    = number
  default = 80
}

variable "cpu" {
  type    = string
  default = "1"
}

variable "memory" {
  type = string
  # 1Gi (was 512Mi): dev ran out at 512Mi while screening a phone video
  # (528 MiB used, 2026-12-03); the WASM ffmpeg decoder sits beside image
  # decodes at concurrency 80. With 1 vCPU the request-based
  # free tier's 180,000 vCPU-seconds run out before its 360,000 GiB-seconds
  # even at 1Gi. Not free: an idle minimum instance (prod credit mode,
  # ADR-0022) is billed for twice the memory.
  default = "1Gi"
}

variable "request_timeout_seconds" {
  type    = number
  default = 30
}

variable "container_port" {
  type    = number
  default = 8080
}

variable "degraded_mode" {
  description = "off | readonly | nomedia —"
  type        = string
  default     = "off"

  validation {
    condition     = contains(["off", "readonly", "nomedia"], var.degraded_mode)
    error_message = "degraded_mode must be one of: off, readonly, nomedia."
  }
}

variable "app_check_mode" {
  description = "enforce | monitor — ADR-0006: monitor in both envs for now. Passed through as APP_CHECK_MODE."
  type        = string
  default     = "monitor"

  validation {
    condition     = contains(["enforce", "monitor"], var.app_check_mode)
    error_message = "app_check_mode must be one of: enforce, monitor."
  }
}

variable "internal_oidc_audience" {
  description = <<-EOT
    Audience Go verifies on incoming Pub/Sub push / Cloud Scheduler OIDC tokens for /internal/*
    (ADR-0006 §5). Must be the SAME value the pubsub and scheduler modules use as the OIDC
    `audience` — compute it once in the root module (e.g. the deterministic
    `https://<service>-<project_number>.<region>.run.app` URL from the project number) and pass it
    here AND to those modules, never `module.cloud_run_api.url` (that would be a dependency cycle:
    this module's own env var can't depend on this module's own output).
  EOT
  type        = string
}

variable "internal_oidc_allowed_emails" {
  description = "Service account emails allowed to call /internal/* (pubsub-push SA, + scheduler SA if different). Joined with commas into INTERNAL_OIDC_ALLOWED_EMAILS."
  type        = list(string)
  default     = []
}

variable "secret_env_vars" {
  description = <<-EOT
    Env vars sourced from Secret Manager via `value_source.secret_key_ref` (no volume mount needed).
    Each secret must already exist (see the `secrets` module) and grant this service's runtime SA
    `roles/secretmanager.secretAccessor` on that specific secret.
  EOT
  type = list(object({
    name    = string
    secret  = string # Secret Manager secret ID (short name, not the full resource path)
    version = optional(string, "latest")
  }))
  default = []
}

variable "extra_env_vars" {
  description = "Additional plain (non-secret) env vars as a list of {name, value}."
  type = list(object({
    name  = string
    value = string
  }))
  default = []
}

variable "labels" {
  type    = map(string)
  default = {}
}

variable "min_instance_count" {
  description = <<-EOT
    SERVICE-level minimum instances (ADR-0022). 0 = scale to zero (Stage 0, the only value allowed without an ADR).
    1 = no cold start on the first instance, about INR 936/month idle at 512Mi (the memory share roughly doubles at 1Gi, not re-priced here), credit mode only until credit_mode_until.
    Never set a revision-level minimum: it warms every tagged revision. Changing it needs a PR note with the cost impact.
  EOT
  type        = number
  default     = 0

  validation {
    condition     = var.min_instance_count >= 0 && var.min_instance_count <= 1 && floor(var.min_instance_count) == var.min_instance_count
    error_message = "min_instance_count must be 0 or 1 (ADR-0022 allows at most one service-level instance)."
  }
}

variable "credit_mode_until" {
  description = "RFC 3339 instant after which a non-zero min_instance_count fails the plan (ADR-0022: heavy items off 2026-12-22). Local-plan guard only; the CI until: check is the committed one."
  type        = string
  default     = "2026-12-22T00:00:00Z"

  validation {
    condition     = can(timecmp(var.credit_mode_until, "2026-01-01T00:00:00Z"))
    error_message = "credit_mode_until must be an RFC 3339 timestamp such as 2026-12-22T00:00:00Z."
  }
}

variable "preserve_deployed_billing_env" {
  description = <<-EOT
    Carry the serving revision's BILLING_* and REVENUECAT_* env vars and secret references (set by the promotion
    scripts, not by Terraform) through every plan, so an apply never strips billing. Reads the live service, so set it
    false only for the first apply that creates the service.
  EOT
  type        = bool
  default     = false
}
