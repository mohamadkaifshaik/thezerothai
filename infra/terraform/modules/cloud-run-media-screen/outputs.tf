output "url" {
  description = "The service URL: the API's MEDIA_SCREEN_URL and the ID token audience."
  value       = google_cloud_run_v2_service.media_screen.uri
}

output "service_name" {
  value = google_cloud_run_v2_service.media_screen.name
}

output "service_account_email" {
  value = google_service_account.media_screen.email
}
