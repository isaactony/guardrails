resource "aws_iam_role" "job" {
  for_each = local.jobs
  name     = "${local.prefix}-${each.key}"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Allow"
    Action    = "sts:AssumeRole"
    Principal = { Service = "codebuild.amazonaws.com" }
    Condition = { ArnEquals = { "aws:SourceArn" = "arn:aws:codebuild:${local.region}:${local.account}:project/${local.prefix}-${each.key}" } }
  }] })
}

locals {
  service_roles = "arn:aws:iam::${local.account}:role/${var.name}-"
  state         = "arn:aws:s3:::${var.state_bucket}"

  # What every job needs to run, and to make a plan.
  basics = { for job in keys(local.jobs) : job => [
    {
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "arn:aws:logs:${local.region}:${local.account}:log-group:/guardrails/${var.name}/${job}:*"
    },
    {
      Effect   = "Allow"
      Action   = "ecr:GetAuthorizationToken"
      Resource = "*"
    },
    {
      Effect   = "Allow"
      Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      Resource = var.checker.repository_arn
    },
    {
      Effect   = "Allow"
      Action   = "s3:GetObject"
      Resource = "${local.state}/${var.name}/*"
    },
    {
      Effect    = "Allow"
      Action    = "s3:ListBucket"
      Resource  = local.state
      Condition = { StringLike = { "s3:prefix" = "${var.name}/*" } }
    },
    {
      Effect   = "Allow"
      Action   = var.read.actions
      Resource = var.read.resources
    },
    {
      Effect   = "Allow"
      Action   = ["iam:GetRole", "iam:GetRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole"]
      Resource = "${local.service_roles}*"
    },
  ] }

  github = [{
    Effect   = "Allow"
    Action   = ["codeconnections:GetConnection", "codeconnections:GetConnectionToken", "codestar-connections:GetConnection", "codestar-connections:GetConnectionToken"]
    Resource = var.github_connection
  }]

  reports = [{
    Effect   = "Allow"
    Action   = ["codebuild:CreateReportGroup", "codebuild:CreateReport", "codebuild:UpdateReport", "codebuild:BatchPutTestCases"]
    Resource = "arn:aws:codebuild:${local.region}:${local.account}:report-group/${local.prefix}-*"
  }]

  artifacts = [{
    Effect   = "Allow"
    Action   = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject"]
    Resource = "arn:aws:s3:::${var.artifact_bucket}/*"
  }]

  apply = { for environment, change in var.change : "apply-${environment}" => [
    {
      Effect   = "Allow"
      Action   = ["s3:GetObject", "s3:GetObjectVersion"] # an apply job can read a plan but never replace one
      Resource = "arn:aws:s3:::${var.artifact_bucket}/*"
    },
    {
      Effect   = "Allow"
      Action   = ["s3:PutObject", "s3:DeleteObject"]
      Resource = ["${local.state}/${var.name}/${environment}.tfstate", "${local.state}/${var.name}/${environment}.tfstate.tflock"]
    },
    {
      Effect   = "Allow"
      Action   = change.actions
      Resource = change.resources
    },
    # Roles can only be made or given permissions inside the outer limit.
    {
      Effect    = "Allow"
      Action    = ["iam:CreateRole", "iam:PutRolePolicy", "iam:AttachRolePolicy", "iam:PutRolePermissionsBoundary"]
      Resource  = "${local.service_roles}${environment}"
      Condition = { StringEquals = { "iam:PermissionsBoundary" = var.service_limit } }
    },
    {
      Effect   = "Allow"
      Action   = ["iam:DeleteRole", "iam:DeleteRolePolicy", "iam:DetachRolePolicy", "iam:UpdateAssumeRolePolicy", "iam:UpdateRole", "iam:TagRole", "iam:UntagRole"]
      Resource = "${local.service_roles}${environment}"
    },
  ] }

  permissions = merge({
    check   = concat(local.basics["check"], local.github, local.reports)
    nightly = concat(local.basics["nightly"], local.github, local.reports)
    plan    = concat(local.basics["plan"], local.artifacts, local.reports)
  }, { for job, statements in local.apply : job => concat(local.basics[job], statements) })
}

resource "aws_iam_role_policy" "job" {
  for_each = local.jobs
  name     = "job"
  role     = aws_iam_role.job[each.key].name
  policy   = jsonencode({ Version = "2012-10-17", Statement = local.permissions[each.key] })
}
