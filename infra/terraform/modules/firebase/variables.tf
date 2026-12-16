variable "project_id" {
  type = string
}

variable "env" {
  type = string
}

variable "android_package_name" {
  type    = string
  default = "ai.thezeroth.app"
}

variable "ios_bundle_id" {
  type    = string
  default = "ai.thezeroth.app"
}

variable "hosting_site_id" {
  description = "Firebase Hosting site ID. Must be globally unique across all Firebase projects."
  type        = string
}

variable "custom_domains" {
  description = "Custom domains for the Hosting site: domain => { redirect_to = null (serve the site) or another domain to 301 to }."
  type = map(object({
    redirect_to = optional(string)
  }))
  default = {}
}

variable "android_sha1_hashes" {
  description = "Signing-key SHA-1 fingerprints registered on the Android app. Null leaves the field unmanaged; a list replaces what Firebase holds, so it must name every key in use."
  type        = list(string)
  default     = null
}

variable "android_sha256_hashes" {
  description = "Signing-key SHA-256 fingerprints registered on the Android app. Same rules as android_sha1_hashes."
  type        = list(string)
  default     = null
}

variable "auth_extra_authorized_domains" {
  description = "Authorized domains for Firebase Auth beyond the project's default domains and custom_domains (e.g. localhost in dev). Prod should need none."
  type        = list(string)
  default     = []
}

variable "auth_app_check_enforcement" {
  description = "App Check enforcement for identitytoolkit.googleapis.com: UNENFORCED (metrics only) or ENFORCED."
  type        = string
  default     = "UNENFORCED"
  validation {
    condition     = contains(["UNENFORCED", "ENFORCED"], var.auth_app_check_enforcement)
    error_message = "auth_app_check_enforcement must be UNENFORCED or ENFORCED."
  }
}

variable "auth_request_logging" {
  description = "Identity Platform request logging (every auth request to Cloud Logging, including email addresses). Off by default for PII."
  type        = bool
  default     = false
}
