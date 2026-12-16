// One-time `import` of the existing Firebase Auth / Identity Platform config and the Identity Toolkit App Check
// setting (auth audit P1-3), so the first apply adopts them instead of trying to create them. Safe to keep: Terraform
// skips an import whose resource is already in state.

import {
  to = module.firebase.google_identity_platform_config.default
  id = "projects/${var.project_id}/config"
}

import {
  to = module.firebase.google_firebase_app_check_service_config.identitytoolkit
  id = "projects/${var.project_id}/services/identitytoolkit.googleapis.com"
}
