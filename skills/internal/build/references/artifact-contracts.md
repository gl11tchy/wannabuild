# Build Artifact Contracts

WannaBuild runtime data in `.wannabuild/` is interpreted from these contracts. Field types, enums, required-key lists, and formats for the JSON artifacts are enforced by the schemas below and `scripts/validate-wannabuild-artifacts.sh`; this file records the paths, the semantics schemas cannot encode, and the behavioral rules gates enforce.

## Schema Sources

- `../schemas/state.schema.json`, `../schemas/loop-state.schema.json`, `../schemas/review-verdict.schema.json`
- `../schemas/checkpoint.schema.json`, `../schemas/config.schema.json`, `../schemas/workspace.schema.json`
- `../schemas/plan-options.schema.json`, `../schemas/test-evidence.schema.json`, `../schemas/acquisition-log.schema.json`

## Discovery artifacts (Mandate 1)

Discovery is gated by `assert-discovery-ready`, which fails closed until all of these exist and are non-empty:

- `.wannabuild/outputs/discovery/feasibility.md`
- `.wannabuild/outputs/discovery/alternatives-competition.md`
- `.wannabuild/outputs/discovery/failure-forecast.md`
- `.wannabuild/outputs/discovery/followup-questions.md`
- `.wannabuild/spec/requirements.md` — must contain an **Acceptance Criteria** section with at least one concrete criterion (an unmeasurable brief does not pass)

State records discovery progress under `state.discovery` (`interview`; `research.{feasibility,alternatives_competition,failure_forecast}`; `followup_questions`; `synthesis`), each with `status: "complete"` and the artifact path. Plan is blocked until these are present.

## `.wannabuild/outputs/plan/` (Plan phase — adversarial options)

Optional, produced by `wb-plan-options` and rendered by `scripts/wb-render-plan-html.sh`:

- `plan-options.json` — N (2–5, default `plan_adversarial_count`) adversarial plan options; shape enforced by `plan-options.schema.json`. `validate-wannabuild-artifacts.sh` validates it whenever it exists.
- `adversarial-plans.html` — a self-contained render of `plan-options.json` (inline CSS, no network references), best-effort opened in the browser at the Plan boundary; non-blocking.

State records the chosen option under `state.plan_options` (`artifact`, `html`, `chosen_id`).

## `.wannabuild/state.json`

Required core keys, enums, timestamp formats, and the `public_stage_history` / `phase_history` record shapes are enforced by `state.schema.json`; the advisor block and its `escalations[]` required fields (`phase`, `trigger`, `report`, `decision_impact`, `recorded_in_decisions` with the `decision_impact` enum) are likewise schema-enforced.

**Update rule (not schema-enforced):** always merge-update, never full replacement. Preserve unknown keys and nested metadata. Each phase writes only its own fields.

## `.wannabuild/loop-state.json`

Required core keys (`current_iteration`, `max_iterations`, `base_reviewer_count`, `status`, `iterations`), the optional `mode`, and the iteration record shape (`iteration`, `timestamp`, `active_reviewers`, `verdicts`, `pass_count`, `fail_count`, optional `feedback_sent`) are enforced by `loop-state.schema.json`.

**`status` meanings (semantics, not schema-enforced):**

- `approved`: unanimous PASS from the FULL reviewer set in the latest iteration, with integration execution evidence.
- `blocked`: routing cannot proceed without explicit user action; a resource blocker requires a logged acquisition attempt (`assert-acquisition-attempted`).
- `escalated`: loop hit max iterations or a hard block condition.

## Reviewer verdict JSON

Agents in `review` write to `.wannabuild/review/<agent>-iter-<N>.json`. Required fields (`agent`, `status` PASS|FAIL, `summary`, `issues[]` with `severity`/`issue`/`recommendation` plus optional `file`/`line`) and the integration-tester extras (`hard_gate: true`, `test_execution`, `coverage_map`) are enforced by `review-verdict.schema.json`.

**Not schema-enforced:** each reviewer covers the entire changed surface, and its `summary` states what it covered. A verdict that examined only part of the diff is incomplete and must not be returned as PASS.

## Runtime-recorded test evidence

`.wannabuild/review/wb-integration-tester-iter-<N>.evidence.json` (shape: `../schemas/test-evidence.schema.json`) is written ONLY by `wb-runtime record-test-evidence` (or `hooks/wannabuild-route.py record-test-evidence` on installs without the binary). The recorder executes `config.integration_test_command` itself and records the command, exit code, output SHA-256 (full output in the sidecar `.evidence.log`), timing, a hash of the current spec files, and an HMAC computed with a machine-local key stored outside the project tree (`~/.wannabuild/evidence.key`).

`assert-review-ready` and `assert-qa-ready` accept an integration PASS only when the matching record verifies: valid HMAC, `exit_code == 0`, `spec_hash` equal to the current spec, and `command` equal to the current configured test command. Agents and orchestrators never write this file by hand; a hand-written or edited record fails verification. `WB_EVIDENCE_MODE=fixture` skips this verification for committed example fixtures only, and every fixture-mode pass is loudly labeled in gate output and events.

