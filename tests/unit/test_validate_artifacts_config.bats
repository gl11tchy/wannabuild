#!/usr/bin/env bats

load "${BATS_TEST_DIRNAME}/../test_helper.bash"

setup() {
  VALIDATE="$SCRIPTS_DIR/validate-wannabuild-artifacts.sh"
  SCHEMA="$REPO_ROOT/skills/internal/build/schemas/config.schema.json"
  TARGET="$(make_target_repo "$BATS_TEST_TMPDIR/proj")"
  make_state_json "$TARGET" requirements
}

put_config() {
  cp "$FIXTURES_DIR/$1" "$TARGET/.wannabuild/config.json"
}

schema_validate() {
  python3 - "$SCHEMA" "$FIXTURES_DIR/$1" <<'PY'
import json
import sys
import jsonschema

schema_path, fixture_path = sys.argv[1:]
with open(schema_path, encoding="utf-8") as f:
    schema = json.load(f)
with open(fixture_path, encoding="utf-8") as f:
    payload = json.load(f)
jsonschema.Draft7Validator(schema).validate(payload)
PY
}

@test "validate_artifacts config: valid tier and agent overrides pass" {
  put_config config-tier-overrides-valid.json
  run bash "$VALIDATE" "$TARGET"
  [ "$status" -eq 0 ]
}

@test "validate_artifacts config: valid implementation_driver passes" {
  put_config config-implementation-driver-valid.json
  run bash "$VALIDATE" "$TARGET"
  [ "$status" -eq 0 ]
}

@test "validate_artifacts config: invalid implementation_driver warns and does not fail" {
  put_config config-implementation-driver-invalid.json
  run bash "$VALIDATE" "$TARGET"
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN"* ]]
  [[ "$output" == *"implementation_driver"* ]]
  [[ "$output" == *"resolve-config will fall back to native"* ]]
  [[ "$output" == *"Validation passed"* ]]
}

@test "validate_artifacts config: non-string implementation_driver (array) warns without TypeError" {
  printf '%s\n' '{"implementation_driver":["codex-work-loop"]}' >"$TARGET/.wannabuild/config.json"
  run bash "$VALIDATE" "$TARGET"
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN"* ]]
  [[ "$output" == *"implementation_driver"* ]]
  [[ "$output" == *"resolve-config will fall back to native"* ]]
  [[ "$output" != *"TypeError"* ]]
  [[ "$output" == *"Validation passed"* ]]
}

@test "validate_artifacts config: invalid implementation_driver does not mask unrelated config failures" {
  printf '%s\n' '{"implementation_driver":"not-a-driver","max_review_iterations":0}' >"$TARGET/.wannabuild/config.json"
  run bash "$VALIDATE" "$TARGET"
  [ "$status" -ne 0 ]
  [[ "$output" == *"WARN"* ]]
  [[ "$output" == *"implementation_driver"* ]]
  [[ "$output" == *"max_review_iterations"* ]]
  [[ "$output" == *"ERRORS"* ]]
}

@test "validate_artifacts config: invalid tier name fails" {
  put_config config-tier-overrides-invalid-tier.json
  run bash "$VALIDATE" "$TARGET"
  [ "$status" -ne 0 ]
  [[ "$output" == *"tier_overrides"* ]]
}

@test "validate_artifacts config: invalid executor fails" {
  put_config config-tier-overrides-invalid-executor.json
  run bash "$VALIDATE" "$TARGET"
  [ "$status" -ne 0 ]
  [[ "$output" == *"executor"* ]]
}

@test "validate_artifacts config: schema and hand validator agree on fail-closed fixtures" {
  if ! python3 -c "import jsonschema" >/dev/null 2>&1; then
    skip "jsonschema is not installed"
  fi

  for fixture in \
    config-tier-overrides-valid.json \
    config-tier-overrides-invalid-tier.json \
    config-tier-overrides-invalid-executor.json \
    config-implementation-driver-valid.json; do
    put_config "$fixture"
    run bash "$VALIDATE" "$TARGET"
    hand_status="$status"

    run schema_validate "$fixture"
    schema_status="$status"

    if [[ "$hand_status" -eq 0 && "$schema_status" -ne 0 ]]; then
      echo "hand validator accepted but schema rejected $fixture" >&2
      return 1
    fi
    if [[ "$hand_status" -ne 0 && "$schema_status" -eq 0 ]]; then
      echo "schema accepted but hand validator rejected $fixture" >&2
      return 1
    fi
  done
}

@test "validate_artifacts config: schema enum guidance differs from runtime for invalid implementation_driver" {
  if ! python3 -c "import jsonschema" >/dev/null 2>&1; then
    skip "jsonschema is not installed"
  fi

  # Intentional: schema enum is authoring guidance; runtime hand validator warns
  # and passes so resolve-config remains the fallback authority.
  put_config config-implementation-driver-invalid.json
  run bash "$VALIDATE" "$TARGET"
  hand_status="$status"
  hand_output="$output"

  run schema_validate config-implementation-driver-invalid.json
  schema_status="$status"

  [ "$hand_status" -eq 0 ]
  [ "$schema_status" -ne 0 ]
  [[ "$hand_output" == *"WARN"* ]]
  [[ "$hand_output" == *"implementation_driver"* ]]
}
