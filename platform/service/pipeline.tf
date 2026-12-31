# Runs after a merge. Staging goes first, and production waits for a person.
resource "aws_codepipeline" "this" {
  name           = local.prefix
  role_arn       = aws_iam_role.pipeline.arn
  pipeline_type  = "V2"
  execution_mode = "QUEUED" # one deployment at a time, in order

  artifact_store {
    type     = "S3"
    location = var.artifact_bucket
  }

  stage {
    name = "Source"
    action {
      name             = "Merge"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      namespace        = "source"
      output_artifacts = ["code"]
      configuration = {
        ConnectionArn    = var.github_connection
        FullRepositoryId = var.repository
        BranchName       = "main"
      }
    }
  }

  dynamic "stage" {
    for_each = ["staging", "production"]
    iterator = environment
    content {
      name = title(environment.value)
      action {
        name             = "PlanAndCheck"
        category         = "Build"
        owner            = "AWS"
        provider         = "CodeBuild"
        version          = "1"
        run_order        = 1
        namespace        = "${environment.value}_plan"
        input_artifacts  = ["code"]
        output_artifacts = ["${environment.value}_files"]
        configuration = {
          ProjectName          = aws_codebuild_project.job["plan"].name
          EnvironmentVariables = jsonencode([{ name = "ENVIRONMENT", value = environment.value }])
        }
      }
      dynamic "action" {
        for_each = environment.value == "production" ? [1] : []
        content {
          name      = "Approve"
          category  = "Approval"
          owner     = "AWS"
          provider  = "Manual"
          version   = "1"
          run_order = 2
          configuration = {
            CustomData         = "#{production_plan.SUMMARY} Commit: #{source.CommitMessage}"
            ExternalEntityLink = "https://github.com/${var.repository}/commit/#{source.CommitId}"
            NotificationArn    = var.alerts_topic
          }
        }
      }
      action {
        name            = "Apply"
        category        = "Build"
        owner           = "AWS"
        provider        = "CodeBuild"
        version         = "1"
        run_order       = 3
        input_artifacts = ["${environment.value}_files"]
        configuration = {
          ProjectName          = aws_codebuild_project.job["apply-${environment.value}"].name
          EnvironmentVariables = jsonencode([{ name = "PLAN_SHA256", value = "#{${environment.value}_plan.PLAN_SHA256}" }])
        }
      }
    }
  }
}

resource "aws_iam_role" "pipeline" {
  name = "${local.prefix}-pipeline"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Allow"
    Action    = "sts:AssumeRole"
    Principal = { Service = "codepipeline.amazonaws.com" }
    Condition = { StringEquals = { "aws:SourceAccount" = local.account } }
  }] })
}

resource "aws_iam_role_policy" "pipeline" {
  name = "pipeline"
  role = aws_iam_role.pipeline.name
  policy = jsonencode({ Version = "2012-10-17", Statement = concat(local.artifacts, [
    {
      Effect   = "Allow"
      Action   = ["codeconnections:UseConnection", "codestar-connections:UseConnection"]
      Resource = var.github_connection
    },
    {
      Effect   = "Allow"
      Action   = ["codebuild:StartBuild", "codebuild:BatchGetBuilds"]
      Resource = [for job in ["plan", "apply-staging", "apply-production"] : aws_codebuild_project.job[job].arn]
    },
    {
      Effect   = "Allow"
      Action   = "sns:Publish"
      Resource = var.alerts_topic
    },
  ]) })
}
