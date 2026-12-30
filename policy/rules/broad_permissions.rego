package checks["broad-permissions"]

import data.plan

# "**" and "?*" mean the same as "*", so match the shape and not the exact text.
any_action(action) if regex.match(`^([a-zA-Z0-9-]+:)?[*?]*\*[*?]*$`, action)

any_resource(resource) if regex.match(`^[*?]*\*[*?]*$`, resource)

any_resource(resource) if regex.match(`^arn:aws[^:]*:[^:]*:[^:]*:[^:]*:[*?]*\*[*?]*$`, resource)

every_service(action) if {
	any_action(action)
	not contains(action, ":")
}

identity_statements contains p if {
	some p in plan.policies
	p.resource.type in plan.identity_types
}

identity_statements contains p if {
	some p in plan.policies
	p.resource.type == "aws_iam_role"
	not p.statement.Principal
}

violation contains {
	"resource": p.resource.address,
	"problem": sprintf("allows %s on everything", [action]),
	"fix": "List the actions and the resources that are needed.",
} if {
	some p in identity_statements
	p.statement.Effect == "Allow"
	some action in plan.as_list(p.statement.Action)
	any_action(action)
	some resource in plan.as_list(p.statement.Resource)
	any_resource(resource)
}

violation contains {
	"resource": p.resource.address,
	"problem": "allows every action in AWS",
	"fix": "List the actions that are needed.",
} if {
	some p in identity_statements
	p.statement.Effect == "Allow"
	some action in plan.as_list(p.statement.Action)
	every_service(action)
}

violation contains {
	"resource": p.resource.address,
	"problem": sprintf("uses %s with Allow, which permits everything that isn't listed", [field]),
	"fix": "List what is allowed instead.",
} if {
	some p in identity_statements
	p.statement.Effect == "Allow"
	some field in {"NotAction", "NotResource"}
	p.statement[field]
}

# Handing any role to a service is a way to gain that role's permissions.
violation contains {
	"resource": p.resource.address,
	"problem": "can hand any role in the account to an AWS service",
	"fix": "Name the role that iam:PassRole is for.",
} if {
	some p in identity_statements
	p.statement.Effect == "Allow"
	some action in plan.as_list(p.statement.Action)
	lower(action) in {"iam:passrole", "iam:pass*"}
	some resource in plan.as_list(p.statement.Resource)
	any_role(resource)
}

any_role(resource) if any_resource(resource)

any_role(resource) if regex.match(`^arn:aws[^:]*:iam::[^:]*:role/\*+$`, resource)

too_much := {"AdministratorAccess", "PowerUserAccess", "IAMFullAccess"}

managed(r) := {r.change.after.policy_arn} if r.type in {"aws_iam_role_policy_attachment", "aws_iam_user_policy_attachment", "aws_iam_group_policy_attachment", "aws_iam_policy_attachment"}

managed(r) := {arn | some arn in r.change.after.managed_policy_arns} if r.type == "aws_iam_role"

managed(r) := {arn | some arn in r.change.after.policy_arns} if r.type == "aws_iam_role_policy_attachments_exclusive"

violation contains {
	"resource": r.address,
	"problem": sprintf("attaches %s", [name]),
	"fix": "Attach a policy with only what is needed.",
} if {
	some r in plan.resources
	some arn in managed(r)
	parts := split(arn, "/")
	name := parts[count(parts) - 1]
	name in too_much
}
