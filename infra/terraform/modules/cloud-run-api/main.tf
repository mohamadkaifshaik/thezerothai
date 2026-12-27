// Cloud Run v2 service `api` — the entire backend modular monolith.
// Request-based billing only: min 0 (scales to zero; the only exception is the credit mode, a
// SERVICE-level min 1 in prod until 2026-12-22, carried on the caller's line by a `# cost-approved: ADR-0022`
// marker with its until date), max 6 (cost cap + blast-radius cap), 1 vCPU / 1Gi, CPU allocated only during requests,
// concurrency 80, 30s timeout. Public invoker: authn is Firebase ID tokens
// checked in Go, not IAM — this is what lets us skip a load balancer/IAP.

resource "google_cloud_run_v2_service" "api" {
  project  = var.project_id
  name     = var.service_name
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"

  # Credit mode: SERVICE-level minimum instances, never revision-level. A revision-level minimum starts
  # every revision that holds a traffic tag (prod tags `candidate`) and keeps it warm; a service-level minimum is split
  # across the revisions that are in the traffic split (Cloud Run min-instances doc, "Apply minimum instances at
  # service-level versus revision-level"). Default 0 = Stage 0 (scale to zero): cost-guard blocks raising it
  # without `# cost-approved: ADR-NNNN`, and the caller carries that marker on the line that passes a non-zero value.
  scaling {
    min_instance_count = var.min_instance_count
  }

  template {
    service_account = var.runtime_service_account_email
    timeout         = "${var.request_timeout_seconds}s"

    max_instance_request_concurrency = var.concurrency

    scaling {
      min_instance_count = 0 # revision-level: stays 0 (see the service-level scaling block above)
      max_instance_count = var.max_instance_count
    }

    containers {
      image = var.image

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      ports {
        container_port = var.container_port
      }

      dynamic "env" {
        for_each = concat(local.env_vars, local.deployed_billing_plain)
        content {
          name  = env.value.name
          value = env.value.value
        }
      }

      // Secret Manager-backed env vars (e.g. CURSOR_HMAC_KEY) — resolved by the
      // runtime service account at container start, never written to state as
      // plaintext, never a Terraform diff when the secret value rotates.
      dynamic "env" {
        for_each = concat(var.secret_env_vars, local.deployed_billing_secrets)
        content {
          name = env.value.name
          value_source {
            secret_key_ref {
              secret  = env.value.secret
              version = env.value.version
            }
          }
        }
      }

      startup_probe {
        http_get {
          path = "/health"
        }
        initial_delay_seconds = 0
        period_seconds        = 2
        failure_threshold     = 5
        timeout_seconds       = 2
      }

      liveness_probe {
        http_get {
          path = "/health"
        }
        period_seconds = 10
      }
    }
  }

  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }

  labels = var.labels

  lifecycle {
    precondition {
      condition     = length(local.exposed_billing_secrets) == 0
      error_message = "The deployed service holds ${join(", ", local.exposed_billing_secrets)} as plain text. Rotate it, store it in Secret Manager and release with the *_REF variables (scripts/promotion/billing), before any plan or apply."
    }

    # Local-plan guard only: CI plans prod with the variables.tf defaults (min 0), so it never fires there.
    precondition {
      condition     = var.min_instance_count == 0 || timecmp(plantimestamp(), var.credit_mode_until) < 0
      error_message = "Service-level min_instance_count > 0 is only allowed until credit_mode_until (ADR-0022, 2026-12-22). Set min_instance_count back to 0."
    }

    ignore_changes = [
      # Deploys happen via `gcloud run deploy` / `google-github-actions/deploy-cloudrun`
      # in CI; Terraform owns shape/caps, not the
      # image digest or the live traffic split (tagged-revision rollouts).
      template[0].containers[0].image,
      # `template[0].revision` is deliberately NOT ignored. Deploys name revisions (prod since the release workflow's
      # `--no-traffic --tag`; dev since the promotion pipeline), and Terraform never does. An ignored attribute is
      # re-sent from state on every update, so the latest name (e.g. api-00190-lot) was sent again with a changed
      # template and Cloud Run answered 409 "Revision named ... with different configuration already exists",
      # blocking every env-var or cap change. Unignored, the config value (null) is sent and Cloud Run names the
      # new revision itself. Trade-off: a plan with no other change still shows `revision -> null`, and applying it
      # would create a revision, so apply only together with a real change (or skip it).
      traffic,
      # Service-level `scaling` is managed for credit mode (it used to be ignored because it was unset and the API echoed
      # zero defaults back). min/max/manual_instance_count are Optional+Computed, so the echoed values cause no diff;
      # scaling_mode is Optional only, so it stays ignored in case the API echoes a mode string (UNVERIFIED until a plan).
      scaling[0].scaling_mode,
      # Stamped by every `gcloud run deploy` (client = "gcloud"); pure metadata, would show as drift forever.
      client,
      client_version,
    ]
  }
}

