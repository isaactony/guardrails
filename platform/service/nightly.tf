resource "aws_scheduler_schedule" "nightly" {
  name                         = "${local.prefix}-nightly"
  schedule_expression          = "cron(0 2 * * ? *)"
  schedule_expression_timezone = "Africa/Nairobi"
  flexible_time_window {
    mode = "OFF"
  }
  target {
    arn      = "arn:aws:scheduler:::aws-sdk:codebuild:startBuild"
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ ProjectName = aws_codebuild_project.job["nightly"].name })
  }
}

resource "aws_iam_role" "scheduler" {
  name = "${local.prefix}-scheduler"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Allow"
    Action    = "sts:AssumeRole"
    Principal = { Service = "scheduler.amazonaws.com" }
    Condition = { StringEquals = { "aws:SourceAccount" = local.account } }
  }] })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "start"
  role = aws_iam_role.scheduler.name
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect   = "Allow"
    Action   = "codebuild:StartBuild"
    Resource = aws_codebuild_project.job["nightly"].arn
  }] })
}

# An email when the nightly check finds something or a deployment stops.
resource "aws_cloudwatch_event_rule" "nightly_failed" {
  name = "${local.prefix}-nightly-failed"
  event_pattern = jsonencode({
    source        = ["aws.codebuild"]
    "detail-type" = ["CodeBuild Build State Change"]
    detail        = { "project-name" = ["${local.prefix}-nightly"], "build-status" = ["FAILED", "FAULT", "TIMED_OUT"] }
  })
}

resource "aws_cloudwatch_event_target" "nightly_failed" {
  rule = aws_cloudwatch_event_rule.nightly_failed.name
  arn  = var.alerts_topic
  input_transformer {
    input_paths    = { logs = "$.detail.additional-information.logs.deep-link" }
    input_template = "\"The nightly check of ${var.name} found a problem. Read what it found at <logs>\""
  }
}

resource "aws_cloudwatch_event_rule" "deployment_failed" {
  name = "${local.prefix}-deployment-failed"
  event_pattern = jsonencode({
    source        = ["aws.codepipeline"]
    "detail-type" = ["CodePipeline Pipeline Execution State Change"]
    detail        = { pipeline = [local.prefix], state = ["FAILED"] }
  })
}

resource "aws_cloudwatch_event_target" "deployment_failed" {
  rule = aws_cloudwatch_event_rule.deployment_failed.name
  arn  = var.alerts_topic
  input_transformer {
    input_paths    = { run = "$.detail.execution-id" }
    input_template = "\"A deployment of ${var.name} stopped. Look for run <run> in the ${local.prefix} pipeline.\""
  }
}
