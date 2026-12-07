variable "project_id" {
  type = string
}

variable "env" {
  description = "Environment name, e.g. \"dev\" or \"prod\"."
  type        = string
}

variable "github_repo" {
  description = "GitHub repo allowed to federate, as \"owner/name\" (e.g. \"acme/thezerothai\")."
  type        = string
}

variable "deploy_ref_condition" {
  description = <<-EOT
    CEL fragment (no surrounding parens) that, together with the repository
    check, gates who can mint a deploy token for this env. Examples:
      dev:  "assertion.ref == 'refs/heads/main'"
      prod: "assertion.ref.startsWith('refs/tags/v')"
  EOT
  type        = string
}

variable "deploy_ref_description" {
  description = "Human-readable summary of deploy_ref_condition, for the WIF provider display name."
  type        = string
  default     = "restricted ref"
}

variable "deploy_extra_conditions" {
  description = <<-EOT
    Additional CEL fragments ANDed into the deploy WIF provider's attribute_condition, beyond the
    repository + ref checks. Use this to pin `assertion.job_workflow_ref` (so only an exact
    workflow file — not a modified copy on some other ref — can mint a token) and
    `assertion.environment` (so a token can only be minted for a job that declares the GitHub
    Environment this deploy actually uses).
    Example (prod — release-prod.yml stages a release, promote-prod.yml is the manual traffic
    promotion; both declare `environment: prod`):
      [
        "assertion.job_workflow_ref.startsWith('org/repo/.github/workflows/release-prod.yml@refs/tags/v') || assertion.job_workflow_ref.startsWith('org/repo/.github/workflows/promote-prod.yml@refs/tags/v')",
        "assertion.environment == 'prod'",
      ]
  EOT
  type        = list(string)
  default     = []
}

variable "billing_account" {
  description = "Billing account ID (XXXXXX-XXXXXX-XXXXXX); the plan SA gets billing.viewer on it."
  type        = string
}

variable "ci_deploy_can_move_ar_tags" {
  description = "Give ci-deploy artifactregistry.tags.delete (custom role arTagMover) on the api repository so it can re-point the last-good/serving tags. Needed only where promote-dev.sh runs (dev). Default false: prod's ci-deploy only reads tags (promote-prod) or creates new ones (release-prod), and tags.delete would let it de-protect the v* release tags."
  type        = bool
  default     = false
}

variable "artifact_registry_repository_id" {
  description = "Id of the `api` Artifact Registry repository (module.artifact_registry.repository_id). Only used when ci_deploy_can_move_ar_tags is true; the tag-mover role is bound on this repository only."
  type        = string
  default     = ""
}

variable "artifact_registry_location" {
  description = "Location of that repository (the same region the artifact-registry module uses). Only used when ci_deploy_can_move_ar_tags is true."
  type        = string
  default     = ""
}

variable "tfstate_bucket" {
  description = "Optional GCS bucket name holding Terraform remote state (e.g. \"dzeroth-tfstate\"). When set, binds roles/storage.objectViewer for tf-plan with an IAM condition scoped strictly to thezerothai/<env>/ so one environment's plan SA cannot read another environment's state (M17). Leave empty when the state bucket lives in another project that this env's plan SA cannot inspect."
  type        = string
  default     = ""
}
