# Checks the exceptions file itself, before it is released.
package exceptions_file

fields := {"service", "environment", "rule", "resource", "reason", "owner", "approved_by", "approved_on", "expires_on"}

day_ns := ((24 * 60) * 60) * 1000000000

deny contains msg if {
	some i, e in input.exceptions
	some field in fields
	trim_space(object.get(e, field, "")) == ""
	msg := sprintf("Exception %d has no %s.", [i + 1, field])
}

deny contains msg if {
	some i, e in input.exceptions
	start := time.parse_ns("2006-01-02", e.approved_on)
	end := time.parse_ns("2006-01-02", e.expires_on)
	end - start > 90 * day_ns
	msg := sprintf("Exception %d lasts more than 90 days.", [i + 1])
}

deny contains msg if {
	some i, e in input.exceptions
	e.owner == e.approved_by
	msg := sprintf("Exception %d was approved by the team that asked for it.", [i + 1])
}

deny contains msg if {
	some i, e in input.exceptions
	contains(e.resource, "*")
	msg := sprintf("Exception %d must name one resource, not a pattern.", [i + 1])
}

deny contains msg if {
	some i, e in input.exceptions
	e.rule in {"bad-plan", "unreadable-policy"}
	msg := sprintf("Exception %d is for %s, which can't be excused.", [i + 1, e.rule])
}
