# S3, DynamoDB and SQS encrypt everything already. These services only do it when asked.
package checks["unencrypted-data"]

import data.plan

settings := {
	"aws_db_instance": "storage_encrypted",
	"aws_rds_cluster": "storage_encrypted",
	"aws_docdb_cluster": "storage_encrypted",
	"aws_neptune_cluster": "storage_encrypted",
	"aws_ebs_volume": "encrypted",
	"aws_efs_file_system": "encrypted",
	"aws_redshift_cluster": "encrypted",
	"aws_elasticache_replication_group": "at_rest_encryption_enabled",
}

encrypted(value) if value in {true, "true"}

violation contains {
	"resource": r.address,
	"problem": "would store data without encryption",
	"fix": sprintf("Set %s to true.", [field]),
} if {
	some r in plan.resources
	field := settings[r.type]

	# When nobody sets it, the plan has no value at all, and a missing value would skip the rule without a sound.
	not encrypted(object.get(r.change.after, field, false))
	not copied(r)
}

# A replica or a restored copy takes this setting from the original. An unset value is null, which Rego counts as true.
copied(r) if r.change.after.replicate_source_db != null

copied(r) if r.change.after.snapshot_identifier != null

violation contains {
	"resource": r.address,
	"problem": sprintf("has a %s without encryption", [replace(disk, "_", " ")]),
	"fix": sprintf("Set encrypted to true in %s.", [disk]),
} if {
	some r in plan.resources
	r.type == "aws_instance"
	some disk in {"root_block_device", "ebs_block_device"}
	some block in r.change.after[disk]
	not block.encrypted == true
}

# With no disk block at all, the server gets whatever the image has.
violation contains {
	"resource": r.address,
	"problem": "doesn't say that its disk is encrypted",
	"fix": "Add a root_block_device block with encrypted set to true.",
} if {
	some r in plan.resources
	r.type == "aws_instance"
	"create" in r.change.actions
	count(object.get(r.change.after, "root_block_device", [])) == 0
}

violation contains {
	"resource": r.address,
	"problem": "has a disk without encryption",
	"fix": "Set encrypted to true for each disk.",
} if {
	some r in plan.resources
	r.type == "aws_launch_template"
	some mapping in r.change.after.block_device_mappings
	some disk in mapping.ebs
	not encrypted(object.get(disk, "encrypted", false))
}
