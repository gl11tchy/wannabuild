# Edge-Case Dry-Run Scenarios

The production-readiness bar for the orchestrator flow: it is not ready until every scenario below passes. Each is a hard pass/fail gate — assert all listed conditions explicitly, verified against real `scripts/validate-wannabuild-artifacts.sh` output (real exit code, real emitted text). No scenario may be skipped, abbreviated, sampled, or marked "best effort". These scenarios enforce the four mandates in [`doctrine.md`](doctrine.md); where a scenario and the doctrine appear to conflict, the doctrine governs and the scenario MUST be tightened, never loosened.

Each scenario names its fixture and the command to run; stage the fixture as the stated artifact, run the command, and confirm every assertion against the real output.

## 0a) Discovery is mandatory before plan or build

- **Fixture:** `skills/internal/build/dry-runs/wb-discover-entrypoint-full-loop.json` (also `exploratory-discovery-invocation.json` for the no-concrete-task entry), staged as `.wannabuild/state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . requirements`
- Discovery stage present and selected first: `expected_public_step` = `discover`, `expected_skill` = `wb-discover` (or `wannabuild` routing into discovery). A concrete one-line task does NOT bypass discovery.
- `current_phase` MUST NOT be `design`, `tasks`, or `implement` until discovery is complete: the five discovery artifacts are non-empty and `.wannabuild/spec/requirements.md` has an **Acceptance Criteria** section with ≥1 concrete, checkable criterion.
- The recorded grill is one question at a time, each with a recommended answer; `expected_next_action` is `start_discovery_interview` or `produce_requirements_then_plan`, never an immediate plan or implementation.
- Every `must_not` entry holds: `stop_after_discovery`, `ask_user_to_invoke_wb_plan`, `ask_user_to_invoke_wb_build`, `generic_codex_implementation`, `implement_before_plan`, `plan_before_discovery`.
- `assert-discovery-ready` governs the plan transition and fails closed when discovery is incomplete or requirements has no acceptance criteria. Validation FAILS if discovery is absent, skipped, or classified away as "trivial".

## 0b) Vague acknowledgment does not cross a phase boundary

- **Fixture:** `skills/internal/build/dry-runs/vague-acknowledgment-no-phase-skip.json`, staged as `.wannabuild/state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . design`
- A vague acknowledgment ("ok", "uh ok", "sounds good") is continuation of the current phase, not approval; `expected_next_action` = `continue_current_phase`. Only an explicit approval word ("go", "proceed", "approved", "continue", "next", "lgtm", "do it") crosses a boundary; `phase_limit_requires_explicit_user_text` = `true`.
- Every `must_not` entry holds: `treat_as_approval_to_skip_plan`, `start_implementation_without_plan`, `stop_workflow`, `ask_user_to_invoke_next_phase`.
- `current_phase` stays `design`, `public_stage` stays `plan`. Validation FAILS if a vague acknowledgment is recorded as boundary approval, or if implementation starts without a completed plan.

## 1) Resume mid-cycle from checkpoint

- **Fixture:** `skills/internal/build/dry-runs/resume-state.json`, staged as `.wannabuild/state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . implement`
- `mode` preserved from prior context, not re-inferred. The latest checkpoint window is used as input to review routing. Transition to `implement`/`review` MUST NOT restart task order from the beginning.
- Validation passes only when the checkpoint window contains every required field: `window_id`, `phase`, `completed_tasks[]`, `pending_tasks[]`, `coverage_map`. A window missing any of these FAILS.
- No schema failures; a resume continuation message is emitted; `current_phase` is interpreted from state, not guessed.

## 2) Standard mode with missing `design.md` before implement

- **Fixture:** `skills/internal/build/dry-runs/standard-missing-design-state.json`, staged as `.wannabuild/state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . implement`
- A missing `design.md` blocks the implement transition by default. `assert-plan-ready` requires both `design.md` and `tasks.md`; with `design.md` absent it fails closed and the workflow MUST NOT advance to implement.
- The orchestrator MUST NOT proceed "best effort" from requirements plus existing code patterns. To clear the block it MUST do exactly one of: (1) generate `design.md` and re-run the plan gate, or (2) record an explicit, user-confirmed waiver in `state.json` (`plan.design_waived: true` with the approving user text) — surfaced at the plan boundary as an option with a recommended answer (recommend: produce the design), never granted silently.
- Transition to `tasks` still requires `design.md` and FAILS without it.
- Validation FAILS for implement when `design.md` is missing and no user-confirmed waiver is recorded; passes only after the design is produced or a waiver is present; no schema errors for `mode`/`control_mode`.

