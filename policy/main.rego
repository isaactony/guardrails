# Turns what the rules find into the messages people see.
package main

import data.plan

found contains object.union(v, {"rule": name}) if {
	some name, check in data.checks
	some v in check.violation
}

mode(rule) := object.get(data.rules, [rule, data.context.environment], "block")

today := time.now_ns()

day(date) := time.parse_ns("2006-01-02", date)

exception_for(v) := e if {
	some e in data.exceptions
	e.service == data.context.service
	e.environment == data.context.environment
	e.rule == v.rule
	e.resource == v.resource
}

# An exception lasts until the end of its last day.
excused(v) if today < time.add_date(day(exception_for(v).expires_on), 0, 0, 1)

text(v) := sprintf("[%s] %s %s. %s", [v.rule, v.resource, v.problem, v.fix])

deny contains text(v) if {
	some v in found
	mode(v.rule) == "block"
	plan.touched(v.resource)
	not excused(v)
	not exception_for(v)
}

deny contains msg if {
	some v in found
	mode(v.rule) == "block"
	plan.touched(v.resource)
	not excused(v)
	e := exception_for(v)
	msg := sprintf("%s The exception for this ended on %s.", [text(v), e.expires_on])
}

warn contains text(v) if {
	some v in found
	mode(v.rule) == "warn"
	not excused(v)
}

# Nobody should be stopped by a problem they didn't touch. The nightly check reports it to the owner instead.
warn contains msg if {
	some v in found
	mode(v.rule) == "block"
	not plan.touched(v.resource)
	not excused(v)
	msg := sprintf("%s This was here before your change.", [text(v)])
}

warn contains msg if {
	some v in found
	excused(v)
	e := exception_for(v)
	msg := sprintf("[%s] %s %s. Allowed until %s, agreed by %s.", [v.rule, v.resource, v.problem, e.expires_on, e.approved_by])
}
