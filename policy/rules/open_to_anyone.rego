# Policies on a queue, bucket, key or role that let any AWS account in.
package checks["open-to-anyone"]

import data.plan

anyone("*")

anyone(principal) if {
	some who in plan.as_list(principal.AWS)
	who == "*"
}

# These conditions tie access to a known account, organization or network.
narrow := {
	"aws:sourceaccount", "aws:sourcearn", "aws:sourceorgid", "aws:principalaccount",
	"aws:principalarn", "aws:principalorgid", "aws:sourcevpc", "aws:sourcevpce",
	"kms:calleraccount",
}

positive := {"StringEquals", "StringLike", "StringEqualsIgnoreCase", "ArnEquals", "ArnLike"}

limited(statement) if {
	some operator in positive
	some key, value in statement.Condition[operator]
	lower(key) in narrow
	every v in plan.as_list(value) {
		not regex.match(`^[*?]*$`, v)
		not regex.match(`^arn:[*?]+$`, v)
	}
}

violation contains {
	"resource": p.resource.address,
	"problem": "lets anyone with an AWS account in",
	"fix": "Name the accounts or roles, or add a condition such as aws:PrincipalOrgID.",
} if {
	some p in plan.policies
	p.statement.Effect == "Allow"
	anyone(p.statement.Principal)
	not limited(p.statement)
}

violation contains {
	"resource": p.resource.address,
	"problem": "uses NotPrincipal with Allow, which lets in everyone who isn't listed",
	"fix": "Name who is allowed instead.",
} if {
	some p in plan.policies
	p.statement.Effect == "Allow"
	p.statement.NotPrincipal
}

github := "token.actions.githubusercontent.com"

names_repository(statement) if {
	some operator in {"StringEquals", "StringLike"}
	some subject in plan.as_list(statement.Condition[operator][sprintf("%s:sub", [github])])
	regex.match(`^repo:[^*?/]+/`, subject)
}

violation contains {
	"resource": p.resource.address,
	"problem": "can be used by any repository on GitHub",
	"fix": "Add a condition on the sub claim that names your repository.",
} if {
	some p in plan.policies
	p.resource.type == "aws_iam_role"
	p.statement.Effect == "Allow"
	some provider in plan.as_list(p.statement.Principal.Federated)
	endswith(provider, github)
	not names_repository(p.statement)
}

violation contains {
	"resource": r.address,
	"problem": "lets anyone with an AWS account call the function",
	"fix": "Name the account or service that may call it.",
} if {
	some r in plan.resources
	r.type == "aws_lambda_permission"
	r.change.after.principal == "*"
	object.get(r.change.after, "principal_org_id", null) == null
	object.get(r.change.after, "source_account", null) == null
}

violation contains {
	"resource": r.address,
	"problem": "gives the function a web address that needs no sign-in",
	"fix": "Set authorization_type to AWS_IAM.",
} if {
	some r in plan.resources
	r.type == "aws_lambda_function_url"
	r.change.after.authorization_type == "NONE"
}
