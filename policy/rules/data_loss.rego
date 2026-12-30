package checks["data-loss"]

holds_data := {
	"aws_s3_bucket", "aws_dynamodb_table", "aws_db_instance", "aws_rds_cluster",
	"aws_ebs_volume", "aws_efs_file_system", "aws_kms_key", "aws_redshift_cluster",
	"aws_docdb_cluster", "aws_neptune_cluster", "aws_opensearch_domain", "aws_elasticache_replication_group",
	"aws_backup_vault", "aws_secretsmanager_secret", "aws_cognito_user_pool", "aws_cloudwatch_log_group",
}

happens(actions) := "deletes" if actions == ["delete"]

happens(actions) := "deletes and recreates" if {
	"delete" in actions
	"create" in actions
}

happens(actions) := "stops managing" if "forget" in actions

violation contains {
	"resource": r.address,
	"problem": sprintf("holds data, and this change %s it", [happens(r.change.actions)]),
	"fix": "Copy the data first, then ask for an exception for this one change.",
} if {
	some r in input.resource_changes
	r.type in holds_data
}
