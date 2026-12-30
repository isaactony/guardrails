# Terraform leaves out values it won't know until it applies. A rule can't judge what isn't there.
package checks["unreadable-policy"]

import data.plan

violation contains {
	"resource": r.address,
	"problem": sprintf("has nothing in %s yet, because Terraform only works it out while applying", [field]),
	"fix": "Build the ARNs in it from names you already have.",
} if {
	some r in plan.resources
	some field in plan.policy_fields[r.type]
	plan.unknown(r, field)
	not r.type in plan.filled_in_by_aws
}

# For these, the configuration shows whether the author wrote a policy.
violation contains {
	"resource": r.address,
	"problem": "has nothing in policy yet, because Terraform only works it out while applying",
	"fix": "Build the ARNs in it from names you already have.",
} if {
	some r in plan.resources
	r.type in plan.filled_in_by_aws
	plan.unknown(r, "policy")
	walk(input.configuration.root_module, [_, block])
	block.type == r.type
	block.name == r.name
	block.expressions.policy
}

network_fields := {
	"aws_vpc_security_group_ingress_rule": {"cidr_ipv4", "cidr_ipv6"},
	"aws_security_group_rule": {"cidr_blocks", "ipv6_cidr_blocks"},
}

violation contains {
	"resource": r.address,
	"problem": sprintf("has nothing in %s yet, because Terraform only works it out while applying", [field]),
	"fix": "Write the address range out, or point to another security group.",
} if {
	some r in plan.resources
	some field in network_fields[r.type]
	plan.unknown(r, field)
}
