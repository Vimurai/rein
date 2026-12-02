# Domain Blueprint: Engineering Standards

> [!IMPORTANT]
> Proactive architectural enforcement of clean code, reusability, and maintainability in the Rein codebase.

## Goal & Architecture
Establish an automated quality-control layer that prevents "architectural drift" and sub-standard code, ensuring all engineering work follows strict reuse and cleanliness principles.

## Core Concept
- **Architectural Friction**: Introducing automated gates in the commit pipeline (CI/pre-commit) that demand structural compliance before code is accepted.
- **Delegated Architecture**: Mandatory reuse of `src/shared/` components for common logic.

## Components
1. **Standards-Checker**: CLI tool (`node scripts/standards.mjs`) that parses `standards.json` and validates staged changes.
2. **Critic-Clean-Code**: An agent persona specialized in heuristic-based code structure analysis (heavier than linter, lighter than manual review).
3. **Standards-Registry**: `src/shared/standards.json` defining the formal rules (complexity thresholds, naming patterns, file-size limits).

## Data Model
- `StandardRule`: `{ rule_id, severity, threshold, description, auto_fix_available }`.
- `ComplianceReport`: `{ file_path, status, violated_rules: [] }`.

## API / Interface Contracts
- `validateStandards(diff_path: string) -> ComplianceReport`: Invoked by pre-commit hook.
- `reportDrift(report: ComplianceReport)`: Emits structured warnings to `rein-review` synthesizers.

## Security
- **Trust Boundaries**: The `standards-checker` only introspects code structure; it MUST NOT evaluate business logic or secrets.
- **Integrity**: `standards.json` is immutable without a Tier 3 Architect ruling.

## Execution Constraints
- **Performance**: Standard validation must complete in < 200ms per commit.
- **Concurrency**: Standards checker runs in parallel with existing linting/test gates.

## Rollback Plan
- Disable the pre-commit hook via `hooks/pre-commit.sh` (flag `REIN_SKIP_STANDARDS=1`).
- Revert the `registry.json` change that registers the new `critic_clean_code` agent.

## E-## Task Breakdown
- E-83: Create `src/shared/standards.json` and implement the `standards-checker` CLI utility.
- E-84: Develop the `critic_clean_code` persona and integrate it into the `rein-review` flow.
- E-85: Update `hooks/pre-commit.sh` to enforce the new standards gate.

> The sections below are rationale. The rules themselves have one copy, in
> `src/claude/rules/engineering-standards.md` (installed as `.claude/rules/engineering-standards.md`; D-082 r5).

## Subshell State (D-064 §2, 2026-09-10)
Why: three incidents in two sprints had the same shape. A helper was called as `$(helper …)` and the state it set evaporated with the subshell (a baseline cache, the cleanup registry, an output-capture stamp). No mechanical lint is funded: the pattern is too idiomatic to grade without over-blocks (D-056 R3). Revisit on a fourth incident.
Rule: the rule file, "Subshell state (D-064 §2)".

## `validateFile` Is the Only Public Entry (D-071 §5, 2026-09-13)
Why: E-250 moved marker suppression and by-name exemption out of the rule handlers and into
`validateFile`, applied after a rule has produced its finding. That ordering is the whole
mechanism, because a marker consumed inside a handler leaves nothing to count (D-065). The
consequence is a sharp edge: `RULE_REGISTRY` handlers return raw findings, so a direct caller
sees findings the shipped checker does not. `leaked_state_test` E-241.04a hit this on the day
E-250 shipped: it called a handler with a fabricated `{rule_id}` literal, lost both the
suppression and the `suppression_aliases`, and went red against a repo the real checker calls
clean. Suppression in two places is counting in two places, which is how the D-065 defect returns.
Rule: the rule file, "`validateFile` is the only public entry (D-071 §5)".

## Suppressions and Exemptions (D-065, 2026-09-10)
Why: a loosened pattern silently reduces coverage everywhere, and a narrowed scope drops files that should stay covered. An explicit marker or a by-name exemption is greppable, and the checker summary reports active suppressions per rule, so a growing count is itself visible. For check code the fixture runs on both bash 3.2 and CI's shell before the rule is called green.
Rule: the rule file, "Suppressions (D-065)" and "Fixture-first for check code".