The schema documents the record's shape for reference; integrity is enforced by the runtime's HMAC verifier (and its Python mirror), not by `validate-wannabuild-artifacts.sh`, which deliberately skips `*.evidence.json` — a signed record's integrity is its signature, not a shape check.

## `.wannabuild/checkpoints/*.md`

Checkpoint files are evidence logs, not pure JSON (validate by parser). Required metadata lines: `Task:`, `Step:`, `Changed Files:`, `Verify:`, `Result:`, `Next:` (enumerated in `checkpoint.schema.json`).

## `.wannabuild/config.json`

Optional configuration overriding workflow defaults. All keys, types, enums, and defaults are enforced by `config.schema.json` (`additionalProperties: false`). The rules below are NOT captured by the schema and govern regardless of its defaults:

- `integration_test_command` (string): the shell command the runtime executes via `wb-runtime record-test-evidence` to produce signed integration evidence. Plan should record it from `design.md`'s test strategy; if Plan did not, `wb-integration-tester` sets it from the canonical command it identifies in Step 0. Review and QA gates fail until a verifying evidence record exists for it. **Must be set before QA can pass.**
- `skip_phases`: may only contain non-core phases. Core gates (discover, plan, review, QA) cannot be skipped — the runtime gates block them regardless of this setting, even though the schema enum permits `review` as a value.
- `adaptive_review_reruns` and `review_rerun_policy` are **deprecated and ignored**; effective behavior is always `full_set` (the full reviewer set runs every iteration), and `impacted_plus_integration` is not honored by `assert-review-ready` — regardless of the schema's legacy defaults.
- `review_context_scope`: each reviewer always receives the full diff for the files it must cover; changed files are never withheld.
- `tier_overrides` / `agent_overrides`: rebind execution only — never tier selection, specialist prompts, or output contracts. An agent override beats its tier override. Config resolution merges a user-level `~/.wannabuild/config.json` (same schema) with this file per key — the project value wins where both define a key; global keys the project is silent on still apply. The orchestrator resolves effective routing with `scripts/wannabuild-session.sh resolve-config <project_root>` before spawning specialists; an unreachable executor or malformed binding falls back loudly to the adapter default (recorded in `.wannabuild/decisions.md`) and never blocks. Executor tasks follow `references/executor-routing.md`.
- `implementation_driver` (optional string: `native` | `codex-work-loop`): opt-in implementation driver. **Absent means native** — the product default is unchanged. Resolved as a scalar (global then project, project wins) by `resolve-config`, which always emits an explicit effective value and `source` (`default` | `global` | `project`). Core lifecycle, ownership split, bounded handoffs, recursion guard, and fallback rules: `references/implementation-drivers.md`. Host-specific mechanics (e.g. Codex Work Loop CLI) belong only in that host's adapter contract — never in core. External drivers may fulfill **Implement** and **review remediation** only; WannaBuild remains outer owner of discovery, plan, the full reviewer set, signed integration evidence, QA, phase transitions, delivery approval, and Summary. Handoffs are bounded repo artifacts (spec, tasks, checkpoints, diff, reviewer verdicts) — never parent conversation history.

## `.wannabuild/workspace.json`

Created only when implementation-time worktree isolation is selected; tracks the isolated git worktree. Required keys (`workspace_id`, `source_repo`, `source_branch`, `workspace_path`, `branch_name`, `dirty_snapshot`) and their formats are enforced by `workspace.schema.json`.

## `.wannabuild/outputs/*.md` and `review/*.json`

Agents always write full output to files and return a one-line status to the orchestrator. Only synthesis logic consumes these files for deterministic state transitions.

## `.wannabuild/outputs/qa-summary.md`

Written by the orchestrator during the QA stage; required before the Summary stage may emit. QA does not pass on this file's existence or text markers alone: `assert-qa-ready` validates **content and execution evidence** — the summary must carry positive `status`/acceptance/integration markers AND the `wb-integration-tester` verdict must show tests actually ran (`test_execution.total > 0`, `failed == 0`, `errored == 0`) with every acceptance criterion `covered`. A summary that claims PASS without executed, covering tests is rejected.

Recommended content:

```md
# QA Summary
## Acceptance Criteria Coverage
- [ ] Criterion 1 — covered by <test_file>
## Integration Behavior
<summary of integration test results>
## Gaps
<any acceptance criteria without passing test coverage>
## Result
PASS | FAIL
```

## `.wannabuild/outputs/acquisition-log.json`

Records resource-acquisition attempts (doctrine Mandate 2). Required before any `blocked`/`failed` state is accepted — `assert-acquisition-attempted` rejects a blocker with no logged attempt. An array of entries with `need`, `tools_tried[]`, `result` (shape enforced by `acquisition-log.schema.json`).

## `.wannabuild/outputs/advisor/*.md`

Advisor escalation reports — optional compact guidance artifacts, not user-facing output. Path and full report schema (including `Acquisition Attempted` and `Stop Signal Justification`) are defined in [advisor-escalation.md](advisor-escalation.md). If `Record In Decisions` is `yes`, append a concise decision to `.wannabuild/decisions.md`.