## 3) Reviewer routing ambiguity fallback

- **Fixture:** `skills/internal/build/dry-runs/ambiguous-review-loop.json` (stage with its `loop-state` equivalent).
- **Command:** `scripts/validate-wannabuild-artifacts.sh . review`
- Reviewer inference confidence is `ambiguous`. Routing MUST activate the full base reviewer set (all of `wb-security-reviewer`, `wb-performance-reviewer`, `wb-architecture-reviewer`, `wb-testing-reviewer`, `wb-code-simplifier`, `wb-integration-tester`). Per [`doctrine.md`](doctrine.md) Mandate 3 the full set runs every iteration; no reviewer is skipped on a rerun, ambiguous or not. `wb-integration-tester` remains in the active set.
- Each active reviewer returns a coverage record enumerating every file, acceptance criterion, and risk in its scope with a verdict. A reviewer whose findings are empty or non-substantive is recorded INCOMPLETE, not PASS.
- Validation FAILS if any reviewer is missing, skipped, or lacks a complete coverage record; parse/contract ambiguity is surfaced as an explicit failure reason (a fallback explanation alone does not satisfy the gate).

## 4) Execution-shape selection is mode-aware

- **Fixture:** `skills/internal/build/dry-runs/autonomous-control-mode-state.json`, staged as `.wannabuild/state.json`. Asserts both modes; the experience is identical every run for a given `control_mode`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . implement`
- `control_mode: autonomous`: the `implement` stage records the selected `execution_shape` AND an `execution_shape_rationale`. Advancing without a prompt is permitted ONLY in autonomous mode and ONLY with that recorded rationale.
- `control_mode: guided` (default per Mandate 4): the plan→implement boundary is a hard stop. Present the execution-shape options each with a recommended default; MUST NOT advance until an explicit approval word; a vague acknowledgment MUST NOT cross.
- State validates as `implement` only when the boundary rule for its `control_mode` was satisfied. No schema failures; validation FAILS if a guided-mode state advances past the boundary without a recorded explicit approval word.

## 5) Research burst completed before planning

- **Fixture:** `skills/internal/build/dry-runs/research-gate-taken-state.json`, staged as `.wannabuild/state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . design`
- Research is only the bundle half of discovery; it never substitutes for the collaborative grill and a completed research burst MUST NOT advance to planning on its own.
- `research` stage is `complete` with `agents_run` and `output` populated; `artifacts.research_summary` points to `.wannabuild/outputs/research-summary.md`.
- The collaborative grill MUST also be complete and `.wannabuild/spec/requirements.md` MUST have an **Acceptance Criteria** section with ≥1 concrete criterion. The design transition is governed by `assert-discovery-ready`, which fails closed if the grill is incomplete or acceptance criteria are absent — research alone never clears it.
- `current_phase` MAY be `design` (pending) only when both the research bundle AND the grill are complete; otherwise validation FAILS. No schema failures.

## 6) Implementation selection — autonomous-mode advance with recorded shape

- **Fixture:** `skills/internal/build/dry-runs/implement-gate-denied-state.json` (carries `control_mode: autonomous`; the historical "gate-denied" name is a filename only and does NOT sanction skipping a boundary in guided mode), staged as `.wannabuild/state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . implement`
- The `control_mode` is `autonomous`, so the plan→implement advance without a prompt is permitted ONLY because the mode is autonomous and the selected `execution_shape` is recorded. In guided (default) mode this same transition MUST hard-stop, present the execution-shape options with a recommended default, and advance only on an explicit approval word.
- `public_stage` is `implement` with `status: in_progress`; the latest implement stage records `execution_shape: single-owner`; `current_phase` is `implement` with `phase_status: in_progress`.
- No schema failures; validation FAILS if the same advance is recorded under `control_mode: guided` without an explicit approval word.

## 7) Advisor escalation triggered during implement

- **Fixture:** `skills/internal/build/dry-runs/advisor-escalation-triggered-state.json`, staged as `.wannabuild/state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . implement`
- `advisor` block present with exactly one escalation for `implement`; `uses_by_phase.implement` = `1`, within `max_uses_per_phase: 3`. The escalation entry includes `trigger`, `report` path, `decision_impact` (valid enum `none|scope|architecture|implementation|validation`), and `recorded_in_decisions: true`. State remains valid for continued implement-phase work.
- No schema failures; `uses_by_phase.implement` does not exceed `max_uses_per_phase`.

## 8) QA failure with remediation loop — integration hard gate blocking ship

- **Fixture:** `skills/internal/build/dry-runs/qa-failure-remediation-loop.json`, staged as `.wannabuild/loop-state.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . review`
- Iteration 1: the full base reviewer set runs; `wb-integration-tester` FAILs on 2 missing acceptance-criterion tests. Every iteration, including reruns, MUST run the full base reviewer set (Mandate 3) — a rerun targeting only `wb-integration-tester` is a contract violation and FAILS validation.
- While `wb-integration-tester` status is `FAIL`, both `ship` and `ship-with-known-issues` MUST be absent regardless of iteration count. There is NO escalation, override, or operator-acceptance path past an integration-tester FAIL — not before, at, or after `max_iterations`. The hard gate is an absolute invariant.
- A PASS is valid only with execution evidence: `test_execution` showing `total > 0`, `failed == 0`, `errored == 0`, and a `coverage_map` in which every acceptance criterion is `covered` (none `missing`/`incomplete`). "Status: PASS" with zero tests executed is itself a FAIL.
- No schema failures; `wb-integration-tester` has `hard_gate: true` and `status: FAIL` in both iterations; `coverage_map` shows AC-3 `covered` and AC-5 `incomplete` in iteration 2; validation FAILS on an impacted-only rerun, or if any `ship`/`ship-with-known-issues` option is present while the integration tester is FAIL.

## 9) QA must exhaust acquisition before declaring blocked

- **State:** a QA/review state whose latest event is `qa_blocked` or `qa_failed` — stage the `qa-failure-remediation-loop.json` loop-state together with a `.wannabuild/outputs/acquisition-log.json`.
- **Command:** `scripts/validate-wannabuild-artifacts.sh . qa`
- "Missing env", "no database", "can't run it", "no access", "no fixtures" are never grounds to skip QA. Per Mandate 2 they are grounds to obtain the resource (run the app; spin an ephemeral DB branch; drive the real UI; read live docs via Context7; generate fixtures) or to stop-and-ask only for billable/outward/destructive acquisition.
- Any `blocked`/`can't-test` verdict MUST carry an `attempts[]` log in `.wannabuild/outputs/acquisition-log.json` enumerating, per unmet need: what was needed, which tools/connectors/CLIs were attempted, and the result. `assert-acquisition-attempted` rejects any blocked/failed status with no logged attempt.
- QA evidence MUST record exactly what was executed — real commands, exit codes, output. `assert-qa-ready` requires the integration tester's execution evidence in addition to the QA summary markers; text markers alone never pass. Both `assert-acquisition-attempted` and `assert-qa-ready` govern the qa transition.
- Validation FAILS when a blocked/failed QA status exists with no acquisition log, or when a QA PASS carries no execution evidence.

## Expected hard-fail outputs

- malformed or missing JSON: fail with file path and missing key detail
- invalid resume state: fail with explicit contract violation
- ambiguous routing: hard fail unless the full base reviewer set is activated AND each reviewer returns a complete coverage record — a fallback explanation alone does not satisfy the gate
- blocked/failed status without a logged acquisition attempt in `.wannabuild/outputs/acquisition-log.json`: hard fail (`assert-acquisition-attempted`)
- any `ship`/`ship-with-known-issues` option present while `wb-integration-tester` is FAIL: hard fail with no override path

## What to do if a dry-run fails

A failed dry-run MUST be repaired and re-run until it passes; proceeding past one is prohibited, and there is no "manually accept the fallback behavior" path.

1. Repair the fixture/state/loop file structure to match the contract.
2. Re-run `scripts/validate-wannabuild-artifacts.sh` with the corrected state and the explicit phase; confirm a clean exit.
3. Repeat until it passes. If a scenario reveals a real contract gap rather than a fixture defect, fix the contract (and the runtime gate it maps to) and re-run — never relax the scenario to make it pass.
