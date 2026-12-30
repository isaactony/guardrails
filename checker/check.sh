#!/usr/bin/env bash
# Plans one environment and checks the plan against the rules.
#
#   check.sh FOLDER SERVICE ENVIRONMENT [main|nightly]
set -euo pipefail

folder=$(cd "$1" && pwd) service=$2 environment=$3 rules=${4:-main}
guardrails=${GUARDRAILS:-/guardrails}
out=${OUT:-$PWD/out}/$environment
mkdir -p "$out"
source "$guardrails/checker/start.sh"

echo "== $service $environment"
start_terraform "$folder" "$service" "$environment"
terraform -chdir="$folder" plan -lock=false -no-color -var-file="environments/$environment.tfvars" -out="$out/plan.tfplan" > "$out/plan.txt" \
  || fail "Terraform couldn't make a plan"
terraform -chdir="$folder" show -json "$out/plan.tfplan" > "$out/plan.json"
grep -E '^(Plan:|No changes)|^  # .* (will|must) be ' "$out/plan.txt" || true

"$guardrails/checker/judge.sh" "$out/plan.json" "$service" "$environment" "$rules"

# At night nothing should be waiting to change. If something is, it was changed by hand.
if [[ $rules == nightly ]] && ! grep -q '^No changes' "$out/plan.txt"; then
  fail "what is running doesn't match the code"
fi
