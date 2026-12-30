package checks["public-database"]

import data.plan

violation contains {
	"resource": r.address,
	"problem": "gives the database a public address",
	"fix": "Set publicly_accessible to false.",
} if {
	some r in plan.resources
	r.type in {"aws_db_instance", "aws_rds_cluster_instance", "aws_redshift_cluster", "aws_dms_replication_instance", "aws_mq_broker"}
	r.change.after.publicly_accessible == true
}
