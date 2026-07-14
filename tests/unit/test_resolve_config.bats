#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

load "${BATS_TEST_DIRNAME}/../test_helper.bash"

setup() {
  TARGET="$(setup_tmpdir)/proj"
  mkdir -p "$TARGET/.wannabuild"
  GLOBAL_CONFIG="${BATS_TEST_TMPDIR}/global-config.json"
  export WB_GLOBAL_CONFIG="$GLOBAL_CONFIG"
}

write_global_config() {
  printf '%s\n' "$1" >"$GLOBAL_CONFIG"
}

write_project_config() {
  printf '%s\n' "$1" >"$TARGET/.wannabuild/config.json"
}

run_resolve_config() {
  local resolve_path="${RESOLVE_PATH:-$PATH}"
  run --separate-stderr env WB_GLOBAL_CONFIG="$GLOBAL_CONFIG" PATH="$resolve_path" \
    bash "$SCRIPTS_DIR/wannabuild-session.sh" resolve-config "$TARGET" "$@"
}

assert_json() {
  python3 -c 'import json, sys; data=json.load(sys.stdin); assert eval(sys.argv[1], {}, {"data": data}), data' "$1" <<<"$output"
}

clean_path_without_codex() {
  local bin_dir="${BATS_TEST_TMPDIR}/clean-bin"
  mkdir -p "$bin_dir"
  ln -sf "$(command -v bash)" "$bin_dir/bash"
  ln -sf "$(command -v python3)" "$bin_dir/python3"
  ln -sf "$(command -v dirname)" "$bin_dir/dirname"
  printf '%s\n' "$bin_dir"
}

@test "resolve-config: no global or project config emits empty maps" {
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["tiers"] == {}'
  assert_json 'data["agents"] == {}'
  assert_json 'data["executors"] == {}'
  assert_json 'data["fallbacks"] == []'
  assert_json 'data["implementation_driver"]["value"] == "native"'
  assert_json 'data["implementation_driver"]["source"] == "default"'
}

@test "resolve-config: absent implementation_driver is native with source default" {
  write_project_config '{"tier_overrides":{"standard":"project-model"}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "native"'
  assert_json 'data["implementation_driver"]["source"] == "default"'
  assert_json '"requested" not in data["implementation_driver"]'
}

@test "resolve-config: explicit native records project source" {
  write_project_config '{"implementation_driver":"native"}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "native"'
  assert_json 'data["implementation_driver"]["source"] == "project"'
}

@test "resolve-config: global implementation_driver resolves with global source" {
  write_global_config '{"implementation_driver":"codex-work-loop"}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "codex-work-loop"'
  assert_json 'data["implementation_driver"]["source"] == "global"'
}

@test "resolve-config: project implementation_driver overrides global" {
  write_global_config '{"implementation_driver":"codex-work-loop"}'
  write_project_config '{"implementation_driver":"native"}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "native"'
  assert_json 'data["implementation_driver"]["source"] == "project"'
}

@test "resolve-config: project codex-work-loop opts in" {
  write_project_config '{"implementation_driver":"codex-work-loop"}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "codex-work-loop"'
  assert_json 'data["implementation_driver"]["source"] == "project"'
  assert_json 'data["fallbacks"] == []'
}

@test "resolve-config: recursive codex-work-loop falls back to native" {
  write_project_config '{"implementation_driver":"codex-work-loop"}'
  run --separate-stderr env WB_GLOBAL_CONFIG="$GLOBAL_CONFIG" \
    WB_IMPLEMENTATION_DRIVER_ACTIVE=codex-work-loop \
    bash "$SCRIPTS_DIR/wannabuild-session.sh" resolve-config "$TARGET"
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "native"'
  assert_json 'data["implementation_driver"]["source"] == "project"'
  assert_json 'data["implementation_driver"]["requested"] == "codex-work-loop"'
  assert_json 'data["fallbacks"][0]["scope"] == "implementation_driver"'
  assert_json 'data["fallbacks"][0]["reason"] == "recursive codex-work-loop invocation"'
  [[ "$stderr" == *"recursive codex-work-loop"* ]]
}

@test "resolve-config: invalid implementation_driver falls back to native" {
  write_project_config '{"implementation_driver":"not-a-driver"}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "native"'
  assert_json 'data["implementation_driver"]["source"] == "project"'
  assert_json 'data["implementation_driver"]["requested"] == "not-a-driver"'
  assert_json 'data["fallbacks"][0]["scope"] == "implementation_driver"'
  [[ "$stderr" == *"invalid implementation_driver"* ]]
}

@test "resolve-config: non-string implementation_driver (array) falls back to native without TypeError" {
  write_project_config '{"implementation_driver":["codex-work-loop"]}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["implementation_driver"]["value"] == "native"'
  assert_json 'data["implementation_driver"]["source"] == "project"'
  assert_json 'data["implementation_driver"]["requested"] == ["codex-work-loop"]'
  assert_json 'data["fallbacks"][0]["scope"] == "implementation_driver"'
  assert_json '"invalid value" in data["fallbacks"][0]["reason"]'
  [[ "$stderr" == *"invalid implementation_driver"* ]]
  [[ "$stderr" != *"TypeError"* ]]
}

