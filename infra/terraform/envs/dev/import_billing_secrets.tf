// The RevenueCat secrets were made by hand. Listed here, Terraform manages the containers and who may read them; the values stay out of it
// (gcloud secrets versions add). The names are the part before the colon in the deploy's REVENUECAT_*_REF variables.
//
// The import takes over the existing secret, so a name that does not exist yet stops the plan: create it first. A plan that would
// replace one, and lose its versions, stops too (prevent_destroy in modules/secrets).

variable "billing_secret_ids" {
  description = "Short names of the RevenueCat secrets in Secret Manager (API key, webhook authorization, webhook signing secret). Set in terraform.tfvars; the names are not secret."
  type        = list(string)
  default     = []
  validation {
    condition     = alltrue([for s in var.billing_secret_ids : can(regex("^[A-Za-z0-9_-]{1,255}$", s))])
    error_message = "Use the short name only: no project, no path, no version."
  }
}

import {
  for_each = toset(var.billing_secret_ids)
  to       = module.secrets.google_secret_manager_secret.secrets[each.key]
  id       = "projects/${var.project_id}/secrets/${each.key}"
}
