variable "state_bucket" {
  description = "The bucket made by bootstrap"
  type        = string
}

variable "github_connection" {
  description = "The GitHub connection made by bootstrap, once a person has approved it"
  type        = string
}

variable "github_owner" {
  description = "The GitHub user or organization that owns the repositories"
  type        = string
}

variable "alert_email" {
  description = "Who hears about failed deployments, waiting approvals and nightly findings"
  type        = string
}