@test "resolve-config: global tier override resolves with global source" {
  write_global_config '{"tier_overrides":{"standard":"global-model"}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["tiers"]["standard"]["binding"] == "global-model"'
  assert_json 'data["tiers"]["standard"]["source"] == "global"'
}

@test "resolve-config: project tier override resolves with project source" {
  write_project_config '{"tier_overrides":{"strong":"project-model"}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["tiers"]["strong"]["binding"] == "project-model"'
  assert_json 'data["tiers"]["strong"]["source"] == "project"'
}

@test "resolve-config: project value wins when both define the same tier" {
  write_global_config '{"tier_overrides":{"standard":"global-model"}}'
  write_project_config '{"tier_overrides":{"standard":"project-model"}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["tiers"]["standard"]["binding"] == "project-model"'
  assert_json 'data["tiers"]["standard"]["source"] == "project"'
}

@test "resolve-config: global and project tier keys merge per key" {
  write_global_config '{"tier_overrides":{"standard":"global-standard"}}'
  write_project_config '{"tier_overrides":{"strong":"project-strong"}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["tiers"]["standard"]["binding"] == "global-standard"'
  assert_json 'data["tiers"]["standard"]["source"] == "global"'
  assert_json 'data["tiers"]["strong"]["binding"] == "project-strong"'
  assert_json 'data["tiers"]["strong"]["source"] == "project"'
}

@test "resolve-config: agent overrides resolve independently and can be filtered" {
  write_global_config '{"tier_overrides":{"standard":"tier-model"},"agent_overrides":{"wb-review":"review-model","wb-qa":"qa-model"}}'
  run_resolve_config wb-review
  [ "$status" -eq 0 ]
  assert_json 'data["tiers"]["standard"]["binding"] == "tier-model"'
  assert_json 'data["agents"]["wb-review"]["binding"] == "review-model"'
  assert_json '"wb-qa" not in data["agents"]'
}

@test "resolve-config: reachable codex executor keeps the binding" {
  bin_dir="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "$bin_dir"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$bin_dir/codex"
  chmod +x "$bin_dir/codex"
  RESOLVE_PATH="$bin_dir:$PATH"
  write_project_config '{"tier_overrides":{"strong":{"executor":"codex"}}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["executors"]["codex"]["reachable"] is True'
  assert_json 'data["tiers"]["strong"]["binding"] == {"executor": "codex"}'
  assert_json 'data["fallbacks"] == []'
}

@test "resolve-config: missing codex executor falls back without failing" {
  RESOLVE_PATH="$(clean_path_without_codex)"
  write_project_config '{"tier_overrides":{"strong":{"executor":"codex"}}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["executors"]["codex"]["reachable"] is False'
  assert_json 'data["tiers"]["strong"]["binding"] == {"fallback": "default"}'
  assert_json 'data["fallbacks"][0]["scope"] == "tier"'
  [[ "$stderr" == *"WARNING: executor 'codex' not found on PATH; strong falls back to adapter default"* ]]
}

@test "resolve-config: invalid binding shape falls back without failing" {
  write_project_config '{"agent_overrides":{"wb-implementer":{"bogus":true}}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["agents"]["wb-implementer"]["binding"] == {"fallback": "default"}'
  assert_json 'data["fallbacks"][0]["reason"] == "invalid binding shape"'
  assert_json 'data["fallbacks"][0]["executor"] is None'
  [[ "$stderr" == *"WARNING: invalid binding for wb-implementer"* ]]
}

@test "resolve-config: unknown tier and agent keys are dropped with a warning" {
  write_global_config '{"tier_overrides":{"turbo":"some-model"},"agent_overrides":{"not-an-agent":"x"}}'
  write_project_config '{"tier_overrides":{"standard":"project-model"}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json '"turbo" not in data["tiers"]'
  assert_json 'data["agents"] == {}'
  assert_json 'data["tiers"]["standard"]["binding"] == "project-model"'
  [[ "$stderr" == *"WARNING: ignoring unknown tier_overrides key 'turbo' in global config"* ]]
  [[ "$stderr" == *"WARNING: ignoring unknown agent_overrides key 'not-an-agent' in global config"* ]]
}

@test "resolve-config: invalid global JSON warns and is treated as empty" {
  printf '{not json' >"$GLOBAL_CONFIG"
  write_project_config '{"tier_overrides":{"standard":"project-model"}}'
  run_resolve_config
  [ "$status" -eq 0 ]
  assert_json 'data["tiers"]["standard"]["binding"] == "project-model"'
  assert_json 'data["tiers"]["standard"]["source"] != "global"'
  [[ "$stderr" == *"WARNING: ignoring global config"* ]]
}
