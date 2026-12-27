// Cloud Run v2 service `media-screen`: builds GIF and video contact sheets for the API (plan 2026-12-10), so the
// ffmpeg WASM decoder and the GIF sampler never share the API's CPU. The same image as `api`, run with the
// `media-screen` argument (backend/cmd/api/media_screen.go).
// Private: no public invoker; only the API's runtime service account may call it, with a Google ID token. It reads the
// private upload bucket and nothing else: no Firestore, no Vision, no secrets.
// Request-based billing, min 0 (scales to zero), max 3, 2 vCPU / 2Gi, concurrency 1 (one video per instance), 30 s.

resource "google_service_account" "media_screen" {
  project      = var.project_id
  account_id   = "media-screen"
  display_name = "Cloud Run media-screen runtime (${var.env})"
}

resource "google_cloud_run_v2_service" "media_screen" {
  project  = var.project_id
  name     = var.service_name
  location = var.region
  # Reached at its run.app URL from the API (no VPC); IAM, not the network, keeps it private.
  ingress = "INGRESS_TRAFFIC_ALL"

  template {
    service_account                  = google_service_account.media_screen.email
    timeout                          = "${var.request_timeout_seconds}s"
    max_instance_request_concurrency = 1

    scaling {
      min_instance_count = 0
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
        container_port = 8080
      }

      env {
        name  = "GOOGLE_CLOUD_PROJECT"
        value = var.project_id
      }
      env {
        name  = "MEDIA_UPLOAD_BUCKET"
        value = var.upload_bucket_name
      }
      // The Go heap's soft limit in the 2 GiB instance: the rest is for what the runtime does not count, the 96 MiB clip in
      // /tmp (in memory), the WASM memory (up to 128 MiB) and the compiled module (50 to 70 MiB).
      env {
        name  = "GOMEMLIMIT"
        value = "1500MiB"
      }

      // The process compiles ffmpeg before it listens, so /health answers only on an instance that can build a sheet.
      // Up to 40 s (20 x 2 s) for the compile, which takes about 8 s on one vCPU.
      startup_probe {
        http_get {
          path = "/health"
        }
        initial_delay_seconds = 0
        period_seconds        = 2
        failure_threshold     = 20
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
    // The deploy workflows set the image (the API's digest); Terraform owns the shape and the caps.
    ignore_changes = [
      template[0].containers[0].image,
      traffic,
      client,
      client_version,
    ]
  }
}

// Read only, and only the private upload bucket: the object the API names, pinned to its verified generation.
resource "google_storage_bucket_iam_member" "upload_reader" {
  bucket = var.upload_bucket_name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.media_screen.email}"
}

// The API's runtime service account is the only invoker.
resource "google_cloud_run_v2_service_iam_member" "api_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.media_screen.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${var.api_service_account_email}"
}

// The deployer must act as this service's runtime account to deploy a revision (the same grant it has on api-runtime).
resource "google_service_account_iam_member" "ci_deploy_actas" {
  service_account_id = google_service_account.media_screen.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${var.ci_deploy_service_account_email}"
}
