package checks["long-lived-keys"]

import data.plan

violation contains {
	"resource": r.address,
	"problem": "creates a key that never expires and stores it in the Terraform state",
	"fix": "Use a role, which gives out short-lived credentials.",
} if {
	some r in plan.resources
	r.type in {"aws_iam_access_key", "aws_iam_service_specific_credential", "aws_iam_user_login_profile"}
}
