# The four jobs. Their steps are written here and not in the service's repository, so a pull request can't change them.
locals {
  report = { reports = { rules = { files = ["out/**/*.xml"], "file-format" = "JUNITXML" } } }

  jobs = merge({
    # Runs on every pull request. It checks both environments even if the first one fails.
    check = {
      description = "Checks a pull request"
      from_github = true
      buildspec = merge(local.report, { phases = { build = { commands = [
        "blocked=0; for environment in staging production; do /guardrails/checker/check.sh infra ${var.name} $environment || blocked=1; done; exit $blocked",
      ] } } })
    }
    # Looks at what is running, in case the rules or the resources have changed.
    nightly = {
      description = "Checks what is running against today's rules"
      from_github = true
      buildspec = merge(local.report, { phases = { build = { commands = [
        "blocked=0; for environment in staging production; do /guardrails/checker/check.sh infra ${var.name} $environment nightly || blocked=1; done; exit $blocked",
      ] } } })
    }
    # The first half of a deployment. The plan's fingerprint goes on to the next step separately from the plan.
    plan = {
      description = "Makes and checks the plan that will be applied"
      from_github = false
      buildspec = merge(local.report, {
        env = { "exported-variables" = ["PLAN_SHA256", "SUMMARY"] }
        phases = { build = { commands = [
          "/guardrails/checker/check.sh infra ${var.name} $ENVIRONMENT",
          "export PLAN_SHA256=$(sha256sum out/$ENVIRONMENT/plan.tfplan | cut -d' ' -f1)",
          "export SUMMARY=$(grep -E '^(Plan:|No changes)' out/$ENVIRONMENT/plan.txt)",
        ] } }
        artifacts = { files = ["infra/**/*", "out/*/plan.tfplan"] }
      })
    }
    }, {
    # The second half, with one role for each environment.
    for environment in keys(var.change) : "apply-${environment}" => {
      description = "Applies a checked plan to ${environment}"
      from_github = false
      buildspec = { phases = { build = { commands = [
        "/guardrails/checker/apply.sh infra ${var.name} ${environment} out/${environment}/plan.tfplan $PLAN_SHA256",
      ] } } }
    }
  })
}

resource "aws_codebuild_project" "job" {
  for_each               = local.jobs
  name                   = "${local.prefix}-${each.key}"
  description            = each.value.description
  service_role           = aws_iam_role.job[each.key].arn
  build_timeout          = 20
  concurrent_build_limit = startswith(each.key, "apply") ? 1 : null

  source {
    type                = each.value.from_github ? "GITHUB" : "CODEPIPELINE"
    location            = each.value.from_github ? "https://github.com/${var.repository}.git" : null
    git_clone_depth     = each.value.from_github ? 1 : null
    report_build_status = each.key == "check" ? true : null
    buildspec           = yamlencode(merge({ version = "0.2" }, each.value.buildspec))
    dynamic "auth" {
      for_each = each.value.from_github ? [1] : []
      content {
        type     = "CODECONNECTIONS"
        resource = var.github_connection
      }
    }
    dynamic "build_status_config" {
      for_each = each.key == "check" ? [1] : []
      content {
        context = "guardrails"
      }
    }
  }
  artifacts {
    type = each.value.from_github ? "NO_ARTIFACTS" : "CODEPIPELINE"
  }
  environment {
    type                        = "ARM_CONTAINER"
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = var.checker.image
    image_pull_credentials_type = "SERVICE_ROLE"
    environment_variable {
      name  = "STATE_BUCKET"
      value = var.state_bucket
    }
    environment_variable {
      name  = "TF_DATA_DIR" # shared, so the provider is only unpacked once
      value = "/tmp/terraform"
    }
  }
  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.job[each.key].name
    }
  }
  depends_on = [aws_iam_role_policy.job] # CodeBuild tries the GitHub connection with this role straight away
}

resource "aws_cloudwatch_log_group" "job" {
  for_each          = local.jobs
  name              = "/guardrails/${var.name}/${each.key}"
  retention_in_days = 90
}

resource "aws_codebuild_webhook" "check" {
  project_name = aws_codebuild_project.job["check"].name
  filter_group {
    filter {
      type    = "EVENT"
      pattern = "PULL_REQUEST_CREATED, PULL_REQUEST_UPDATED, PULL_REQUEST_REOPENED"
    }
    filter {
      type    = "BASE_REF"
      pattern = "^refs/heads/main$"
    }
  }
  # A plan reads from the account, so a stranger's pull request waits until someone on the team has looked at it.
  pull_request_build_policy {
    requires_comment_approval = "FORK_PULL_REQUESTS"
  }
}
