variable "project_id" {
  type = string
}

variable "env" {
  type = string
}

variable "region" {
  type = string
}

variable "service_name" {
  type    = string
  default = "media-screen"
}

variable "image" {
  description = "Initial image (the API's). Later deploys set the digest; Terraform ignores it after create."
  type        = string
}

variable "upload_bucket_name" {
  description = "The private media upload bucket, read only."
  type        = string
}

variable "api_service_account_email" {
  description = "The API's runtime service account: the only invoker."
  type        = string
}

variable "ci_deploy_service_account_email" {
  description = "The GitHub Actions deployer, which deploys revisions of this service."
  type        = string
}

variable "max_instance_count" {
  description = "Hard cap on instances: at concurrency 1, the most videos checked at once. A check past it gets 429 and the app retries."
  type        = number
  default     = 3
}

variable "cpu" {
  type    = string
  default = "2"
}

variable "memory" {
  # A 96 MiB clip in /tmp (in memory), up to 128 MiB WASM memory and a 50 to 70 MiB compiled module, with room to spare.
  type    = string
  default = "2Gi"
}

variable "request_timeout_seconds" {
  description = "Longer than the API's 20 s FinalizeUpload deadline, so the API's deadline always ends a call first."
  type        = number
  default     = 30
}

variable "labels" {
  type    = map(string)
  default = {}
}
