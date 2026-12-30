# The receipts service. A new service needs a file like this one, and nothing else changes.
module "receipts" {
  source            = "./service"
  name              = "receipts"
  repository        = "${var.github_owner}/receipts-service"
  github_connection = var.github_connection
  state_bucket      = var.state_bucket
  artifact_bucket   = aws_s3_bucket.artifacts.id
  checker           = { image = "${aws_ecr_repository.checker.repository_url}:current", repository_arn = aws_ecr_repository.checker.arn }
  alerts_topic      = aws_sns_topic.alerts.arn
  service_limit     = aws_iam_policy.service_limit.arn

  # What Terraform needs to read to make a plan. No receipt files and no secrets.
  read = {
    actions = [
      "s3:GetBucket*", "s3:GetEncryptionConfiguration", "s3:GetLifecycleConfiguration", "s3:GetReplicationConfiguration",
      "s3:GetAccelerateConfiguration", "s3:ListBucket", "s3:ListTagsForResource", "dynamodb:Describe*", "dynamodb:ListTagsOfResource",
    ]
    resources = ["arn:aws:s3:::receipts-*", "arn:aws:dynamodb:${local.region}:${local.account}:table/receipts-*"]
  }

  # What it may change, one environment at a time.
  change = {
    for environment in ["staging", "production"] : environment => {
      actions = [
        "s3:CreateBucket", "s3:DeleteBucket", "s3:DeleteBucketPolicy", "s3:PutBucket*", "s3:PutLifecycleConfiguration", "s3:PutEncryptionConfiguration",
        "s3:TagResource", "s3:UntagResource",
        "dynamodb:CreateTable", "dynamodb:DeleteTable", "dynamodb:UpdateTable", "dynamodb:UpdateContinuousBackups", "dynamodb:TagResource", "dynamodb:UntagResource",
      ]
      resources = [
        "arn:aws:s3:::receipts-${environment}-${local.account}",
        "arn:aws:dynamodb:${local.region}:${local.account}:table/receipts-${environment}",
      ]
    }
  }
}
