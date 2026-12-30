# Guardrails

Checks every Terraform change before it reaches AWS, and stops the ones that break our rules.

```
pull request ──> CodeBuild: terraform plan ──> Open Policy Agent ──> pass or block
merge ──> plan and check ──> staging ──> plan and check ──> approval ──> apply that same plan
every night ──> check what is running against today's rules
```

| Folder | What is in it |
| --- | --- |
| `policy/` | The rules, written in Rego, and their tests |
| `data/` | How strict each rule is, and the agreed exceptions |
| `checker/` | The scripts and the image that run the rules |
| `drills/` | Insecure changes and attempts to get past the check, with the answer each should get |
| `bootstrap/` | The state bucket and the GitHub connection, made once by hand |
| `platform/` | The CodeBuild projects, the pipelines and their roles |

## What it stops

| Rule | Stops |
| --- | --- |
| `public-storage` | Buckets that can be made public |
| `public-database` | Databases with a public address |
| `open-ports` | Anything but web traffic from the whole internet |
| `unencrypted-data` | Databases and disks without encryption |
| `broad-permissions` | Policies that allow everything, and administrator access |
| `open-to-anyone` | Roles, buckets and queues that any AWS account can use |
| `long-lived-keys` | Access keys that never expire |
| `missing-tags` | Resources without a service, environment and owner |
| `data-loss` | Deleting or replacing something that holds data |
| `unreadable-policy` | Policies Terraform can't show until it applies them |
| `unsafe-terraform` | Commands, outside modules, and choosing another account |
| `bad-plan` | A plan that is empty, unfinished or in an unknown format |

## Try it

You need `opa`, `conftest`, `regal`, `terraform` and `uv`, and an AWS profile that can read.

```
opa test policy data
regal lint policy
uv run drills/run.py ../receipts-service/infra
```

## Change a rule

1. Write the rule in `policy/rules/`, with a case it must catch and a close one it must leave alone in `policy/tests/`.
2. Add it to `data/rules.yaml` as `warn`.
3. Merge. The release job runs the tests and publishes a new checker image.
4. Give teams time to fix what it finds, then change it to `block`.

To go back a version, move the `current` label in ECR to the older image.

## Ask for an exception

Add it to `data/exceptions.yaml`. It names one resource, says why, and ends within 90 days. Someone outside your team approves it.

## What it doesn't cover

- Someone with administrator access can still change AWS by hand. The nightly check reports it the next morning.
- `bootstrap/` and `platform/` are applied by a person, because the pipeline can't build itself.
- Staging and production share one AWS account here. In a larger company each would have its own.
