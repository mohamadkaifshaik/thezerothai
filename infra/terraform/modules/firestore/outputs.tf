output "database_name" {
  description = "Firestore database name (always \"(default)\" at Stage 0)."
  value       = google_firestore_database.default.name
}

output "location" {
  value = google_firestore_database.default.location_id
}

output "ttl_collections" {
  description = "Collection-group ids with a TTL policy in this module (ttl_fields), for rollout guards such as the dailyStats TTL before FEATURE_CREATOR_INSIGHTS leaves off."
  value       = sort(distinct([for f in values(var.ttl_fields) : f.collection]))
}
