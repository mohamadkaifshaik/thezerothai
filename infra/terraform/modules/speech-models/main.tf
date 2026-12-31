// The model files of speech to text on the device (app/rust_asr, docs/design/ON_DEVICE_SPEECH.md). The app downloads a
// language from here when a person asks for it, and checks it against a hash built into the app.
//
// Public, unlike every other bucket: the files are open-source models anyone can get from their authors, nothing of a
// user is ever here, and a signed link would need an RPC for nothing. A module of its own, so that no rule for the media
// buckets has to make an exception.
//
// Cost: storage is under a dollar a year; a download is about 35 MB of egress. The bucket is in the US region of the
// media buckets, whose Always Free egress covers the first downloads of a month. If somebody downloads in a loop, set
// `public = false` and apply: the app then says "Couldn't download it", and everything already downloaded goes on working.

resource "google_storage_bucket" "models" {
  #checkov:skip=CKV_GCP_114:Public on purpose: open-source model files, nothing of a user (see above)
  project                     = var.project_id
  name                        = "${var.project_id}-speech-models" # the app builds this name (app/lib/app/speech_wiring.dart)
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = false

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  # The web app reads them with fetch.
  cors {
    origin          = var.cors_origins
    method          = ["GET", "HEAD"]
    response_header = ["Content-Type"]
    max_age_seconds = 86400
  }

  labels = var.labels
}

resource "google_storage_bucket_iam_member" "read" {
  #checkov:skip=CKV_GCP_28:Public on purpose: open-source model files, nothing of a user (see above)
  count  = var.public ? 1 : 0
  bucket = google_storage_bucket.models.name
  role   = "roles/storage.legacyObjectReader" # an object by its name; no listing
  member = "allUsers"
}
