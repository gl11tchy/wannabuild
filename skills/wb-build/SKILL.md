---
name: wb-build
description: WannaBuild implementation phase entrypoint for implementing a concrete plan or task with focused verification and adaptive delegation.
---

# wb-build

## Contract Standard

This prompt follows `docs/contract-standard.md` and inherits the four mandates in
`skills/internal/build/references/doctrine.md`; where this file is silent, the doctrine governs.
Shared contract: purpose, inputs, process, hard gates, evidence, output, handoff, forbidden actions.
Runtime gates fail closed: a FAIL or runtime-unavailable result is a hard stop, never permission to proceed. Specialist judgment is advisory only; it never lowers a gate or substitutes for execution evidence.

Use this phase skill when the user invokes implementation or the active WannaBuild workflow is ready to build. A `wb-build` or `wannabuild:wb-build` invocation starts or resumes the full WannaBuild loop. A "build only" request suppresses only delivery in the Summary phase — every gate below, full self-verification evidence, and the integration hard gate still apply.

## Phase Bootstrap

Before any implementation phase work:

- If no concrete, discovery-backed task exists, do NOT proceed on a one-line goal. Invoke `wb-discover` and complete the mandatory collaborative grill (one question at a time, each with a recommended answer) and the proportionate research bundle first. Discovery fires on every task, including one-line changes; it is never skipped on a "trivial" classification.
- Before editing code you MUST confirm both gates pass, fail-closed, in this order:
  1. `scripts/wannabuild-session.sh assert-discovery-ready <project_root>`
  2. `scripts/wannabuild-session.sh assert-plan-ready <project_root>`
- If `assert-discovery-ready` is not satisfied — discovery missing, incomplete, or based only on a vague goal, or `requirements.md` has no Acceptance Criteria section with at least one concrete checkable criterion — STOP and invoke `wb-discover`. If `assert-plan-ready` is not satisfied, STOP and invoke/complete the WannaBuild planning phase.
- If either gate cannot execute, first attempt to make it run (confirm the script exists, fix permissions, invoke via `bash`, install missing dependencies), logging each attempt and result. Only if it still cannot run may you stop, reporting every attempt.
- After both gates pass and **before any implementer spawn or code edit**, bind `implementation_driver`: run `scripts/wannabuild-session.sh resolve-config <project_root>`, read `implementation_driver` (`value` + `source` + any `fallbacks[]`), and record the effective value and every fallback in `.wannabuild/decisions.md`. Effective `native` (absent config → default) preserves the host-native implementation path. Effective `codex-work-loop` on a supported host with an available driver invokes that adapter **once** with `WB_IMPLEMENTATION_DRIVER_ACTIVE` set for the session and only bounded repo artifacts (spec requirements/design/tasks, checkpoints, diff/allowlist, reviewer verdicts) — never parent conversation history. Unsupported host, unavailable integration, invalid value, or recursive invocation falls back visibly to native (WARNING + decisions.md) without weakening review, signed integration evidence, QA, phase, or delivery gates. Follow the implement contract and `skills/internal/build/references/implementation-drivers.md`.
- Work in the current checkout by default. Create an isolated worktree only when the user requests it, selects implementation-time isolation, requests parallel implementation, or the change touches migrations, shared state, or release config; record which condition applied. Never create a worktree on a judgment call absent one of these. If isolated, use `scripts/wannabuild-workspace.sh --json` and continue inside the reported `workspace_path`, repairing that script (path, permissions, `bash`) and logging the attempt before any stop.

## Purpose

Implement the requested change in micro-steps with evidence that the work satisfies the goal.

## Defaults

- Keep changes surgical and consistent with the existing codebase.
- Use a single owner unless acceptance criteria map to files or modules with no shared edits; only then fan out, recording the disjoint mapping — and any other delegation rationale — whenever sub-agents are used.
- Preserve active WannaBuild workflow state across turns until the task is complete or the user explicitly exits or stops.
- Do not revert to generic implementation behavior; use the WannaBuild implementation contract.

## Flow

1. Surface every assumption and success criterion that affects scope, product, data, or security as an explicit list, each with your recommended answer, and confirm them with the user before implementing. Proceed unilaterally only on purely mechanical, reversible details.
2. Inspect the relevant code and tests, and inspect or provision the live dependencies the change touches — database state, env vars, fixtures, and external services — via the available connectors, MCP servers, or CLIs. Do not assume a dependency's state; verify it.
3. Implement the smallest coherent slice. Do not leave a placeholder, stub, mock, or to-do standing in for required behavior; an unfinished dependency must be acquired or built, not faked.
4. Verify the slice. You MUST run, in fixed order, every check that applies and ALL must pass before continuing: (a) lint, (b) type/build, (c) the full relevant test suite, (d) the change exercised against a real running instance — start the app, hit the endpoint, or drive the UI in a real browser. A "manual check" never substitutes for any of these. Scope adapts to the diff (more tests on a larger change), but which checks run does not.
5. Before claiming the task blocked, untestable, or dependent on a missing resource, you MUST first exhaust real acquisition and log exactly what you tried and the result to `.wannabuild/outputs/acquisition-log.json`: provision and seed a database via the available connector or CLI (Supabase/Neon branch), run the app locally, stand up a preview environment, drive a real browser, generate fixtures, or read live docs via Context7. "Missing env", "no access", and "can't test" are grounds to obtain the resource or — only for billable, outward-facing, or destructive acquisition — to ask the user, never to stop. `assert-acquisition-attempted` rejects any blocked status with no logged attempt.
6. After implementation you MUST hand off to validation and QA. The integration tester is the terminal hard gate: its FAIL blocks completion and cannot be overridden, skipped, or rationalized away — there is no override path, and a "build only" request does not bypass it. A PASS is valid only with execution evidence: tests actually ran (`total > 0`, `failed == 0`, `errored == 0`) and every acceptance criterion is covered.

## Output

Prefer concise summaries. Write implementation artifacts to files and keep final responses focused on what changed and how it was verified, including the exact commands run, their exit codes, and output — not assertions that checks "should" pass.

In full-loop mode, continue automatically through implementation, validation, and QA without stopping for mechanical steps. Pause for the user ONLY when: an assumption with scope, product, security, or cost impact is unconfirmed; a discovery or plan gate failed; acceptance criteria conflict; or you have reached a public phase boundary. Within a phase, run to completion exhaustively — do not pause mid-execution for checkpoints and do not stop early on review or QA burden.

At each public phase boundary (Discover → Plan → Implement → Review → QA → Summary), present what the phase produced, name the next phase, and hard-stop for an explicit approval word ("go", "proceed", "approved", "continue", "next", "lgtm", "do it"). A vague acknowledgment ("ok", "sure") continues the current phase; it never crosses a boundary.
