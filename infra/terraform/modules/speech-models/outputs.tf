output "bucket_name" {
  description = "What scripts/asr/publish-models.sh takes."
  value       = google_storage_bucket.models.name
}
