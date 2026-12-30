#!/usr/bin/env bash
# Checks a plan that has already been made.
#
#   judge.sh PLAN.json SERVICE ENVIRONMENT [main|nightly]
set -euo pipefail

plan=$1 service=$2 environment=$3 rules=${4:-main}
guardrails=${GUARDRAILS:-/guardrails}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/context"
printf '{"context": {"service": "%s", "environment": "%s"}}\n' "$service" "$environment" > "$work/context/context.json"
cp "$plan" "$work/$service-$environment.json" # so that messages name the service, not a temporary file

judge() {
  (cd "$work" && conftest test "$service-$environment.json" --policy "$guardrails/policy" --data "$guardrails/data" --data context --namespace "$rules" --no-color "$@")
}
# The same result twice, once for the CodeBuild report and once for people.
judge --output junit > "${plan%.json}.xml" || true
judge
