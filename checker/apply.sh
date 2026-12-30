#!/usr/bin/env bash
# Applies a plan that has been checked, and only that plan.
#
#   apply.sh FOLDER SERVICE ENVIRONMENT PLAN.tfplan SHA256
set -euo pipefail

folder=$(cd "$1" && pwd) service=$2 environment=$3 plan=$(realpath "$4") expected=$5
guardrails=${GUARDRAILS:-/guardrails}
source "$guardrails/checker/start.sh"

# The fingerprint travels through the pipeline, apart from the file.
[[ $(sha256sum "$plan" | cut -d" " -f1) == "$expected" ]] || fail "this isn't the plan that was checked"

start_terraform "$folder" "$service" "$environment"
# Approval can take days, and an exception may have ended or a rule may have changed since the check.
terraform -chdir="$folder" show -json "$plan" > "$TF_DATA_DIR/plan.json"
"$guardrails/checker/judge.sh" "$TF_DATA_DIR/plan.json" "$service" "$environment"

terraform -chdir="$folder" apply -no-color "$plan"
