# ARCHITECT — Rein after the strip

> The top-level description of Rein as it is on `main` from v0.6.0. Decisions are in
> `.ai/DECISIONS.md`; where this file and a decision differ, the decision wins.
> Owner: the Architect. Rewritten 2026-11-25 (P-53, D-170, D-174); updated to D-193, 2026-12-16.

## 1. What Rein is
Rein adds four things to Claude Code that the platform does not have (D-170). Everything else
was removed; tag `v0.5.0` holds what left.

1. **A durable task ledger.** Tasks, tiers, acceptance text and stamps live in `.ai/state.sqlite`
   and survive sessions. `TASKS.md`, `REVIEWS.md` and `DIGEST.md` are generated views.
2. **DONE by observed acceptance.** A Tier 2 or Tier 3 task closes only after a fresh agent has
   observed each clause of its Acceptance text. Clauses that a command can repeat are recorded
   as checks and replayed at every later close (D-176).
3. **A decision record.** `DECISIONS.md`, `COMM.md` and the blueprints say why the code is as it is.
4. **Two roles with enforced lanes.** An Architect who plans and an Engineer who builds, each in
   its own pane, kept apart by the sandbox and not by instructions.

## 2. Roles and lanes
- **Architect**: writes `.ai/` and `plans/` only. Its session starts in `<project>/.ai`, so the
  sandbox makes nothing else writable (D-172 r2a). It has no network domain and does not push.
- **Engineer**: writes the project, not the Architect's blueprints, `architect.md` or
  `DECISIONS.md`. It cannot write `~/.rein`; the install is the operator's act (D-172 r8).
- **Only the operator widens the Engineer's sandbox**: named entries per project or for all
  projects (`rein sandbox allow`, D-179, D-184). `rein ci run` leaves it with one keypress.
- **The boundary is the role settings file** that `rein pane <role>` passes to `claude --settings`:
  sandbox on, no unsandboxed retry, the write list, the `Edit` deny rules, no bypass mode
  (D-169 r3). A role's provider, model and effort level are in `.ai/roles.json` (D-187); a
  claude role is launched from the install tree's template, not from `.ai/providers.json`.
- **The lane ledger** (`src/shared/lane-ledger.mjs`): the post-commit hook records every commit
  made outside the Architect's lane, and the pre-push hook refuses a pushed commit that changes
  a path outside `.ai/` and `plans/` unless the ledger names it.
- **The seatbelt** (`src/shared/seatbelt.mjs`) is a short advisory list of commands. It is not
  the boundary. The command-text gate was deleted (E-463).
- **Reports, not controls**: `[LANE_CODE]` names files under `.ai/` and `plans/` that are not
  records (D-172 r24). The test runner's guard reports a write under the real `~/.rein`
  (D-174 r16).
- **Proof**: `tests/suites/sandbox_escape_test.sh`, run on the operator's machine at every
  release with 0 FAIL and 0 UNKNOWN (D-172 r6, D-183 r1). Measured on Linux and WSL2 only.
- Pane mode is the only mode (D-171 r1). Details: `docs/role-sandbox.md`.

## 3. The ledger and the DONE gates
- One MCP server: `task-synchronizer-mcp`. Tasks are added with `add_task`, which refuses a task
  without a verb, a tier and an observable Acceptance clause.
- `src/shared/completion-gates.mjs` is the one gate list for DONE:
  - a green `rein ci run` for HEAD, or for an ancestor that differs only in `.ai/`; an ERROR
    run is not a verdict (D-177);
  - Tier 2: `[REVIEW_PASS]`, `[ACCEPT_PASS]` and `[CHECKS_PASS]` for HEAD by the same rule;
  - Tier 3: those and `[SEC_CLEARED]`.
- **Acceptance replay** (`rein recheck`, `acceptance-replay.md`): a check holds, is broken or is
  retired by a named decision or task. It is recorded once and never replaced (D-188 r2).
- A task overtaken by a decision closes with `superseded_by: D-###`.
- **A branch holds `origin/main` before its last stamps are taken**, so the merge commit differs
  from the stamped tip in `.ai/` only (D-174 r25). Only the Architect carries a stamp to another
  commit, under a ruling that names both commits and the check (D-174 r24).

## 4. Review by tier (D-169 r8)
| Tier | What | Review |
|---|---|---|
| 1 | no behaviour change: docs, text, renames | none |
| 2 | everything else | `reviewer`, then `critic_acceptance` |
| 3 | role boundary, install, hooks, secrets, release signing | Tier 2 plus one `security_engineer` round |

A further security round is the Architect's to order, as a re-probe of named payloads with no
discovery (D-164 r6, D-168 r2). Review is checked at task close, not at commit.

## 5. The record
- `rein decide --file <entry>` appends a numbered entry to `DECISIONS.md`. An addendum to an
  existing decision is written into the file by the Architect.
- `rein handoff --to <role> --file <entry>` writes the heading, appends the entry to `COMM.md`,
  archives all but the last ten entries, commits every changed `.ai/` path and prints the wake
  line for `SendMessage`.
- `rein done <id> --summary <text>` closes a task through the gates of section 3.
- `.ai/RULINGS.md` lists the standing rulings by file: one row per ruling, with the checks that
  state it (D-191). The Architect writes a row with the decision, and removes it with the
  decision that ends the ruling. Its commands are ordered and not built yet (section 8).
- Blueprints are written with the `blueprint-writer` skill. Their state is listed in section 9.

## 6. What ships
- **CLI**: `init`, `start`, `pane`, `sync`, `doctor` (with `--fitness`), `add-task`, `done`,
  `handoff`, `decide`, `review`, `recheck`, `ci run` (with `--only`), `ci status`, `sandbox`,
  `state import`, `digest build`, `archive`, plus the release commands and `clean`.
