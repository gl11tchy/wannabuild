> Internal reference: this preserves the legacy Ship phase contract for orchestrator use; it is not a public top-level Claude-discoverable skill surface.

# WannaBuild: Ship Phase

Phase 6 of 7 in the WannaBuild SDD pipeline. Prepares verified work for delivery, asks the user for the delivery path, executes it, and cleans up.

## Agents (sequential)

| Agent | File | Role |
|-------|------|------|
| PR Craftsman | `wb-pr-craftsman` | Creates PR with spec-referenced description. Runs first. |
| CI Guardian | `wb-ci-guardian` | Monitors CI; gates on the integration suite having run and passed (hard gate). Runs after the PR exists. |

## Trigger Conditions

- Explicit: `/wannabuild-ship`, "Ship it" / "Create a PR" / "Let's merge".
- Implicit: Review phase reaches unanimous PASS → auto-transition to Ship.

## Input

Handoff from Review carries the three spec artifacts and the review result (iterations, final verdict `APPROVED`, all active reviewers passed).

## Execution Flow

Pre-ship checklist (checkpoint evidence complete, all changes committed, branch/workspace ready, no merge conflicts) → PR Craftsman (prepare branch, create PR, reference specs) → CI Guardian (monitor checks, verify integration tests ran, diagnose failures) → PR ready for merge.

## Agent Spawning

```text
// Step 1: Create PR
Task(subagent_type="wb-pr-craftsman")
  prompt: "Create PR. Specs at .wannabuild/spec/. Review approved after {iterations} iterations.
           Write your full output (PR URL, description, summary) to .wannabuild/outputs/pr-craftsman.md.
           Return ONLY: 'COMPLETE — PR #{pr_number} created. Report at .wannabuild/outputs/pr-craftsman.md'"

// Step 2: Monitor CI (after PR exists)
Task(subagent_type="wb-ci-guardian")
  prompt: "Monitor CI for PR #{pr_number}. Confirm the integration suite RAN and PASSED
           in a real environment (green CI job, or a provisioned/local run with captured
           exit code and output). If CI does not run it, run it yourself and gate on that.
           A skipped/absent/errored integration suite is a FAIL that blocks the phase —
           no override. Before reporting any failure as environmental, attempt to obtain
           the missing resource and log the attempt to .wannabuild/outputs/acquisition-log.json.
           Write your full CI report (with execution evidence) to .wannabuild/outputs/ci-guardian.md.
           Return ONLY: 'COMPLETE — CI {passed|failed}, [one sentence]. Report at .wannabuild/outputs/ci-guardian.md'"
```

## PR Description Template

PR Craftsman derives the description from spec artifacts:

```markdown
## Summary
[1-3 bullets from requirements spec]

## Changes
[Grouped by area, derived from tasks spec]

## Spec References
- Requirements: `.wannabuild/spec/requirements.md`
- Design: `.wannabuild/spec/design.md`
- Tasks: `.wannabuild/spec/tasks.md`

## Testing
- Integration tests: [count] written, all passing
- Review: Active-set unanimous PASS in [N] iterations
- Test coverage: All acceptance criteria have integration tests

## Execution Evidence
- Checkpoints reviewed: [count]
- Latest checkpoint window: [task-step range]

## Review History
- Iteration 1 (base set): [[passes]/[active_count] PASS] — fixed [issues]
- Iteration 2+ (adaptive): [[passes]/[active_count] PASS] — approved
```

## CI Guardian: Integration Test Hard Gate

The integration tester is the terminal hard gate (doctrine Mandate 3). CI Guardian MUST confirm the integration suite **ran and passed in a real environment** — a green CI run, or a provisioned/local run with captured exit code and output. This is a blocking gate, not advisory flagging:

- Confirms the integration suite is part of CI configuration **and** that the job actually executed (not skipped, cached-out, or errored).
- Confirms integration tests ran and passed (`total > 0`, `failed == 0`, `errored == 0`), not just unit tests, with the run recorded in `.wannabuild/outputs/ci-guardian.md`.
- If the integration suite is skipped, absent, errored, or did not complete, the result is **FAIL** — it blocks the phase with no override path and no acknowledgment that lets Ship proceed.
- If CI does not run the integration suite, CI Guardian MUST run it locally (or in a provisioned environment per Mandate 2), capture exit code and output, and gate on that real result — never on the mere presence of a test file.

## Delivery Strategy

Delivery is the one decision in this phase that affects outward/destructive behavior, so the orchestrator collaborates: it presents the options with a recommended default and each trade-off, then waits for the user to choose (doctrine Mandate 4). This prompt fires only after the integration hard gate has passed.

