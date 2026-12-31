variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "cors_origins" {
  description = "Origins of the web app that may read the files."
  type        = list(string)
}

variable "public" {
  description = "Whether the app can download at all. False is the fast way to stop the egress."
  type        = bool
  default     = true
}

variable "labels" {
  type    = map(string)
  default = {}
}
