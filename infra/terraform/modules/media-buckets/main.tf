// Media buckets — MUST be in a US region for GCS's Always Free storage
// allowance (5 GB-months, 5k Class A ops, 50k Class B ops, 100 GB egress).
// Two buckets:
//   upload: private, short-lived staging area for direct client PUTs via
//           V4 signed URLs; objects here are never served publicly.
//   media: private originals and thumbnails served by short-lived signed GET.
// Clients never proxy media through the API (the media rule).

resource "google_storage_bucket" "upload" {
  project                     = var.project_id
  name                        = "${var.project_id}-media-upload" # ADR-0005: exact name checked by firebase/storage.rules
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = false

  public_access_prevention = "enforced"

  # Soft delete off (the GCS default keeps a deleted object 7 more days). FinalizeUpload deletes a rejected upload, the
  # account eraser and post_delete delete what a user removed, and the lifecycle rule below sweeps the rest: each must
  # be gone when it says so, not recoverable and billed for another week. Same choice as exports and chat_media below;
  # backend/internal/media/buckets_soft_delete_test.go pins it for every bucket in this module.
  soft_delete_policy {
    retention_duration_seconds = 0
  }

  lifecycle_rule {
    condition {
      age = 2 # days — sweep abandoned/failed uploads before moderation copies them
    }
    action {
      type = "Delete"
    }
  }

  # Exact header names only: Cloud Storage does not expand "x-goog-*", so a prefix entry fails the browser preflight for
  # the signed x-goog-content-length-range header. Keep this equal to the headers objstore.SignedPutURL returns
  # (objstore_cors_test.go enforces it).
  cors {
    origin          = var.cors_origins
    method          = ["PUT", "OPTIONS"]
    response_header = ["Content-Type", "Content-MD5", "x-goog-content-length-range", "x-goog-if-generation-match"]
    max_age_seconds = 3600
  }

  labels = var.labels
}

resource "google_storage_bucket" "media" {
  project                     = var.project_id
  name                        = "${var.project_id}-media"
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = false

  # Signed reads only — writes always go through the app (moderation copies
  # the object here after SafeSearch / after the report-driven review path).
  public_access_prevention = "enforced"

  # Soft delete off: a post the user deleted, an erased account's media and a retired avatar must be gone when the
  # app deletes them (post_delete, purge, the customTime rule below), not recoverable for 7 more days. Pinned by
  # backend/internal/media/buckets_soft_delete_test.go.
  soft_delete_policy {
    retention_duration_seconds = 0
  }

  cors {
    origin          = var.cors_origins
    method          = ["GET", "HEAD"]
    response_header = ["Content-Type"]
    max_age_seconds = 3600
  }

  // Delete a replaced or removed avatar after the grace. The API's retire step sets
  // customTime on the two public objects of a retired image (nothing else in the app sets it, pinned by
  // backend/internal/media/retire_invariant_test.go) and this rule deletes them once daysSinceCustomTime reaches 1,
  // so an object goes 24-48 h after the change (lifecycle acts within about a day of the condition). Objects without a
  // customTime are never touched. Lifecycle deletes are free. Apply this rule in a project BEFORE setting
  // PROFILE_MEDIA_RETIRE there: a tagged object without the rule would outlive its TTL'd media document and escape the
  // account eraser.
  lifecycle_rule {
    condition {
      days_since_custom_time = 1
    }
    action {
      type = "Delete"
    }
  }

  lifecycle {
    prevent_destroy = true
  }

  labels = var.labels
}

// The runtime SA writes finished uploads into `upload/` and moderated copies
// into `media/`, and issues signed PUT URLs against `upload/`.
resource "google_storage_bucket_iam_member" "runtime_upload_admin" {
  bucket = google_storage_bucket.upload.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${var.runtime_service_account_email}"
}

resource "google_storage_bucket_iam_member" "runtime_media_admin" {
  bucket = google_storage_bucket.media.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${var.runtime_service_account_email}"
}

// Account-export bucket. Private, never served publicly: the API writes one export object
// per request and hands the user a short-lived V4 signed GET URL. The 7-day lifecycle matches EXPORT_RETENTION
// (168h); it lives on its own bucket so it can never touch upload/ (2 days) or media/ objects. No CORS: downloads
// are plain navigations, not XHR. Same US region as the other buckets for the GCS free tier.
resource "google_storage_bucket" "exports" {
  project                     = var.project_id
  name                        = "${var.project_id}-exports" # must equal config.go's default EXPORT_BUCKET
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = false

  public_access_prevention = "enforced"

  # Export objects hold full PII. The GCS default soft delete keeps deleted/expired objects recoverable for 7 days,
  # which would defeat the 7-day expiry and right-to-delete. Disable it (0 = off). Founder decision 2026-10-08 (M3).
  soft_delete_policy {
    retention_duration_seconds = 0
  }

  lifecycle_rule {
    condition {
      age = 7 # days; config caps EXPORT_RETENTION at 7d (MaxExportRetention), so it can never outlive this rule
    }
    action {
      type = "Delete"
    }
  }

  labels = var.labels
}

resource "google_storage_bucket_iam_member" "runtime_exports_admin" {
  bucket = google_storage_bucket.exports.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${var.runtime_service_account_email}"
}

// Encrypted chat images (messaging phase 3.7). Private, never public: the app encrypts each image with its own
// AES-256-GCM key before upload, so this bucket only ever holds ciphertext, and the key travels inside the MLS
// message. Clients PUT and GET through short-lived V4 signed URLs that the API issues to chat members only
// (backend/internal/messaging/chat_media.go). Objects are deleted 30 days after upload (KK decision 2026-12-13);
// soft delete is off so a deleted image is gone, not recoverable for 7 more days. Same US region for the free tier.
resource "google_storage_bucket" "chat_media" {
  project                     = var.project_id
  name                        = "${var.project_id}-chat-media" # must equal config.go's default CHAT_MEDIA_BUCKET
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = false

  public_access_prevention = "enforced"

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  lifecycle_rule {
    condition {
      age            = 30 # days; equals messaging.ChatMediaRetention, which the API reports to the client as delete_after
      matches_prefix = ["chat/", "archives/"]
    }
    action {
      type = "Delete"
    }
  }

  # Encrypted backups of messages (backend/internal/messaging/archives.go) wait for a person's next device for
  # messaging.BackupRetention, 180 days, and are replaced long before. The API deletes a replaced one and the account
  # eraser the rest; this rule takes what they missed.
  lifecycle_rule {
    condition {
      age            = 181
      matches_prefix = ["backups/"]
    }
    action {
      type = "Delete"
    }
  }

  # Same exact header list as the upload bucket (objstore_cors_test.go checks both): the browser sends these on the
  # signed PUT. GET serves the ciphertext download, of a large file in ranges.
  cors {
    origin          = var.cors_origins
    method          = ["PUT", "GET", "HEAD", "OPTIONS"]
    response_header = ["Content-Type", "Content-MD5", "x-goog-content-length-range", "x-goog-if-generation-match", "Range"]
    max_age_seconds = 3600
  }

  labels = var.labels
}

resource "google_storage_bucket_iam_member" "runtime_chat_media_admin" {
  bucket = google_storage_bucket.chat_media.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${var.runtime_service_account_email}"
}
