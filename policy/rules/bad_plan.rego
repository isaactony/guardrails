# An empty or half-finished plan breaks no rules, so it has to be refused outright.
package checks["bad-plan"]

complete if {
	startswith(input.format_version, "1.")
	is_array(input.resource_changes)
	input.complete == true
	input.errored == false
}

violation contains {
	"resource": "plan",
	"problem": "is missing, unfinished or in a format these rules don't know",
	"fix": "Run the check again. If it keeps failing, ask the platform team.",
} if not complete
