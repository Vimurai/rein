# BRIEF (Living product brief)

> Brought up to `main` on 2026-12-15 (D-188 r12). Every statement here is taken from the README,
> `.ai/architect.md` or a decision; where this file and a decision differ, the decision wins.

## Product Summary
- **What is this?** Rein adds four things to Claude Code: a task ledger, DONE by observed acceptance, a decision record, and two roles held to their lanes by the sandbox.
- **Who is it for?** A developer who ships with Claude Code and wants proof of the work.
- **What problem does it solve?** Work called done without evidence; decisions lost between sessions.

## Goals
- **Proof of agent work** (D-176 r4): what was ordered (the ledger), why (decisions, blueprints, handoffs), and the observed evidence that it is done and still true (acceptance by a fresh agent, replayed at every later close).
- **Independence**: an Architect who plans and an Engineer who builds, each in its own pane with its own write scope. The platform's sandbox holds the lanes; instructions do not (D-169, D-172).
- **Small**: only what Claude Code does not have (D-170). The bar is the scorecard of `rein doctor --fitness`: at most 1 MCP server, 6 skills, 4 agents, 950 hook lines and 4096 bytes added to a session at start.
- **One install, any project**: `bash install-rein.sh` into `~/.rein`, then `rein init` in a repository. It also works where `.ai/` is gitignored (D-175).

## Non-goals
- No copy of anything the platform ships: no orchestration, memory, dashboards, more agents or more skills (D-176 r1 and r12).
- No solo mode. The two panes are the product (D-171 r1).
- Not hosted and not multi-tenant: one operator on one machine. Team mode exists and is not ruled (`architect.md` §8).

## Constraints
- Security: the role settings file is the boundary (sandbox on, no unsandboxed retry, a write list, no bypass mode). The escape suite passes on the operator's machine at every release, or there is no tag (D-183 r1). No role reads the release key (D-156 r6).
- Performance: a session start adds at most 4096 bytes; a full `rein recheck` run stays under 60 seconds; CI runs once per batch, on the operator's word (D-170 r1).
- Compliance: no personal data in tracked files. The privacy scan runs at commit and in `privacy.yml`; its accepted residuals are in D-174 r5 and r6.
- Deployment: Linux, WSL2 or macOS with Node.js 22+, `git`, `sqlite3`, `python3` and `tmux`, plus `bubblewrap` and `socat` on Linux and WSL2. The role sandbox is measured on Linux and WSL2 only. Native Windows is not supported.

## UX Notes
- Target platforms: the terminal. Two Claude Code panes in tmux, started by `rein start`. rein-app is a separate project and is not ruled (D-182 r8).
- Key flows: `rein init` → the Architect writes a decision or a blueprint and the tasks → the Engineer builds → review by tier → `rein done` → `rein handoff`, which wakes the other pane.
- Accessibility: every record is plain Markdown; no colour or escape sequence is needed to read a result.
- Performance budgets (frontend): none. There is no GUI.

## SEO/Content Notes
- Target queries: not set. The README's first lines are the public statement of the product.
- Information architecture: README → `docs/getting-started.md` → `docs/how-it-works.md`, `docs/gates-and-review.md`, `docs/role-sandbox.md`, `docs/commands.md`.
- Content types: decisions, blueprints, handoffs, and the generated views (`TASKS.md`, `REVIEWS.md`, `DIGEST.md`).
- Schema/structured data: none.

## Frontend Notes
- Framework: none (a CLI).
- State approach: `.ai/state.sqlite` is the store; `state.json` and the Markdown views are generated from it.
- Routing: skills by name (`blueprint-writer`, `rein-review`, `release-manager`); the tools of the one MCP server by qualified name (`mcp__task-synchronizer-mcp__add_task`).
- UI patterns: one result line per command, with a `[BRACKET_CODE]` for every refusal.

## Architecture Notes (Architect-owned)
- Modules/boundaries: `src/bin/rein` (the CLI), `src/shared/` (the bookkeeping commands, the DONE gates, the checks, the role settings), `src/mcp/task-synchronizer-mcp` (the one MCP server), `src/claude/` and `src/shared/skills/` (3 agents, 3 skills), `hooks/` (7 hooks).
- Data model: `.ai/state.sqlite` holds tasks, stamps and the CI run record. A recorded acceptance check is a stamp (`acceptance-replay.md`).
- Integration points: Claude Code (settings, sandbox, plugin, `SendMessage`), git hooks, tmux, GitHub Actions.
- API contracts (high level): the command reference in `docs/commands.md`; the top-level description is `.ai/architect.md`.

## Security/DevOps Notes (Architect-owned)
- Threat model: `.ai/THREAT_MODEL.md`. The lanes are held by the sandbox and proven by `tests/suites/sandbox_escape_test.sh`. Accepted residuals are named there (T-SANDBOXLANE-001, T-SANDBOXPROFILE-001, T-RECHECK-001).
- Secrets: the release key is in the GitHub environment `release` only. Nothing secret is written to `.ai/`.
- CI/CD: `rein ci run` locally; the hosted matrix on GitHub Actions (D-133); a release is a pull request, the operator's tag, and `release.yml`, which signs the tarball with minisign (D-156, D-173).
- Observability: the ledger itself: stamps, the CI run record, `REVIEWS.md` and `LOG.md`.
