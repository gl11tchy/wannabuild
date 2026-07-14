#!/usr/bin/env bats

load "${BATS_TEST_DIRNAME}/../test_helper.bash"

# Contract invariants for optional implementation_driver (product-contract slice).

@test "contracts: implementation-drivers reference exists and is host-neutral" {
  ref="$REPO_ROOT/skills/internal/build/references/implementation-drivers.md"
  [ -f "$ref" ]
  grep -Fq 'implementation_driver' "$ref"
  grep -Fq 'native' "$ref"
  grep -Fq 'codex-work-loop' "$ref"
  # Core defines ownership split and bounds; Codex CLI mechanics stay out of core.
  grep -Fq 'WannaBuild remains the **outer owner**' "$ref"
  grep -Fq 'Bounded handoffs' "$ref"
  grep -Fq 'Never' "$ref"
  grep -Fq 'conversation' "$ref"
  grep -Fq 'WB_IMPLEMENTATION_DRIVER_ACTIVE' "$ref"
  # Host-specific product detail pointer, not embedded CLI recipes.
  grep -Fq 'adapters/codex' "$ref"
  ! grep -Eq 'codex exec|--worktree|--always-approve' "$ref"
}

@test "contracts: config schema enumerates native and codex-work-loop" {
  schema="$REPO_ROOT/skills/internal/build/schemas/config.schema.json"
  python3 - "$schema" <<'PY'
import json, sys
schema = json.load(open(sys.argv[1], encoding="utf-8"))
prop = schema["properties"]["implementation_driver"]
assert prop["type"] == "string"
assert set(prop["enum"]) == {"native", "codex-work-loop"}
assert prop.get("default") == "native"
PY
}

@test "contracts: AGENTS.md keeps outer ownership and default native" {
  agents="$REPO_ROOT/AGENTS.md"
  grep -Fq 'implementation_driver' "$agents"
  grep -Fq 'Absent or `native` is the product default' "$agents"
  grep -Fq 'signed integration evidence' "$agents"
  grep -Fq 'never parent conversation history' "$agents" || \
    grep -Fq 'Never copy parent conversation history' "$agents"
}

@test "contracts: artifact-contracts documents implementation_driver scalar" {
  art="$REPO_ROOT/skills/internal/build/references/artifact-contracts.md"
  grep -Fq 'implementation_driver' "$art"
  grep -Fq 'Absent means native' "$art"
  grep -Fq 'references/implementation-drivers.md' "$art"
}

@test "contracts: Codex adapter owns codex-work-loop mechanics" {
  adapter="$REPO_ROOT/adapters/codex/README.md"
  grep -Fq 'implementation_driver: codex-work-loop' "$adapter"
  grep -Fq 'Implement' "$adapter"
  grep -Fq 'review remediation' "$adapter"
  grep -Fq 'WB_IMPLEMENTATION_DRIVER_ACTIVE' "$adapter"
  grep -Fq 'Never' "$adapter"
  grep -Fq 'conversation history' "$adapter"
}

@test "contracts: non-Codex hosts fall back in capability matrix" {
  matrix="$REPO_ROOT/docs/host-capability-matrix.md"
  grep -Fq 'implementation_driver' "$matrix"
  grep -Fq 'Fall back visibly to native' "$matrix"
  grep -Fq 'codex-work-loop' "$matrix"
}

@test "contracts: orchestrator references driver lifecycle" {
  build="$REPO_ROOT/skills/internal/build/SKILL.md"
  grep -Fq 'implementation_driver' "$build"
  grep -Fq 'implementation-drivers.md' "$build"
  grep -Fq 'WB_IMPLEMENTATION_DRIVER_ACTIVE' "$build"
  # Public phase skills remain Factory-mirrored; driver contract lives in
  # AGENTS.md + internal orchestrator + references/implementation-drivers.md.
  grep -Fq 'implementation_driver' "$REPO_ROOT/AGENTS.md"
}
