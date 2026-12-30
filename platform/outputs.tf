output "service_limit" {
  description = "The permissions boundary that service roles must carry"
  value       = aws_iam_policy.service_limit.arn
}
