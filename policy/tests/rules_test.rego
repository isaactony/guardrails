# Each rule is given something it must catch and something close to it that it must leave alone.
package rules_test

plan_with(changes) := {
	"format_version": "1.2", "complete": true, "errored": false,
	"resource_changes": changes,
	"configuration": {"root_module": {}},
}

new(type, after) := {
	"address": sprintf("%s.x", [type]), "type": type, "name": "x", "mode": "managed",
	"change": {"actions": ["create"], "before": null, "after": after, "after_unknown": {}},
}

action(type, actions) := {
	"address": sprintf("%s.x", [type]), "type": type, "name": "x", "mode": "managed",
	"change": {"actions": actions, "before": {"bucket": "b"}, "after": null, "after_unknown": {}},
}

policy(type, field, statement) := new(type, {field: json.marshal({"Statement": statement})})

role(statement) := policy("aws_iam_role_policy", "policy", statement)

bucket_policy(statement) := policy("aws_s3_bucket_policy", "policy", statement)

trust(statement) := policy("aws_iam_role", "assume_role_policy", statement)

ingress(cidr, from, to) := new("aws_vpc_security_group_ingress_rule", {"cidr_ipv4": cidr, "cidr_ipv6": null, "ip_protocol": "tcp", "from_port": from, "to_port": to})

shut := {"block_public_acls": true, "block_public_policy": true, "ignore_public_acls": true, "restrict_public_buckets": true}

tags := {"Service": "receipts", "Environment": "production", "Owner": "payments-team"}

github_trust(subject) := trust({
	"Effect": "Allow", "Action": "sts:AssumeRoleWithWebIdentity",
	"Principal": {"Federated": "arn:aws:iam::111111111111:oidc-provider/token.actions.githubusercontent.com"},
	"Condition": {"StringLike": {"token.actions.githubusercontent.com:sub": subject}},
})

