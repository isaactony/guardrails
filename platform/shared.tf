# What every service's pipeline shares. The bucket that carries plans between steps, and the alerts.
resource "aws_s3_bucket" "artifacts" {
  bucket_prefix = "guardrails-artifacts-"
  force_destroy = true # nothing here is needed after a deployment
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    id     = "delete-old-plans"
    status = "Enabled"
    filter {}
    expiration {
      days = 30
    }
  }
}

resource "aws_s3_bucket_policy" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Sid       = "EncryptedConnectionsOnly"
    Effect    = "Deny"
    Principal = "*"
    Action    = "s3:*"
    Resource  = [aws_s3_bucket.artifacts.arn, "${aws_s3_bucket.artifacts.arn}/*"]
    Condition = { Bool = { "aws:SecureTransport" = "false" } }
  }] })
}

resource "aws_sns_topic" "alerts" {
  name = "guardrails-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_sns_topic_policy" "alerts" {
  arn = aws_sns_topic.alerts.arn
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Allow"
    Action    = "sns:Publish"
    Principal = { Service = "events.amazonaws.com" }
    Resource  = aws_sns_topic.alerts.arn
    Condition = { ArnLike = { "aws:SourceArn" = "arn:aws:events:${local.region}:${local.account}:rule/guardrails-*" } }
  }] })
}

# The most any role made by a service may ever do, even if a rule misses something.
resource "aws_iam_policy" "service_limit" {
  name        = "guardrails-service-limit"
  description = "The outer limit for roles that services create"
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    {
      Effect   = "Allow"
      Action   = ["s3:*", "dynamodb:*", "sqs:*", "sns:*", "logs:*", "cloudwatch:PutMetricData", "xray:Put*"]
      Resource = "*"
    },
    {
      Effect   = "Deny"
      Action   = "*"
      Resource = ["arn:aws:s3:::guardrails-*", "arn:aws:sns:*:*:guardrails-*", "arn:aws:logs:*:*:log-group:/guardrails/*"]
    },
  ] })
}
