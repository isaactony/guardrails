# Made once by a person, before everything else. The bucket that remembers what Terraform has built, and the link to GitHub.
terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = { Service = "guardrails", Environment = "production", Owner = "platform-team" }
  }
}

resource "aws_s3_bucket" "state" {
  bucket_prefix = "guardrails-state-"
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Sid       = "EncryptedConnectionsOnly"
    Effect    = "Deny"
    Principal = "*"
    Action    = "s3:*"
    Resource  = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
    Condition = { Bool = { "aws:SecureTransport" = "false" } }
  }] })
}

# A person has to approve this in the AWS console before it works.
resource "aws_codestarconnections_connection" "github" {
  name          = "guardrails-github"
  provider_type = "GitHub"
}

output "state_bucket" {
  value = aws_s3_bucket.state.id
}

output "github_connection" {
  value = aws_codestarconnections_connection.github.arn
}