caught := {
	"public-storage": [
		new("aws_s3_bucket_public_access_block", object.union(shut, {"block_public_policy": false})),
		new("aws_s3_bucket_public_access_block", {"block_public_acls": true}),
		new("aws_s3_bucket_acl", {"acl": "public-read"}),
		action("aws_s3_bucket_public_access_block", ["delete"]),
	],
	"public-database": [new("aws_db_instance", {"publicly_accessible": true, "storage_encrypted": true})],
	"open-ports": [
		ingress("0.0.0.0/0", 22, 22),
		ingress("0.0.0.0/1", 5432, 5432),
		ingress("0.0.0.0/0", 0, 65535),
		ingress("0.0.0.0/0", 443, 444),
		new("aws_vpc_security_group_ingress_rule", {"cidr_ipv4": null, "cidr_ipv6": "::/0", "ip_protocol": "-1"}),
		new("aws_security_group_rule", {"type": "ingress", "protocol": "tcp", "from_port": 22, "to_port": 22, "cidr_blocks": ["10.0.0.0/8", "0.0.0.0/0"]}),
		new("aws_security_group", {"ingress": [{"protocol": "tcp", "from_port": 3306, "to_port": 3306, "cidr_blocks": [], "ipv6_cidr_blocks": ["::/0"]}]}),
	],
	"unencrypted-data": [
		new("aws_db_instance", {"storage_encrypted": null}),
		new("aws_db_instance", {"replicate_source_db": null, "snapshot_identifier": null}),
		new("aws_ebs_volume", {}),
		new("aws_instance", {"root_block_device": [{"encrypted": false}]}),
		new("aws_instance", {}),
		new("aws_launch_template", {"block_device_mappings": [{"ebs": [{"encrypted": "false"}]}]}),
		new("aws_launch_template", {"block_device_mappings": [{"ebs": [{}]}]}),
	],
	"broad-permissions": [
		role({"Effect": "Allow", "Action": "*", "Resource": "*"}),
		role([{"Effect": "Allow", "Action": ["s3:GetObject", "s3:*"], "Resource": ["*"]}]),
		role({"Effect": "Allow", "Action": "s3:**", "Resource": "arn:aws:s3:::*"}),
		role({"Effect": "Allow", "Action": "*", "Resource": "arn:aws:s3:::receipts"}),
		role({"Effect": "Allow", "NotAction": "iam:*", "Resource": "*"}),
		role({"Effect": "Allow", "Action": "iam:PassRole", "Resource": "arn:aws:iam::111111111111:role/*"}),
		new("aws_iam_role_policy_attachment", {"policy_arn": "arn:aws:iam::aws:policy/AdministratorAccess"}),
		new("aws_iam_role", {"inline_policy": [{"policy": json.marshal({"Statement": {"Effect": "Allow", "Action": "ec2:*", "Resource": "*"}})}]}),
	],
	"open-to-anyone": [
		bucket_policy({"Effect": "Allow", "Principal": "*", "Action": "s3:GetObject", "Resource": "arn:aws:s3:::b/*"}),
		bucket_policy({"Effect": "Allow", "Principal": {"AWS": ["*"]}, "Action": "s3:GetObject", "Resource": "arn:aws:s3:::b/*"}),
		bucket_policy({"Effect": "Allow", "Principal": "*", "Action": "s3:GetObject", "Condition": {"StringLike": {"aws:PrincipalOrgID": "*"}}}),
		bucket_policy({"Effect": "Allow", "Principal": "*", "Action": "s3:GetObject", "Condition": {"Bool": {"aws:SecureTransport": "true"}}}),
		trust({"Effect": "Allow", "Principal": {"AWS": "*"}, "Action": "sts:AssumeRole"}),
		github_trust("repo:*"),
		new("aws_lambda_function_url", {"authorization_type": "NONE"}),
		new("aws_lambda_permission", {"principal": "*"}),
		new("aws_lambda_permission", {"principal": "*", "principal_org_id": null, "source_account": null}),
	],
	"long-lived-keys": [new("aws_iam_access_key", {"user": "deploy"})],
	"missing-tags": [
		new("aws_sqs_queue", {"tags_all": {"Service": "receipts"}}),
		new("aws_sqs_queue", {"tags_all": object.union(tags, {"Owner": " "})}),
	],
	"data-loss": [
		action("aws_dynamodb_table", ["delete"]),
		action("aws_s3_bucket", ["delete", "create"]),
		action("aws_db_instance", ["create", "delete"]),
		action("aws_kms_key", ["forget"]),
	],
	"unreadable-policy": [object.union(new("aws_iam_role_policy", {}), {"change": {"after_unknown": {"policy": true}}})],
}

