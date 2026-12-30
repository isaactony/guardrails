# How findings become a pass, a warning or a block.
package main_test

import data.exceptions_file
import data.main
import data.nightly

port(actions) := {
	"address": "aws_vpc_security_group_ingress_rule.partner", "type": "aws_vpc_security_group_ingress_rule", "name": "partner", "mode": "managed",
	"change": {"actions": actions, "before": null, "after_unknown": {}, "after": {"cidr_ipv4": "0.0.0.0/0", "cidr_ipv6": null, "ip_protocol": "tcp", "from_port": 8443, "to_port": 8443}},
}

plan_with(change) := {"format_version": "1.2", "complete": true, "errored": false, "resource_changes": [change], "configuration": {"root_module": {}}}

context := {"service": "receipts", "environment": "production"}

exception := {
	"service": "receipts", "environment": "production", "rule": "open-ports",
	"resource": "aws_vpc_security_group_ingress_rule.partner", "reason": "Partner move",
	"owner": "payments-team", "approved_by": "security-team", "approved_on": "2027-01-05", "expires_on": "2027-03-31",
}

test_a_new_problem_is_blocked if {
	count(main.deny) == 1 with input as plan_with(port(["create"])) with data.context as context with data.exceptions as []
}

test_a_rule_in_warning_mode_only_warns if {
	count(main.deny) == 0 with input as plan_with(port(["create"])) with data.context as context with data.exceptions as [] with data.rules as {"open-ports": {"production": "warn"}}
	count(main.warn) == 1 with input as plan_with(port(["create"])) with data.context as context with data.exceptions as [] with data.rules as {"open-ports": {"production": "warn"}}
}

test_a_rule_nobody_listed_still_blocks if {
	count(main.deny) == 1 with input as plan_with(port(["create"])) with data.context as context with data.exceptions as [] with data.rules as {}
}

test_an_untouched_problem_warns_here_and_fails_the_nightly_check if {
	count(main.deny) == 0 with input as plan_with(port(["no-op"])) with data.context as context with data.exceptions as []
	count(main.warn) == 1 with input as plan_with(port(["no-op"])) with data.context as context with data.exceptions as []
	count(nightly.deny) == 1 with input as plan_with(port(["no-op"])) with data.context as context with data.exceptions as []
}

test_an_exception_lets_it_through_until_the_end_of_its_last_day if {
	count(main.deny) == 0 with input as plan_with(port(["create"])) with data.context as context with data.exceptions as [exception] with main.today as time.parse_rfc3339_ns("2027-03-31T23:00:00Z")
	some msg in main.warn with input as plan_with(port(["create"])) with data.context as context with data.exceptions as [exception] with main.today as time.parse_rfc3339_ns("2027-03-31T23:00:00Z")
	contains(msg, "Allowed until 2027-03-31")
}

test_an_expired_exception_blocks_and_says_why if {
	some msg in main.deny with input as plan_with(port(["create"])) with data.context as context with data.exceptions as [exception] with main.today as time.parse_rfc3339_ns("2027-04-01T00:00:01Z")
	contains(msg, "ended on 2027-03-31")
}

test_an_exception_covers_only_what_it_names if {
	every change in [{"service": "orders"}, {"environment": "staging"}, {"rule": "public-storage"}, {"resource": "aws_vpc_security_group_ingress_rule.other"}] {
		other := object.union(exception, change)
		count(main.deny) == 1 with input as plan_with(port(["create"])) with data.context as context with data.exceptions as [other] with main.today as time.parse_rfc3339_ns("2027-02-01T00:00:00Z")
	}
}

test_a_good_exception_is_accepted if count(exceptions_file.deny) == 0 with input as {"exceptions": [exception]}

test_a_careless_exception_is_refused if {
	every change in [{"reason": ""}, {"expires_on": "2027-06-01"}, {"approved_by": "payments-team"}, {"resource": "*"}, {"rule": "bad-plan"}] {
		count(exceptions_file.deny) == 1 with input as {"exceptions": [object.union(exception, change)]}
	}
}