- **Agents (3)**: `reviewer`, `critic_acceptance`, `security_engineer`.
- **Skills (3)**: `blueprint-writer`, `rein-review`, `release-manager` (D-182 cut the rest).
- **Hooks (7)**: session start, waiting signal, state import, pre-commit, post-commit, pre-push,
  pre-tool-use.
- **Packaging**: the agents, skills and hooks ship as one Claude Code plugin; `rein init` writes
  the role settings files, which a plugin cannot carry (E-469).
- **For rein-app**: the waiting signal (`@rein_waiting`, D-160) and `docs/app-contract.md`.
  Neither is ruled: both wait for the operator's answer to the question of D-182 r8.

## 7. CI and releases
- **CI runs once per batch, on the operator's word** (D-170 r1). Not between tasks.
- `rein ci run` is the local run; `--only <name>` runs single suites and certifies nothing.
  Hosted CI on GitHub Actions is the matrix of D-133. The Engineer merges on green hosted CI
  with the stamps recorded (D-169 r1); Dependabot's `actions` pins by D-188 r9 (table: D-189).
- **Releases**: a pull request with the bump and the CHANGELOG; the operator creates and pushes
  the tag; `release.yml` builds the tarball, signs it with minisign and publishes; the Engineer
  verifies the assets with `rein release verify` (D-156, D-173). The signature is on the tarball.
  The git tag is a plain tag (D-173 addendum 1).
- The privacy scan (`src/shared/publish-scan.mjs`) runs at commit and in `privacy.yml`. Its
  accepted residuals are in D-174 r5 and r6.

## 8. The bar and what is not ruled
- `rein doctor --fitness` prints the scorecard of `lean-core.md` §Data Model. A row is done when
  the command says PASS (D-169 r11). Targets: at most 1 MCP server, 6 skills, 4 agents, 950 hook
  lines, 4096 bytes added to a session at start.
- **Left as it is, not ruled**: team mode (`team.json`, claims, the shared log). See
  `team-collaboration.md` and `docs/team-mode.md`.
- **Direction (D-176)**: Rein is the proof layer on top of Claude Code. No feature the platform
  has is rebuilt; a part the platform can replace is reused (the reuse review is ruled, D-182).
  Built first: acceptance replay (E-478 to E-480; revised by D-188 after 20 days). Rulings that
  are checked (D-176 r8) are not a feature of their own: of 156 standing rulings five need such
  a check (`plans/ruling-census.md`, D-190).
- **The ruling index** (D-191, D-192, `ruling-index.md`): the table exists (169 rows from D-159
  on). Built on a branch and accepted by the Architect at 7fc921d, not on `main` yet: the views
  by path and the reader (E-505), the check link in `rein recheck` (E-506), the delivery link
  (E-507, Tier 3). E-507 is `[SEC_CLEARED]` and waits for row C44 of the escape suite.
  `rein init --check` with a linked `.claude` is fixed after it (E-509, D-193 r2). The rows of D-191 r5 to r9 and of D-192 are written after the close (D-192 r8).
- **Open**: model routing (P-54) is configuration (D-182 r7) and waits for usage numbers; of
  the 40 tasks built since E-458 one was Tier 1 (D-188 r10). The Architect is launched
  at effort `high`; a design turn gets `max` from the blueprint skill once E-508 is installed,
  or from the operator (`ultrathink`, `/effort max`) (D-193 r3, r4). rein-app is not ruled (D-182 r8).

## 9. Blueprints
All are in `.ai/blueprints/`. None is moved or deleted: decisions cite them by path, and git
holds them either way (D-174 r29).

**Current** (describe what is on `main`; a section about a removed part is dead text):
`lean-core`, `acceptance-replay` (built; revised 2026-12-15), `ruling-index` (designed
2026-12-16; the table exists, the commands are built on a branch, D-192), `sandbox-profile`,
`harness-fitness` (the digest and the acceptance evaluator; its control ledger was not built),
`release-artifact`, `accounts`, `role-abstraction`, `team-collaboration`, `local-ci`,
`public-ci`, `ci-throughput`, `test-economics` (D-088 stands; the line budget is retired),
`test-harness-isolation`, `engineering-standards`, `open-source-release`, `version-lifecycle`,
`readme`, `demo-video`, `rein-rename`, `mcp` (a generated view).

**Not re-read after the strip** (read against the code before relying on one): `agents`,
`capabilities`, `database-integrity`, `git-hooks`, `structured-outputs`, `task-routing`,
`wal-checkpoint-node`, `workspace`.

**Historical** (the unit was removed, or the work is long done; kept as the record):
`aligner-hardening`, `architect-provider-parity`, `ast-repository-map`, `audit-remediations`,
`automated-incident-response`, `bootloader`, `caching`, `claude-code-optimizations`,
`claude-native-consolidation`, `cli-collapse`, `code-execution`, `dependency-maintenance`,
`doctor-and-cache-optimizations`, `drift-resolution-2026`, `ecc-integrations`,
`incident-tracker`, `interactive-bridge`, `interop`, `managed-agents-state-reconciliation`,
`mcp-router`, `meta-cognition`, `multimodal-rag-batching`, `native-first`,
`performance-profiling`, `post-audit-followups`, `seo-keyword-multiplier`, `smart-ci`,
`sovereignty-hardening`, `standards-checker-import-fix`, `system-hardening-phase3`,
`telemetry-hardening`, `token-optimization`, `universal-telemetry`, `workflow-optimizations`.
