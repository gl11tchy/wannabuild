#!/usr/bin/env bats
# Unit tests guarding the Claude-adapter model tier invariants for the
# specialist agents in agents/wb-*.md. The tier frontmatter is Claude-adapter
# packaging; core contracts stay model-agnostic (see .wannabuild/decisions.md,
# "Model re-tier (T1)"). These tests lock the invariants, not a head-count, so
# adding a new agent does not break them.

load "${BATS_TEST_DIRNAME}/../test_helper.bash"

# _model_of <agent-file>
#   Echoes the frontmatter `model:` value (trimmed) for the given agent file.
_model_of() {
  grep -m1 '^model:' "$1" | sed 's/^model:[[:space:]]*//; s/[[:space:]]*$//'
}

@test "every agent model is one of claude-fable-5|opus|sonnet" {
  for f in "$REPO_ROOT"/agents/wb-*.md; do
    model="$(_model_of "$f")"
    case "$model" in
      claude-fable-5|opus|sonnet) ;;
      *)
        echo "Agent $(basename "$f") has invalid model tier: '$model'" >&2
        return 1
        ;;
    esac
  done
}

@test "no agent uses the haiku tier" {
  for f in "$REPO_ROOT"/agents/wb-*.md; do
    model="$(_model_of "$f")"
    if [[ "$model" == "haiku" ]]; then
      echo "Agent $(basename "$f") uses banned haiku tier" >&2
      return 1
    fi
  done
}

@test "hard-gate wb-integration-tester stays on the strong tier" {
  run _model_of "$REPO_ROOT/agents/wb-integration-tester.md"
  [ "$status" -eq 0 ]
  [ "$output" = "claude-fable-5" ]
}

@test "escalation implementer wb-implementer-escalated stays on the strong tier" {
  run _model_of "$REPO_ROOT/agents/wb-implementer-escalated.md"
  [ "$status" -eq 0 ]
  [ "$output" = "claude-fable-5" ]
}