// Exact shared env contract (see the deploy workflows):
// ENV, FIREBASE_PROJECT_ID, DEGRADED_MODE, APP_CHECK_MODE, INTERNAL_OIDC_AUDIENCE,
// INTERNAL_OIDC_ALLOWED_EMAILS, plus CURSOR_HMAC_KEY via secret_env_vars above and
// any module-specific plain vars via extra_env_vars (e.g. MEDIA_UPLOAD_BUCKET).
// No GCP_PROJECT_ID: backend/pkg/platform/config reads FIREBASE_PROJECT_ID /
// GOOGLE_CLOUD_PROJECT / GCP_PROJECT, and nothing reads GCP_PROJECT_ID.
locals {
  env_vars = concat(
    [
      { name = "ENV", value = var.env },
      { name = "FIREBASE_PROJECT_ID", value = var.project_id },
      { name = "DEGRADED_MODE", value = var.degraded_mode },
      { name = "APP_CHECK_MODE", value = var.app_check_mode },
      { name = "INTERNAL_OIDC_AUDIENCE", value = var.internal_oidc_audience },
      { name = "INTERNAL_OIDC_ALLOWED_EMAILS", value = join(",", var.internal_oidc_allowed_emails) },
      { name = "GOMEMLIMIT", value = "850MiB" },
    ],
    var.extra_env_vars,
  )
}

// Billing settings belong to the deploy, not to Terraform (Premium audit P1-1). The promotion scripts add BILLING_* and
// REVENUECAT_* env vars and secret references to a new revision (scripts/promotion/billing/billing-config.sh), and the
// env blocks above are not in ignore_changes, so an apply used to plan their removal: billing status, article publishing
// and the RevenueCat webhook all stopped until the next release. With preserve_deployed_billing_env, the plan reads the
// serving service and carries every such variable it does not manage itself (dev's BILLING_DEV_PLUS_UIDS stays
// Terraform's) through unchanged, so an apply neither removes nor rewrites them. To take billing out, set
// the deploy's BILLING_CONFIG_ENABLED to false and release (scripts/promotion/billing/billing-config.sh).
data "google_cloud_run_v2_service" "deployed" {
  count    = var.preserve_deployed_billing_env ? 1 : 0
  project  = var.project_id
  name     = var.service_name
  location = var.region
}

locals {
  managed_env_names = toset(concat([for e in local.env_vars : e.name], [for e in var.secret_env_vars : e.name]))

  deployed_billing_env = [
    for e in try(data.google_cloud_run_v2_service.deployed[0].template[0].containers[0].env, []) : e
    if can(regex("^(BILLING_|REVENUECAT_)", e.name)) && !contains(local.managed_env_names, e.name)
  ]

  deployed_billing_plain = [
    for e in local.deployed_billing_env : { name = e.name, value = try(e.value, "") }
    if length(try(e.value_source[0].secret_key_ref, [])) == 0
  ]

  // These must be Secret Manager references. As plain values the lines above would write them into the state and every plan.
  exposed_billing_secrets = [
    for e in local.deployed_billing_plain : e.name
    if contains(["REVENUECAT_SECRET_API_KEY", "REVENUECAT_WEBHOOK_AUTHORIZATION", "REVENUECAT_WEBHOOK_SIGNING_SECRET"], e.name)
  ]

  deployed_billing_secrets = [
    for e in local.deployed_billing_env : {
      name    = e.name
      secret  = e.value_source[0].secret_key_ref[0].secret
      version = e.value_source[0].secret_key_ref[0].version
    }
    if length(try(e.value_source[0].secret_key_ref, [])) > 0
  ]
}

// Public invoker — see comment above. Abuse is bounded by App Check +
// per-user quotas in Firestore + max-instances, not IAM.
resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.api.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

// The Pub/Sub + Scheduler push identity may call the service (Go code
// enforces that only `/internal/*` accepts it and verifies the OIDC token's
// audience/issuer/service-account itself; this grant is just "can invoke").
resource "google_cloud_run_v2_service_iam_member" "pubsub_push_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.api.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${var.pubsub_push_service_account_email}"
}
