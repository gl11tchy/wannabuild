# Implementation Drivers

Host-neutral contract for the optional `implementation_driver` config key.
Driver **mechanics** that are host-specific (CLI flags, worktree isolation,
work-order packaging for a named product) live in that host's adapter docs —
never here. Core defines lifecycle, ownership, handoff bounds, and fallback.

## Config

Optional scalar on `.wannabuild/config.json` (same schema as global
`~/.wannabuild/config.json`):

| Value | Meaning |
|---|---|
| *(absent)* | Effective **native**. Product default; no behavior change. |
| `native` | Host-native implementers (subagents / host task surface). |
| `codex-work-loop` | Opt-in external implementation driver for Implement and review remediation only. |

Resolution: `scripts/wannabuild-session.sh resolve-config <project_root>` merges
global then project (project wins). Output always includes an explicit
`implementation_driver` object:

```json
{
  "value": "native",
  "source": "default"
}
```

- `value` — effective driver after fallback.
- `source` — `default` | `global` | `project` (where the requested setting was
  resolved; `default` when neither config defines the key).
- `requested` — present only when effective value differs from the requested
  value after a fallback (invalid value or recursive invocation).

Record the resolved driver (and any fallback) in `.wannabuild/decisions.md`
before implementation starts.

### Schema guidance vs runtime fallback (intentional)

| Surface | Behavior for `implementation_driver` |
|---|---|
| `config.schema.json` enum | Authoring guidance: documents supported values (`native`, `codex-work-loop`). Static tools may still flag other strings. |
| `validate-wannabuild-artifacts.sh` | **Non-blocking.** Invalid strings and non-string values emit a visible `WARN` and do **not** fail the artifact gate (so the implement hard gate is not blocked). Unrelated invalid config keys still fail closed. |
| `resolve-config` | **Authority.** Converts invalid/non-string requests to effective `native`, prints a WARNING, and records `fallbacks[]` (plus `requested`). |

Do not treat schema enum rejection as a substitute for runtime resolution.
Invalid driver values must reach `resolve-config` so fallback evidence is
emitted; artifact validation only warns.

## Ownership split (non-negotiable)

WannaBuild remains the **outer owner** regardless of driver:

| Surface | Owner |
|---|---|
| Discover / requirements grill and research bundle | WannaBuild |
| Plan (design, tasks, adversarial options, approval) | WannaBuild |
| Phase transitions and control-mode gates | WannaBuild |
| Full reviewer set every iteration | WannaBuild |
| Signed integration evidence (`wb-runtime record-test-evidence`) | WannaBuild |
| QA and acceptance-criterion evidence | WannaBuild |
| Delivery approval and Summary / Ship / Document | WannaBuild |
| **Implement** (code + tests + checkpoints for planned slices) | Driver may fulfill |
| **Review remediation** (fixes from reviewer verdict reports) | Driver may fulfill |

An external driver never owns discovery, plan approval, reviewer selection,
gate semantics, integration hard-gate verification, QA, phase boundaries, or
merge/push/PR strategy. Outer gates are never weakened or skipped because a
driver ran.

## Lifecycle

1. After Plan is approved and `assert-plan-ready` passes, resolve
   `implementation_driver` via `resolve-config`.
2. If effective value is `native`, use the host-native implement path
   (unchanged product default).
3. If effective value is an external driver (e.g. `codex-work-loop`):
   - Confirm the active host adapter supports that driver. Unsupported host →
     **visible** fallback to `native`, record decision, continue.
   - Confirm the driver integration is available. Unavailable → visible
     fallback to `native`, record decision, continue.
   - Start the driver **once** for the implementation (and, when review fails,
     for remediation rounds). Never nest: if a driver session is already
     active (`WB_IMPLEMENTATION_DRIVER_ACTIVE` matches the driver id), the
     resolver forces `native` and records a recursive-invocation fallback.
   - Export `WB_IMPLEMENTATION_DRIVER_ACTIVE=<driver-id>` for the duration of
     the driver session so nested resolve-config calls cannot re-enter.
   - Hand the driver only **bounded repo artifacts** (below). Never copy parent
     conversation history, chat transcripts, or unrestricted thread context.
4. When the driver returns, WannaBuild resumes outer ownership: Validate
   (full reviewer set), remediation loop if needed, QA with signed evidence,
   phase boundaries, delivery approval, Summary.

## Bounded handoffs

Allowed inputs to an external driver (paths under the project / worktree):

- Spec: `.wannabuild/spec/requirements.md`, `design.md`, `tasks.md`
- Task slice text from `tasks.md` (owned files, acceptance criteria, verify)
- Checkpoints under `.wannabuild/checkpoints/`
- Diff / changed-file list for the slice
- Reviewer artifacts under `.wannabuild/review/` (verdict JSON for remediation)
- Decisions and loop-state needed to scope the fix
- Explicit work-order fields: goal, file allowlist, acceptance criteria,
  verification commands, required output paths

Forbidden:

- Parent conversation / chat history
- Full thread dumps, "everything said so far", or unscoped context pastes
- Silently expanding the file allowlist beyond the task slice

Driver outputs land as normal repo artifacts (code, tests, checkpoints,
status lines). The orchestrator never treats driver stdout as a substitute for
gate evidence.

## Fallback (visible, never silent)

Fallback to `native` when any of:

- key absent or explicitly `native` (default path — not a fallback event)
- invalid value (unknown string **or** non-string JSON such as an array/object)
- recursive driver invocation
- host adapter does not support the requested driver
- driver binary / integration unavailable or fails to start

Every non-default fallback emits a WARNING, appears in
`resolve-config` `fallbacks[]` (or a decisions.md entry for adapter-level
host-unsupported cases), and must be user-visible. Fallback never blocks the
workflow and never skips outer gates.

**Gate ordering:** artifact validation must not fail-close solely on this key
before `resolve-config` runs. Invalid/non-string `implementation_driver` yields
a validator warning only; `resolve-config` remains the single authority that
produces the effective native value and fallback evidence (no TypeError on
non-string membership checks).

## Relation to other routing

- `tier_overrides` / `agent_overrides` rebind *which model or executor runs a
  specialist*. They are orthogonal to `implementation_driver`.
- `executor: codex` on a single agent (see `executor-routing.md`) is a
  per-specialist work-order path. `implementation_driver: codex-work-loop` is a
  whole-phase opt-in for Implement + review remediation. Do not confuse them.
- Codex-specific CLI invocation, isolation flags, and work-loop product details
  belong only in `adapters/codex/README.md` and Codex getting-started docs.
