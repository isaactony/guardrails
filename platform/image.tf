# Tests the rules, then builds the checker image that every service uses.
resource "aws_ecr_repository" "checker" {
  name = "guardrails-checker"
  # A released version never changes. Only the "current" label moves, which is also how to go back a version.
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"
  image_tag_mutability_exclusion_filter {
    filter      = "current"
    filter_type = "WILDCARD"
  }
  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "checker" {
  repository = aws_ecr_repository.checker.name
  policy = jsonencode({ rules = [{
    rulePriority = 1
    description  = "Keep the last ten versions"
    selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 10 }
    action       = { type = "expire" }
  }] })
}

locals {
  build_image = "aws/codebuild/amazonlinux-aarch64-standard:3.0"
  jobs = {
    # A pull request to the rules only gets tested.
    test = {
      events   = "PULL_REQUEST_CREATED, PULL_REQUEST_UPDATED, PULL_REQUEST_REOPENED"
      branch   = "BASE_REF"
      commands = ["docker build --file checker/Dockerfile --target test ."]
    }
    # A merge releases them. The build runs the same tests first.
    release = {
      events = "PUSH"
      branch = "HEAD_REF"
      commands = [
        "docker build --file checker/Dockerfile --tag $REPOSITORY:$CODEBUILD_RESOLVED_SOURCE_VERSION --tag $REPOSITORY:current .",
        "aws ecr get-login-password | docker login --username AWS --password-stdin $${REPOSITORY%%/*}",
        "docker push $REPOSITORY:$CODEBUILD_RESOLVED_SOURCE_VERSION",
        "docker push $REPOSITORY:current",
      ]
    }
  }
}

resource "aws_codebuild_project" "rules" {
  for_each      = local.jobs
  name          = "guardrails-${each.key}"
  description   = each.key == "test" ? "Tests a change to the rules" : "Releases the rules"
  service_role  = aws_iam_role.rules[each.key].arn
  build_timeout = 15

  source {
    type                = "GITHUB"
    location            = "https://github.com/${var.github_owner}/guardrails.git"
    git_clone_depth     = 1
    report_build_status = true
    buildspec           = yamlencode({ version = "0.2", phases = { build = { commands = each.value.commands } } })
    auth {
      type     = "CODECONNECTIONS"
      resource = var.github_connection
    }
    build_status_config {
      context = "guardrails/${each.key}"
    }
  }
  artifacts {
    type = "NO_ARTIFACTS"
  }
  environment {
    type            = "ARM_CONTAINER"
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = local.build_image
    privileged_mode = true # Docker needs it
    environment_variable {
      name  = "REPOSITORY"
      value = aws_ecr_repository.checker.repository_url
    }
  }
  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.rules[each.key].name
    }
  }
  depends_on = [aws_iam_role_policy.rules] # CodeBuild tries the GitHub connection with this role straight away
}

resource "aws_cloudwatch_log_group" "rules" {
  for_each          = local.jobs
  name              = "/guardrails/${each.key}"
  retention_in_days = 90
}

resource "aws_codebuild_webhook" "rules" {
  for_each     = local.jobs
  project_name = aws_codebuild_project.rules[each.key].name
  filter_group {
    filter {
      type    = "EVENT"
      pattern = each.value.events
    }
    filter {
      type    = each.value.branch
      pattern = "^refs/heads/main$"
    }
  }
  pull_request_build_policy {
    requires_comment_approval = "FORK_PULL_REQUESTS"
  }
}

resource "aws_iam_role" "rules" {
  for_each = local.jobs
  name     = "guardrails-${each.key}"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Allow"
    Action    = "sts:AssumeRole"
    Principal = { Service = "codebuild.amazonaws.com" }
    Condition = { ArnEquals = { "aws:SourceArn" = "arn:aws:codebuild:${local.region}:${local.account}:project/guardrails-${each.key}" } }
  }] })
}

resource "aws_iam_role_policy" "rules" {
  for_each = local.jobs
  name     = "build"
  role     = aws_iam_role.rules[each.key].name
  policy = jsonencode({ Version = "2012-10-17", Statement = concat([
    {
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "arn:aws:logs:${local.region}:${local.account}:log-group:/guardrails/${each.key}:*"
    },
    {
      Effect   = "Allow"
      Action   = ["codeconnections:GetConnection", "codeconnections:GetConnectionToken", "codestar-connections:GetConnection", "codestar-connections:GetConnectionToken"]
      Resource = var.github_connection
      }], [for statement in [
      {
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage"]
        Resource = aws_ecr_repository.checker.arn
  }] : statement if each.key == "release"]) })
}
