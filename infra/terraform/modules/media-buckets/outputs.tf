output "upload_bucket_name" {
  value = google_storage_bucket.upload.name
}

output "media_bucket_name" {
  value = google_storage_bucket.media.name
}

output "media_bucket_public_url" {
  value = "https://storage.googleapis.com/${google_storage_bucket.media.name}"
}

output "exports_bucket_name" {
  value = google_storage_bucket.exports.name
}

output "chat_media_bucket_name" {
  value = google_storage_bucket.chat_media.name
}
