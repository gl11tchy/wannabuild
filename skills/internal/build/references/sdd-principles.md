# Spec-Driven Development (SDD) Principles

## Core Philosophy

Every line of code traces back to a specification. Specs are the source of truth that drives implementation and validates results — not documentation written after the fact.

## The SDD Pipeline

```text
Requirements → Design → Tasks → Implement → Review → Ship → Document
     ↑            ↑        ↑         ↑          ↑
     └────────────┴────────┴──────────┴──────────┘
              Specs are the backbone
```

Every phase reads from specs and writes to specs. Nothing happens outside the spec chain.

## Three Spec Artifacts

### 1. Requirements Spec (`spec/requirements.md`)

**What** to build and why. Written in user language: vision brief, audience, desired experience, core flows, feature priorities, assumptions, open questions, non-goals, user stories/JTBD with acceptance criteria, integration test scenarios, explicit scope (in/out), success metrics.

### 2. Design Spec (`spec/design.md`)

**How** to build it. Written in technical language: architecture decisions with rationale, tech stack with trade-offs, data models and API contracts, testing strategy (framework, boundaries, mocks), risk register with mitigations.

### 3. Task Spec (`spec/tasks.md`)

**Do** — the ordered, atomic work: each task targets specific files, maps dependencies when needed, includes required integration tests, is complexity-sized (S/M/L), with critical path identified when it affects sequencing.

## SDD Rules

- **0. Discover before specs.** No spec is written until a mandatory, collaborative discovery grill resolves vision, scope, success signals, and acceptance criteria with the user (doctrine Mandate 1). `assert-discovery-ready` blocks Plan until requirements carries acceptance criteria.
- **1. Specs before code.** No implementation begins until requirements, design, and tasks are specified. The implementer works from `spec/tasks.md`, not from memory or conversation.
- **2. Tests prove specs.** Integration tests are the executable form of acceptance criteria. A feature without tests is an unverified claim.
- **3. Review against specs.** The FULL reviewer set validates code against `spec/requirements.md`, each reviewer covering the entire changed surface (never a sample). The integration-tester agent is the terminal hard gate: no tests = no ship, and a PASS is valid only with execution evidence (tests ran; every acceptance criterion covered).
- **4. Specs evolve.** When implementation reveals new requirements or design changes, update the spec first, then the code.
- **5. Minimal viable spec.** As detailed as needed, no more. Clarity, not ceremony.

## Integration Testing

Integration tests verify the thing you built works as a whole — the layer where most tests live (above unit, below E2E). Good ones cover meaningful user workflows plus error paths, boundary conditions, and empty states; stay isolated (no shared mutable state) and readable as documentation.

They run against real, acquired resources — a running app, a real (local or ephemeral) database, a real browser. "I couldn't test it, the environment was missing" is never acceptable: acquire the resource or ask the user for billable/outward acquisition, and log the attempt in `.wannabuild/outputs/acquisition-log.json` (doctrine Mandate 2). Do not mock a dependency away to avoid acquiring it; mock only true external third parties you genuinely cannot stand up.

## Spec Artifact Formats

### requirements.md

```markdown
# Requirements Spec
## Vision Brief
[What the user wants to create, why it matters, and what great should feel like.]
## Audience and Use Context
## Desired Experience and Feel
## Core User Flows
## Feature Inventory and Priorities
## User Stories / Jobs To Be Done
- As a [user], I want [feature], so that [value]
## Acceptance Criteria
- [ ] Criterion 1
- [ ] Criterion 2
## Scope
### In Scope
### Out of Scope
## Integration Test Scenarios
### [Flow or Story Name]
- **Happy path:** [expected flow and assertion]
- **Failure path:** [failure mode and expected behavior]
- **Edge cases:** [boundary conditions]
## Assumptions and Open Questions
## Delegation Rationale
## Success Metrics
```

### design.md

```markdown
# Design Spec
## Architecture
## Tech Stack Decisions
| Decision | Choice | Rationale |
## Data Models
## API Contracts
## Testing Strategy
### Test Framework
### Integration Boundaries
| Boundary | Components | Real or Mock (prefer real; mock only true external third parties) |
### Test Data Strategy
### CI Pipeline Requirements
## Risks
| Risk | Probability | Impact | Mitigation |
## Constraints
```

### tasks.md

```markdown
# Task Spec
## Tasks
### Task 1: [title]
- **Status:** pending | in-progress | complete
- **Files:** [target files]
- **Dependencies:** [task numbers]
- **Acceptance:** [how to verify]
- **Integration Test:** [required test(s) — what scenarios to cover]
- **Complexity:** S/M/L
## Critical Path
## Parallelization Opportunities
```