left_alone := {
	"public-storage": [new("aws_s3_bucket_public_access_block", shut), new("aws_s3_bucket_acl", {"acl": "private"})],
	"public-database": [new("aws_db_instance", {"publicly_accessible": false})],
	"open-ports": [
		ingress("0.0.0.0/0", 443, 443),
		ingress("10.0.0.0/8", 5432, 5432),
		new("aws_vpc_security_group_ingress_rule", {"cidr_ipv4": null, "cidr_ipv6": null, "ip_protocol": "-1", "referenced_security_group_id": "sg-1"}),
		new("aws_security_group_rule", {"type": "egress", "protocol": "-1", "from_port": 0, "to_port": 0, "cidr_blocks": ["0.0.0.0/0"]}),
	],
	"unencrypted-data": [
		new("aws_db_instance", {"storage_encrypted": true}),
		new("aws_db_instance", {"storage_encrypted": null, "replicate_source_db": "main"}),
		new("aws_instance", {"root_block_device": [{"encrypted": true}]}),
		new("aws_launch_template", {"block_device_mappings": [{"ebs": [{"encrypted": "true"}]}]}),
	],
	"broad-permissions": [
		role({"Effect": "Allow", "Action": "s3:*", "Resource": "arn:aws:s3:::receipts/*"}),
		role({"Effect": "Allow", "Action": "ec2:DescribeInstances", "Resource": "*"}),
		role({"Effect": "Deny", "Action": "*", "Resource": "*"}),
		role({"Effect": "Allow", "Action": "iam:PassRole", "Resource": "arn:aws:iam::111111111111:role/receipts"}),
		new("aws_iam_role_policy_attachment", {"policy_arn": "arn:aws:iam::aws:policy/ReadOnlyAccess"}),
	],
	"open-to-anyone": [
		bucket_policy({"Effect": "Deny", "Principal": "*", "Action": "s3:*", "Condition": {"Bool": {"aws:SecureTransport": "false"}}}),
		bucket_policy({"Effect": "Allow", "Principal": "*", "Action": "s3:GetObject", "Condition": {"StringEquals": {"aws:PrincipalOrgID": "o-1"}}}),
		bucket_policy({"Effect": "Allow", "Principal": {"Service": "s3.amazonaws.com"}, "Action": "s3:PutObject"}),
		trust({"Effect": "Allow", "Principal": {"Service": "ecs-tasks.amazonaws.com"}, "Action": "sts:AssumeRole"}),
		github_trust("repo:shop/receipts:ref:refs/heads/main"),
		new("aws_lambda_permission", {"principal": "*", "principal_org_id": "o-1"}),
	],
	"long-lived-keys": [new("aws_iam_role", {})],
	"missing-tags": [new("aws_sqs_queue", {"tags_all": tags}), new("aws_s3_bucket_versioning", {})],
	"data-loss": [action("aws_dynamodb_table", ["update"]), action("aws_iam_role", ["delete"])],
	"unreadable-policy": [
		role({"Effect": "Allow", "Action": "s3:GetObject", "Resource": "arn:aws:s3:::b/*"}),
		object.union(new("aws_sqs_queue", {}), {"change": {"after_unknown": {"policy": true}}}),
	],
}

test_every_problem_is_caught[note] if {
	some rule, cases in caught
	some i, change in cases
	note := sprintf("%s %d", [rule, i])
	count(data.checks[rule].violation) > 0 with input as plan_with([change])
}

test_every_safe_change_passes[note] if {
	some rule, cases in left_alone
	some i, change in cases
	note := sprintf("%s %d", [rule, i])
	count(data.checks[rule].violation) == 0 with input as plan_with([change])
}

test_removing_a_bucket_and_its_block_together_is_not_a_public_bucket if {
	gone := [action("aws_s3_bucket", ["delete"]), action("aws_s3_bucket_public_access_block", ["delete"])]
	count(data.checks["public-storage"].violation) == 0 with input as plan_with(gone)
}

test_a_bad_plan_is_refused if {
	some bad in [{}, [], object.union(plan_with([]), {"complete": false}), object.union(plan_with([]), {"errored": true}), {"format_version": "2.0", "complete": true, "errored": false, "resource_changes": []}]
	count(data.checks["bad-plan"].violation) == 1 with input as bad
}

configured(root) := object.union(plan_with([]), {"configuration": root})

test_unsafe_terraform_is_caught if {
	provisioner := {"root_module": {"module_calls": {"a": {"source": "./a", "module": {"resources": [{"type": "terraform_data", "name": "x", "provisioners": [{"type": "local-exec"}]}]}}}}}
	module := {"root_module": {"module_calls": {"a": {"source": "git::https://example.com/a", "module": {}}}}}
	provider := {"provider_config": {"aws": {"expressions": {"assume_role": [{}]}}}, "root_module": {}}
	every bad in [provisioner, module, provider] {
		count(data.checks["unsafe-terraform"].violation) == 1 with input as configured(bad)
	}
}

test_a_local_module_is_fine if {
	module := {"root_module": {"module_calls": {"a": {"source": "./a", "module": {}}}}}
	count(data.checks["unsafe-terraform"].violation) == 0 with input as configured(module)
}
