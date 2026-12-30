package checks["missing-tags"]

import data.plan

required := {"Service", "Environment", "Owner"}

violation contains {
	"resource": r.address,
	"problem": sprintf("has no %s tag", [concat(" or ", sort(missing))]),
	"fix": "Set it in default_tags so that every resource gets it.",
} if {
	some r in plan.resources
	"tags_all" in object.keys(r.change.after)
	missing := {t | some t in required; not has(r.change.after.tags_all, t)}
	count(missing) > 0
}

has(tags, t) if trim_space(tags[t]) != ""
