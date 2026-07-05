# Executor Routing

Governs what the orchestrator does when `resolve-config` binds a tier or agent
to an external executor. The only schema-valid executor today is `codex`.
Contracts live in the owning skill; this file bounds the executor path only.

## When this path applies

`scripts/wannabuild-session.sh resolve-config <project_root>` returned a binding
of shape `{"executor": "codex"}` for the specialist about to be spawned, and the
resolver reported the executor reachable. Every other case — string binding,
no binding, or a resolver fallback — uses the host's normal subagent spawn with
the adapter default or the resolved model name.

## Work-order contract

The orchestrator translates the specialist task into a self-contained work
order and runs it via `codex exec` with a workspace-write sandbox (e.g.
`--sandbox workspace-write`) from the project root — never a broader
permission mode. The work order MUST contain, explicitly:

1. **Goal** — the specialist's task in one paragraph, with phase context.
2. **File list** — exactly which files may be read and which may be created or
   edited; everything else is out of bounds.
3. **Acceptance criteria** — the checks the specialist contract requires,
   stated as verifiable outcomes.
4. **Verification commands** — the commands the executor must run before
   finishing (tests, linters), with expected exit codes.
5. **Output path** — the exact `.wannabuild/outputs/` or `.wannabuild/review/`
   artifact the specialist contract requires, and the requirement to end with a
   single status line.

## Post-run verification (orchestrator, mandatory)

- Confirm the required artifact exists at the stated path and is non-empty.
- If the executor wrote its result to stdout instead, the orchestrator persists
  it to the required path itself before proceeding.
- Synthesize the single status line from the artifact if the executor did not
  return one.
- Record the routing decision (agent, binding, source) in
  `.wannabuild/decisions.md`.

## Failure and fallback

- Executor run fails, times out, or produces no usable artifact → re-run the
  task once through the normal host subagent path on the adapter default
  binding, record the fallback in `.wannabuild/decisions.md`, and emit a
  visible notice. Fallback never blocks the workflow and is never silent.
- Repeated executor failures in one phase → stop routing to that executor for
  the remainder of the phase and record why.

## Bounds

- Scope is the single configured executor case. No load balancing, no
  multi-executor fan-out, no proxy layer.
- Executor routing never applies to the advisor (read-only, no tools) or to
  the orchestrator itself.
- Gate semantics are unchanged: work produced via an executor faces the same
  reviewer set, integration hard gate, and evidence requirements as host
  subagent work. Cost note: executor runs are billed by the external CLI's
  account; work orders should stay scoped to the specialist task.