> Checks are green and the integration suite passed. How do you want to ship?
> (Recommended: option 2 — it gives a review trail plus CI on the PR.)
>
> 1. **Merge locally** — fastest, but no PR review trail and no PR-level CI.
> 2. **Push branch and create a PR** — RECOMMENDED; gives review plus CI on the PR.
> 3. **Push directly to `origin/main`** — only if the branch is unprotected; bypasses
>    review. Outward action, so it requires explicit confirmation.
> 4. **Stop after local preparation** — leaves verified work committed locally for you
>    to deliver later.

The orchestrator executes only the user-selected path; it never picks silently. After execution, cleanup is **mandatory** with deterministic criteria:

- Remove a temporary worktree once its branch is merged or no longer checked out.
- Delete the topic branch only after its PR is merged or the user confirms abandonment.
- Remove generated transient files under `.wannabuild/tmp/`.
- Verify the tree is clean (`git status --porcelain` empty) and record the final state.

## State Update

Merge into existing state.json (preserving `mode` and all other keys): set `current_phase: "ship"`, `phase_status: "complete"`, `artifacts` (the three specs), a `ship` block (`pr_number`, `pr_url`, `ci_status`, `delivery_strategy`), and `next_phase: "document"`.

## Handoff to Document

Passes `phase: "document"`, `from: "ship"`, the three spec artifacts, and a `ship` block (`pr_number`, `pr_url`, `merge_commit`).

## Edge Cases

Each edge case is an obligation to acquire a resource or collaborate on a decision — never a license to skip PR creation, testing, or the integration gate (doctrine Mandates 2 and 3). Every claimed blocker requires a logged attempt in `.wannabuild/outputs/acquisition-log.json` (`assert-acquisition-attempted`).

- **No remote detected:** Do not skip PR creation by assumption. Run `git remote -v`; if none, present options each with a recommended default — recommended: create a GitHub remote via `gh repo create` and proceed with the PR flow; alternatives: connect an existing remote, or choose merge-locally / stop-after-prep. Record the attempt in the acquisition log.
- **Protected branch:** Present options with a recommendation — recommended: open a PR and request the required reviewers; alternatives: ask an admin to approve, or stop after local preparation. Never attempt a direct push to a protected branch.
- **CI failures:** ANY unresolved failing required check (test, build, lint, infra, env) **blocks** the merge — there is no "only test failures route back" carve-out. Before reporting any failure as environmental/external, CI Guardian MUST attempt to obtain the missing resource per Mandate 2 (provision a DB branch, set required env/vars, generate fixtures, read live docs via Context7) and record each attempt. A test failure routes back to the implementer; an unrecoverable billable/outward/destructive blocker is surfaced to the user — neither is silently shipped past.
- **Merge conflicts:** First attempt an automated rebase/merge, then re-run the full integration suite and re-gate on it. If it cannot be resolved automatically, present the conflicting hunks and ask the user; never ship without the integration suite passing on the resolved tree.
- **No CI pipeline detected:** The phase MUST NOT proceed on acknowledgment alone. CI Guardian MUST first run the full integration suite locally and capture exit code and output, **and** offer to provision CI (GitHub Actions workflow, or a Railway/Vercel build pipeline) as the recommended option. The integration hard gate is satisfied only by a captured passing run; the absence of a pipeline never satisfies it.

## Quality Checklist

- [ ] Checkpoint evidence is complete and reviewable
- [ ] Working tree verified clean via `git status --porcelain` (empty)
- [ ] Integration suite ran and PASSED in a real environment (green CI run OR provisioned/local run with captured exit code and output) — REQUIRED for every delivery path, including merge-locally and stop-after-prep
- [ ] Delivery path confirmed by the user's explicit selection
- [ ] Selected delivery action completed
- [ ] All required CI checks green when a PR or pushed branch is involved
- [ ] Post-delivery cleanup completed (worktrees, topic branch, `.wannabuild/tmp/`, clean `git status`)

## Contract Validation

- PR readiness requires: a verified-clean working tree (`git status --porcelain` empty — if dirty, the agent MUST commit or stash, or surface and ask, before proceeding); committed implementation artifacts; merged checkpoints reviewed from implement phase.
- PR craftsman output MUST include all three spec references AND integration-test proof (the recorded passing run). Missing either is a contract violation that blocks the phase.
- CI guardian MUST verify the integration suite actually ran and passed in CI (or in a provisioned/local run with captured output), not merely that the tests are listed or present locally. A listed-but-not-executed suite is a FAIL.
