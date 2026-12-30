package checks["public-storage"]

import data.plan

switches := {"block_public_acls", "block_public_policy", "ignore_public_acls", "restrict_public_buckets"}

violation contains {
	"resource": r.address,
	"problem": sprintf("turns off %s", [concat(", ", sort(off))]),
	"fix": "Set all four to true.",
} if {
	some r in plan.resources
	r.type in {"aws_s3_bucket_public_access_block", "aws_s3_account_public_access_block"}
	off := {s | some s in switches; not r.change.after[s] == true}
	count(off) > 0
}

# AWS turns this protection on for new buckets, but removing the Terraform resource turns it off.
violation contains {
	"resource": r.address,
	"problem": "is being removed, which lets the bucket be made public",
	"fix": "Keep it for as long as the bucket exists.",
} if {
	some r in input.resource_changes
	r.type in {"aws_s3_bucket_public_access_block", "aws_s3_account_public_access_block"}
	r.change.actions == ["delete"]
	not bucket_goes_too(r.change.before.bucket)
}

bucket_goes_too(name) if {
	some r in input.resource_changes
	r.type == "aws_s3_bucket"
	r.change.actions == ["delete"]
	r.change.before.bucket == name
}

violation contains {
	"resource": r.address,
	"problem": sprintf("gives the bucket the %s setting", [r.change.after.acl]),
	"fix": "Remove the ACL. New buckets don't need one.",
} if {
	some r in plan.resources
	r.type in {"aws_s3_bucket_acl", "aws_s3_bucket", "aws_s3_object"}
	r.change.after.acl in {"public-read", "public-read-write", "authenticated-read"}
}

violation contains {
	"resource": r.address,
	"problem": "is a snapshot or image shared with everyone",
	"fix": "Share it with named accounts instead.",
} if {
	some r in plan.resources
	r.type == "aws_ami_launch_permission"
	r.change.after.group == "all"
}
