# Helpers for reading a Terraform plan.
package plan

# Everything that will exist after the change. Data sources are only read, so they're left out.
resources contains r if {
	some r in input.resource_changes
	r.mode == "managed"
	r.change.after != null
}

# Anything other than "no-op" means this pull request touches the resource.
touched(address) if {
	some r in input.resource_changes
	r.address == address
	r.change.actions != ["no-op"]
}

# Problems that aren't about one resource, such as a bad plan, always count as part of the change.
touched(address) if not address in {r.address | some r in input.resource_changes}

unknown(r, field) if r.change.after_unknown[field] == true

# Terraform allows one value or a list in many IAM fields.
as_list(x) := x if is_array(x)

as_list(x) := [x] if {
	not is_array(x)
	x != null
}

# The attributes that hold an IAM policy, for each kind of resource.
policy_fields := {
	"aws_iam_policy": {"policy"},
	"aws_iam_role_policy": {"policy"},
	"aws_iam_user_policy": {"policy"},
	"aws_iam_group_policy": {"policy"},
	"aws_iam_role": {"assume_role_policy"},
	"aws_s3_bucket_policy": {"policy"},
	"aws_sqs_queue": {"policy"},
	"aws_sqs_queue_policy": {"policy"},
	"aws_sns_topic": {"policy"},
	"aws_sns_topic_policy": {"policy"},
	"aws_kms_key": {"policy"},
	"aws_kms_key_policy": {"policy"},
	"aws_ecr_repository_policy": {"policy"},
	"aws_secretsmanager_secret_policy": {"policy"},
	"aws_dynamodb_resource_policy": {"policy"},
	"aws_vpc_endpoint": {"policy"},
}

# A policy that AWS fills in when nobody sets it. Not knowing it yet is normal.
filled_in_by_aws := {"aws_sqs_queue", "aws_sns_topic", "aws_kms_key", "aws_vpc_endpoint"}

identity_types := {"aws_iam_policy", "aws_iam_role_policy", "aws_iam_user_policy", "aws_iam_group_policy"}

policies contains {"resource": r, "statement": statement} if {
	some r in resources
	some field in policy_fields[r.type]
	some statement in as_list(json.unmarshal(r.change.after[field]).Statement)
}

policies contains {"resource": r, "statement": statement} if {
	some r in resources
	r.type == "aws_iam_role"
	some inline in r.change.after.inline_policy
	some statement in as_list(json.unmarshal(inline.policy).Statement)
}
