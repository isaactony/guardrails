package checks["open-ports"]

import data.plan

# Web traffic is the only thing the whole internet may reach.
web_ports := {80, 443}

# 0.0.0.0/0 can also be written as two halves, so any very large range counts as the whole internet.
whole_internet(cidr) if {
	not contains(cidr, ":")
	to_number(split(cidr, "/")[1]) < 8
}

whole_internet(cidr) if {
	contains(cidr, ":")
	to_number(split(cidr, "/")[1]) < 16
}

web_only(rule) if {
	rule.protocol in {"tcp", "6"}
	rule.from == rule.to
	rule.from in web_ports
}

entrances contains {"address": r.address, "cidrs": cidrs, "protocol": a.ip_protocol, "from": object.get(a, "from_port", null), "to": object.get(a, "to_port", null)} if {
	some r in plan.resources
	r.type == "aws_vpc_security_group_ingress_rule"
	a := r.change.after
	cidrs := {c | some c in [a.cidr_ipv4, a.cidr_ipv6]; c != null}
}

entrances contains {"address": r.address, "cidrs": cidrs, "protocol": a.protocol, "from": a.from_port, "to": a.to_port} if {
	some r in plan.resources
	r.type == "aws_security_group_rule"
	r.change.after.type == "ingress"
	a := r.change.after
	cidrs := all_cidrs(a)
}

entrances contains {"address": r.address, "cidrs": cidrs, "protocol": a.protocol, "from": a.from_port, "to": a.to_port} if {
	some r in plan.resources
	r.type in {"aws_security_group", "aws_default_security_group"}
	some a in r.change.after.ingress
	cidrs := all_cidrs(a)
}

all_cidrs(a) := {c | some key in ["cidr_blocks", "ipv6_cidr_blocks"]; some c in a[key]}

ports(e) := "every port" if e.protocol in {"-1", "all"}

ports(e) := sprintf("port %v", [e.from]) if {
	not e.protocol in {"-1", "all"}
	e.from == e.to
}

ports(e) := sprintf("ports %v to %v", [e.from, e.to]) if {
	not e.protocol in {"-1", "all"}
	e.from != e.to
}

violation contains {
	"resource": e.address,
	"problem": sprintf("lets the whole internet reach %s", [ports(e)]),
	"fix": "Allow a named security group or a small address range. For access to a server, use Session Manager.",
} if {
	some e in entrances
	some cidr in e.cidrs
	whole_internet(cidr)
	not web_only(e)
}
