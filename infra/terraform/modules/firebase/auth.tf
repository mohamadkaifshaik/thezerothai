// Firebase Authentication / Identity Platform project config (auth audit P1-3). Until this file, every sign-in setting
// lived only in the console. Managing this resource upgrades the project to Firebase Authentication with Identity
// Platform (approved by the owner 2026-12-15; free up to 50k MAU for email and social sign-in). Each env imports the
// existing config (import_identity_platform.tf), so the first apply changes only what differs below.
//
// What this does NOT manage, and why:
//   - Google and Apple provider configs: they hold OAuth client secrets, which would land in state. They stay in the
//     console.
//   - The password policy and email enumeration protection: google-beta 8.12's google_identity_platform_config has no
//     fields for them. scripts/auth/auth-policy.sh sets and checks them through the Identity Toolkit admin API, and CI
//     runs its offline self-test.
//
// PLAN FIRST: authorized_domains REPLACES the console list (it is the OAuth redirect allowlist for web sign-in). Compare
// the plan with Authentication > Settings > Authorized domains before applying.

locals {
  auth_authorized_domains = distinct(concat(
    [
      "${var.project_id}.firebaseapp.com",
      "${var.project_id}.web.app",
      "${var.hosting_site_id}.firebaseapp.com",
      "${var.hosting_site_id}.web.app",
    ],
    keys(var.custom_domains),
    var.auth_extra_authorized_domains,
  ))
}

resource "google_identity_platform_config" "default" {
  provider = google-beta
  project  = var.project_id

  authorized_domains = local.auth_authorized_domains

  sign_in {
    // One account per email: a second provider with the same email links instead of creating a duplicate.
    allow_duplicate_emails = false

    email {
      enabled           = true
      password_required = true // email + password; no passwordless email links
    }
    // The app offers no phone sign-in and no anonymous accounts (anonymous exists only on the local Auth emulator).
    phone_number {
      enabled = false
    }
    anonymous {
      enabled = false
    }
  }

  // Identity Platform request logging writes every sign-in, failure and password-reset request to Cloud Logging. The
  // entries carry email addresses, so it stays off unless an env opts in (auth audit P2-5 has the PII-safe API-side
  // alternative, auth_event=session_started).
  monitoring {
    request_logging {
      enabled = var.auth_request_logging
    }
  }

  depends_on = [google_firebase_project.default]
}

// App Check on the Identity Toolkit endpoints (sign-in, sign-up, password reset). UNENFORCED only records metrics.
// Turn it to ENFORCED per env after the App Check metrics show verified traffic from every client (web reCAPTCHA
// Enterprise, Play Integrity, App Attest); enforcing early locks out every client without a valid token.
resource "google_firebase_app_check_service_config" "identitytoolkit" {
  provider         = google-beta
  project          = var.project_id
  service_id       = "identitytoolkit.googleapis.com"
  enforcement_mode = var.auth_app_check_enforcement

  depends_on = [google_firebase_project.default]
}
