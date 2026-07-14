# Codex Adapter

Primary WannaBuild adapter.

Use the repo directly:

- `AGENTS.md`
- `skills/`
- `agents/`
- `scripts/`

Advisor escalation and delegation are model-agnostic in core. In Codex, map WannaBuild capability tiers and reasoning effort to the available model/reasoning controls; otherwise rely on the `.wannabuild/outputs/` reports, `.wannabuild/decisions.md`, and `state.json` contracts.

## Install

### npx (recommended)

```bash
npx wannabuild --codex
```

This links the repo-native skills into `~/.codex/skills/` and places a
prebuilt, checksum-verified `wb-runtime` at `~/.codex/bin/wb-runtime` — no Rust
or cargo required. Then restart Codex and start with natural language:

```text
I want to build a Stripe billing flow for my SaaS
```

### From source (contributors)

```bash
./scripts/install-codex-skill.sh
```

From a dev clone the installer builds `wb-runtime` with cargo before copying it
into `~/.codex/bin/`; with a prebuilt binary it copies that instead and skips
cargo.

Codex should select the installed WannaBuild skill automatically when natural-language prompts match build, planning, debug, review, QA, ship, or open-ended ideation intent. `$wannabuild` and the `wb-*` skills are explicit shortcuts and phase entrypoints into the full loop by default. Codex does not use Claude Code hooks; it resolves the host-neutral Rust `wb-runtime` from `~/.codex/bin` (add it to `PATH` if Codex cannot find it), and `scripts/wannabuild-session.sh assert-plan-ready <project_root>` fails closed if that runtime cannot execute.

Verify the repo-native contract:

```bash
./scripts/wannabuild-doctor.sh
./scripts/validate-wannabuild-dry-runs.sh
```

## Optional: `implementation_driver: codex-work-loop`

Core config key (host-neutral defaults and lifecycle):
[skills/internal/build/references/implementation-drivers.md](../../skills/internal/build/references/implementation-drivers.md).

**Default is unchanged:** omit the key or set `"implementation_driver": "native"`.
Host-native implementers run as today.

**Opt-in** (global `~/.wannabuild/config.json` or project `.wannabuild/config.json`;
project wins):

```json
{ "implementation_driver": "codex-work-loop" }
```

### What Codex Work Loop may do

When effective `value` is `codex-work-loop` on the Codex host:

1. WannaBuild still owns discovery, plan, phase boundaries, the full reviewer
   set, signed integration evidence, QA, delivery approval, and Summary.
2. Codex Work Loop fulfills **Implement** and **review remediation** only —
   code, tests, and checkpoints for planned slices, and fixes from reviewer
   verdict reports under `.wannabuild/review/`.
3. Start the driver **once** per implementation or remediation session. Export
   `WB_IMPLEMENTATION_DRIVER_ACTIVE=codex-work-loop` for the session so nested
   `resolve-config` calls force native (no recursive re-entry).
4. Hand the driver only bounded artifacts: `spec/`, `tasks.md` slices,
   checkpoints, the slice file allowlist / diff, and reviewer verdict JSON.
   **Never** paste parent conversation history or unrestricted chat context.
5. After the driver returns, WannaBuild resumes Validate → (remediate if
   needed) → QA → Summary with all gates intact.

### Codex-specific operation notes

- Prefer isolated worktrees for driver workers when the host supports them;
  audit landed paths against the task allowlist.
- Package each slice as a self-contained work order (goal, files, acceptance
  criteria, verification commands, required checkpoint/output paths) derived
  from repo artifacts — not from thread memory.
- If the Work Loop integration is unavailable, fails to start, or the host is
  not Codex, fall back **visibly** to native, record the decision in
  `.wannabuild/decisions.md`, and continue. Never skip outer gates on fallback.

This section is adapter-only. Core contracts name the driver generically;
they do not embed Codex CLI flags or Work Loop product internals.

See:

- [docs/codex-getting-started.md](../../docs/codex-getting-started.md)
- [docs/host-capability-matrix.md](../../docs/host-capability-matrix.md)
- [skills/internal/build/references/implementation-drivers.md](../../skills/internal/build/references/implementation-drivers.md)
