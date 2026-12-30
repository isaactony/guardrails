variable "name" { type = string }

variable "repository" {
  description = "The GitHub repository, as owner/name"
  type        = string
}

variable "github_connection" { type = string }

variable "state_bucket" { type = string }

variable "artifact_bucket" { type = string }

variable "checker" {
  description = "The checker image, and the repository it is pulled from"
  type        = object({ image = string, repository_arn = string })
}

variable "alerts_topic" { type = string }

variable "service_limit" {
  description = "The permissions boundary that the service's roles must carry"
  type        = string
}

variable "read" {
  description = "What Terraform reads to make a plan"
  type        = object({ actions = list(string), resources = list(string) })
}

variable "change" {
  description = "What each environment's deployment may change"
  type        = map(object({ actions = list(string), resources = list(string) }))
}

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account = data.aws_caller_identity.current.account_id
  region  = data.aws_region.current.region
  prefix  = "guardrails-${var.name}"
}
