# Terraform features that run commands or reach outside the reviewed code.
package checks["unsafe-terraform"]

violation contains {
	"resource": sprintf("%s.%s", [block.type, block.name]),
	"problem": "runs commands while Terraform is applying",
	"fix": "Remove the provisioner and use a resource instead.",
} if {
	walk(input.configuration.root_module, [_, block])
	count(block.provisioners) > 0
}

violation contains {
	"resource": sprintf("module.%s", [name]),
	"problem": sprintf("comes from %s, which this review doesn't cover", [call.source]),
	"fix": "Keep the module in this repository.",
} if {
	walk(input.configuration.root_module, [_, block])
	some name, call in block.module_calls
	not startswith(call.source, "./")
	not startswith(call.source, "../")
}

violation contains {
	"resource": sprintf("provider.%s", [name]),
	"problem": sprintf("sets %s itself", [setting]),
	"fix": "Leave it out. The pipeline decides which account and role to use.",
} if {
	some name, provider in input.configuration.provider_config
	some setting in {"access_key", "secret_key", "token", "profile", "assume_role", "assume_role_with_web_identity", "endpoints", "shared_credentials_files", "shared_config_files"}
	provider.expressions[setting]
}
