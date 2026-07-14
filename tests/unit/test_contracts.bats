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

# Entrypoint wiring: implementation_driver must bind in the implement phase and
# public wb-build skill (not only the outer orchestrator docs).

@test "contracts: implement phase binds implementation_driver after gates before spawn" {
  impl="$REPO_ROOT/skills/internal/implement/SKILL.md"
  [ -f "$impl" ]
  grep -Fq '## Implementation Driver Binding' "$impl"
  grep -Fq 'resolve-config' "$impl"
  grep -Fq 'implementation_driver' "$impl"
  grep -Fq 'WB_IMPLEMENTATION_DRIVER_ACTIVE' "$impl"
  # After both hard gates, before implementer spawn / native Task.
  grep -Fq 'assert-discovery-ready' "$impl"
  grep -Fq 'assert-plan-ready' "$impl"
  grep -Fq 'before any implementer spawn' "$impl"
  # Native path preserved; external driver once with bounded artifacts.
  grep -Fq 'Agent Spawning (native path)' "$impl"
  grep -Fq 'codex-work-loop' "$impl"
  grep -Fq 'once' "$impl"
  grep -Fq 'bounded repo artifacts' "$impl"
  # Fallback cases and outer gates preserved.
  grep -Fq 'Visible fallback to `native`' "$impl" || grep -Fq 'visible fallback to native' "$impl"
  grep -Fq 'signed integration evidence' "$impl"
  # Must not only document in outer orchestrator — binding lives in this file.
  grep -Fq 'This phase — not only the outer orchestrator' "$impl"
}

@test "contracts: wb-build binds implementation_driver after discovery and plan gates" {
  skill="$REPO_ROOT/skills/wb-build/SKILL.md"
  [ -f "$skill" ]
  grep -Fq 'assert-discovery-ready' "$skill"
  grep -Fq 'assert-plan-ready' "$skill"
  grep -Fq 'resolve-config' "$skill"
  grep -Fq 'implementation_driver' "$skill"
  grep -Fq 'WB_IMPLEMENTATION_DRIVER_ACTIVE' "$skill"
  grep -Fq 'before any implementer spawn' "$skill"
  grep -Fq 'codex-work-loop' "$skill"
  grep -Fq 'bounded repo artifacts' "$skill"
  grep -Fq 'falls back visibly to native' "$skill"
  grep -Fq 'signed integration evidence' "$skill"
  grep -Fq 'implementation-drivers.md' "$skill"
}

@test "contracts: Factory wb-build mirror is byte-identical to canonical" {
  canonical="$REPO_ROOT/skills/wb-build/SKILL.md"
  mirror="$REPO_ROOT/adapters/factory/skills/wb-build/SKILL.md"
  [ -f "$canonical" ]
  [ -f "$mirror" ]
  cmp -s "$canonical" "$mirror"
}

# Review remediation wiring: implementation_driver must bind before choosing the
# repair owner (not only for Implement / wb-build).

@test "contracts: review phase binds implementation_driver before repair owner" {
  review="$REPO_ROOT/skills/internal/review/SKILL.md"
  [ -f "$review" ]
  grep -Fq '## Remediation Driver Binding' "$review"
  grep -Fq 'resolve-config' "$review"
  grep -Fq 'implementation_driver' "$review"
  grep -Fq 'WB_IMPLEMENTATION_DRIVER_ACTIVE' "$review"
  # Before choosing the repair owner; after consolidating findings.
  grep -Fq 'before' "$review"
  grep -Fq 'repair owner' "$review" || grep -Fq 'choosing the repair owner' "$review"
  grep -Fq 'consolidated' "$review"
  # Native preserves escalated implementer; external driver once with bounds.
  grep -Fq 'wb-implementer-escalated' "$review"
  grep -Fq 'codex-work-loop' "$review"
  grep -Fq 'once' "$review"
  grep -Fq 'bounded' "$review"
  # Fallback cases and outer gates preserved; full six-reviewer rerun.
  grep -Fq 'Visible fallback to `native`' "$review" || grep -Fq 'visible fallback to native' "$review"
  grep -Fq 'signed integration evidence' "$review"
  grep -Fq 'full six-reviewer' "$review" || grep -Fq 'full six-reviewer set' "$review"
  # Binding lives in this phase file — not only outer orchestrator docs.
  grep -Fq 'This phase — not only the outer orchestrator' "$review"
}

@test "contracts: wb-review binds implementation_driver before repair owner" {
  skill="$REPO_ROOT/skills/wb-review/SKILL.md"
  [ -f "$skill" ]
  grep -Fq '## Remediation Driver Binding' "$skill"
  grep -Fq 'resolve-config' "$skill"
  grep -Fq 'implementation_driver' "$skill"
  grep -Fq 'WB_IMPLEMENTATION_DRIVER_ACTIVE' "$skill"
  grep -Fq 'before any repair-owner spawn' "$skill" || grep -Fq 'before' "$skill"
  grep -Fq 'wb-implementer-escalated' "$skill"
  grep -Fq 'codex-work-loop' "$skill"
  grep -Fq 'once' "$skill"
  grep -Fq 'bounded repo artifacts' "$skill" || grep -Fq 'bounded' "$skill"
  grep -Fq 'falls back visibly to native' "$skill"
  grep -Fq 'signed integration evidence' "$skill"
  grep -Fq 'implementation-drivers.md' "$skill"
}

@test "contracts: Factory wb-review mirror is byte-identical to canonical" {
  canonical="$REPO_ROOT/skills/wb-review/SKILL.md"
  mirror="$REPO_ROOT/adapters/factory/skills/wb-review/SKILL.md"
  [ -f "$canonical" ]
  [ -f "$mirror" ]
  cmp -s "$canonical" "$mirror"
}
