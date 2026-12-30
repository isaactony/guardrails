# Shared by check.sh and apply.sh. Gets Terraform ready against the right state.

fail() { echo "BLOCKED: $1" >&2; exit 1; }

start_terraform() { # FOLDER SERVICE ENVIRONMENT
  local folder=$1 backend='backend "local" {}' # on a laptop

  # These files quietly replace settings in other files, including where the state is kept.
  [[ -z $(find "$folder" -name '*override.tf' -o -name '*override.tf.json') ]] || fail "remove the Terraform override files"
  # A link could point the check at files outside the repository.
  [[ -z $(find "$folder" -type l) ]] || fail "remove the symbolic links"

  # The pipeline decides where the state is. Otherwise a pull request could plan against an empty state
  # and hide what it deletes.
  if [[ -n ${STATE_BUCKET:-} ]]; then
    backend=$(printf 'backend "s3" {\n    bucket       = "%s"\n    key          = "%s/%s.tfstate"\n    region       = "%s"\n    use_lockfile = true\n    encrypt      = true\n  }' \
      "$STATE_BUCKET" "$2" "$3" "$AWS_REGION")
  fi
  printf 'terraform {\n  %s\n}\n' "$backend" > "$folder/pipeline_override.tf"
  # shellcheck disable=SC2064
  trap "rm -f '$folder/pipeline_override.tf'" EXIT

  export TF_IN_AUTOMATION=1 TF_INPUT=0 TF_DATA_DIR=${TF_DATA_DIR:-$(mktemp -d)}
  mkdir -p "$TF_DATA_DIR"
  terraform -chdir="$folder" init -reconfigure -lockfile=readonly > "$TF_DATA_DIR/init.log" 2>&1 \
    || { cat "$TF_DATA_DIR/init.log"; fail "Terraform couldn't start"; }
}
