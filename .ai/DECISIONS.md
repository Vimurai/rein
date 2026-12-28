---
type: decisions
tags: [decisions, architecture, dependencies]
status: active
---

# DECISIONS (Append-only — architectural and dependency decisions)

---

## [[D-001]] — npm/pnpm Workspace Monorepo for src/mcp/*

**Date**: 2026-04-14
**Task**: [[E-1]]
**Decision**: npm workspaces (confirmed — matches blueprint [[workspace.md]] §2)

### Why needed
16 MCP servers in `src/mcp/` each carry their own `node_modules/`. Every server independently installs `@modelcontextprotocol/sdk` (and in some cases `zod`, `typescript`, `shell-quote`, `@playwright/test`). This creates 16x duplication, version drift risk, and a fragmented upgrade surface. An npm/pnpm workspace at the project root hoists shared deps to a single location and enforces a unified version resolution.

### What changes
- A new `package.json` is added at the repository root with `"workspaces": ["src/mcp/*"]`.
- No new third-party packages are installed — only existing packages are reorganised under workspace hoisting.
- Each MCP server retains its own `package.json` for metadata and runtime entry point; no coupling is introduced at the runtime layer.

### Alternatives considered
1. **Do nothing** — 16 fragmented installs; version drift is a known risk (see `.ai/REVIEWS.md` ARCH_AUDIT 2026-04-14). Rejected.
2. **Symlink approach (manual)** — brittle; does not handle transitive deps. Rejected.
3. **pnpm workspaces** — equivalent to npm workspaces for this use case; requires installing pnpm globally. Lower friction to use npm workspaces since Node.js 16+ ships npm 7+ with native workspace support. Preferred option pending human decision.
4. **npm workspaces (chosen draft)** — zero new tooling required; hoisting is deterministic; lock file is unified at root. Strongly preferred.

### Size / weight
- No net-new dependencies. Reduces total `node_modules` disk footprint by approximately 15x (16 copies → 1 hoisted copy of `@modelcontextprotocol/sdk`).
- Root `package.json`: ~200 bytes. No runtime impact.

### Security track record
- npm workspaces is a built-in npm feature (no third-party package). No CVE surface added.
- `@modelcontextprotocol/sdk` — already present across all servers; version pinning via a single root lock file improves auditability.

### Maintenance status
- npm workspaces: maintained as part of Node.js core toolchain. No separate release cadence.

### License
- npm (ISC) — already in use. No new license introduced.

### Rollback plan
- Delete root `package.json` and `package-lock.json`. Each MCP server's own `package.json` remains untouched. Run `npm install` inside each `src/mcp/<server>/` directory to restore isolated installs. No source code changes required.

---

## [[D-002]] — computer-use-mcp: New MCP Server for Native Computer Use ([[E-8]])

**Date**: 2026-04-21
**Task**: [[E-8]]
**Decision**: computer-use-mcp (confirmed 2026-04-21)

### Why needed
`vibe-check-mcp` uses Playwright (DOM/headless Chrome scraping) for visual QA. This approach misses native UI elements, OS-level dialogs, and non-web surfaces. The blueprint ([[capabilities.md]] §2) mandates augmenting vibe-check-mcp with native OS-level Computer Use capabilities so TestSprite can visually assert UI state without DOM coupling — aligning with Project Mariner / Claude Computer Use.

### Alternatives considered
1. **Extend Playwright** — DOM scraping; can't interact with native OS windows, Electron chrome, or non-web surfaces. Rejected.
2. **Screenshot diffing (pixelmatch/resemble.js)** — no interaction capability; brittle to font/DPI changes. Rejected.
3. **Selenium + OS-level driver** — heavyweight; no AI-native interaction model. Rejected.
4. **computer-use-mcp (chosen draft)** — wraps the Claude Computer Use API (screen capture + coordinate click + keyboard) in an MCP server; sandboxed to a headless X11/Wayland virtual display. Directly integrates with the Triad AI loop. Strongly preferred per blueprint.

### Size / weight
- New MCP server at `src/mcp/computer-use-mcp/` (~300–500 LOC Node.js).
- Runtime deps: `@anthropic-ai/sdk` (already hoisted in workspace), `xvfb` (virtual display, system-level, no npm package), optionally `screenshot-desktop` (~15KB npm).
- No net-new npm packages beyond what is already in the workspace.

### Security track record
- Anthropic SDK: actively maintained, no known critical CVEs as of 2026-04.
- X11/Xvfb virtual display: isolation boundary between agent and host display. Well-understood Linux subsystem.
- **Key risk**: if sandbox escapes, agent can interact with host machine. Mitigation: strict `DISPLAY` env var isolation + sandboxed headless buffer only — no access to `$DISPLAY=:0` (host display). Reviewed by `security_engineer` gate (mandatory for Tier 3).

### Maintenance status
- Anthropic SDK: actively maintained by Anthropic. Monthly releases.
- Xvfb: part of X.Org project; stable, minimal churn.

### License
- Anthropic SDK: MIT — compatible.
- Xvfb: MIT/X11 — compatible.

### Rollback plan
- Delete `src/mcp/computer-use-mcp/` directory and remove its entry from `src/config/registry.json` and `.mcp.json`. Re-run `bash install-ai-os.sh` to sync. vibe-check-mcp (Playwright) remains intact and resumes as the sole visual QA tool.

---

## [[D-003]] — approval-mcp: No New Dependencies ([[E-10]])

**Date**: 2026-04-24
**Task**: [[E-10]]
**Decision**: No new npm packages — Node.js built-ins only (confirmed 2026-04-24)

### Why needed
`approval-mcp` implements the HITL gate for Tier 3 operations. It needs: (1) an interactive terminal prompt for Y/N approval, (2) persistent approval/rejection audit log in SQLite.

### Alternatives considered
1. **`inquirer` / `prompts` npm packages** — interactive CLI prompts; adds ~500KB. Rejected — `readline` (built-in) covers the Y/N use case with zero footprint.
2. **`better-sqlite3`** — npm package for SQLite. Rejected — `node:sqlite` (Node.js 22+ built-in, already used by token-budget-mcp) covers the use case with zero new install surface.
3. **`node:readline` + `node:sqlite` (chosen)** — both are Node.js built-ins; zero new npm dependencies; no install, no CVE surface, no license risk.

### Size / weight
- Zero net-new npm packages. No increase in `node_modules` footprint.

### Security track record
- `node:readline`: Node.js core, no CVE surface.
- `node:sqlite`: Node.js 22+ built-in; same audit surface as the Node.js runtime itself.

### Maintenance status
- Both modules maintained as part of the Node.js core team release cadence.

### License
- Node.js built-ins: MIT — compatible.

### Rollback plan
- Delete `src/mcp/approval-mcp/` and remove from `registry.json` / `.mcp.json`. No npm uninstall required.

---

## [[D-004]] — cache-manager-mcp: Dedicated MCP Server vs. token-budget-mcp Extension

**Date**: 2026-04-27
**Task**: [[E-11]]
**Decision**: New dedicated `cache-manager-mcp` server (no new npm packages — SDK already hoisted)

### Why needed
Blueprint [[caching.md]] §3 specifies that the cache payload (`.ai/blueprints/*.md`, `architect.md`, `state.sqlite` schema, `registry.json`) must be pre-assembled and persisted so agents can include it as a long-lived system prompt prefix — enabling Anthropic's prompt caching to eliminate per-turn JIT read costs.

### Alternatives considered
1. **Extend `token-budget-mcp`** — token-budget-mcp tracks cost/spend; caching is a separate concern (file I/O, mtime tracking, context assembly). Mixing them violates single-responsibility and would bloat a server already wired into every agent. Rejected.
2. **Dedicated `cache-manager-mcp` (chosen)** — clean boundary; follows the established pattern of all other AI-OS MCP servers. Allows capability = READ (no WRITE or EXECUTE escalation needed). No new external dependencies. Preferred.

### What it adds
- `build_cache(project_root?)` — force-rebuilds the System Context blob and persists it with file mtimes.
- `get_cached_context(project_root?)` — returns cached blob; auto-rebuilds on mtime change or new blueprint file.
- `invalidate_cache()` — marks cache stale without rebuilding.
- `get_cache_status()` — observability: age, file count, char/token estimate, tracked mtimes.

### Security properties
- `DB_PATH` hardcoded to `~/.ai-os/cache.sqlite` — no user-controlled path.
- `project_root` validated: must be absolute, no `..` traversal, must exist.
- All file reads use `readFileSync` — no `execSync`, no shell.
- SQLite schema extracted via `sqlite_master` query (not `.schema` shell command).

### Rollback plan
- Delete `src/mcp/cache-manager-mcp/` and remove from `registry.json` / `.mcp.json`. No npm uninstall required.

---

## [[D-005]] — Call-by-Reference Git Hooks via Execution Stubs

**Date**: 2026-05-05
**Task**: [[P-20]]
**Decision**: Replace copy-by-value hook installation with dynamic execution stubs that source `~/.ai-os/hooks/`.

### Why needed
The existing hook installation copied the global `~/.ai-os/hooks/pre-commit.sh` script into the project's `.git/hooks/pre-commit`. This resulted in split-brain drift: when the canonical global script updated, local projects were left running an outdated version unless `ai init` was manually re-run. This caused stale quality gates to silently pass.

### Alternatives considered
1. **Force symlinks (`ln -s`)** — requires specific OS permissions on some filesystems (e.g., Windows) and breaks if the target path format changes. Rejected.
2. **`ai sync` full copy** — requires `ai sync` to mutate the `.git/hooks` directory explicitly, taking overhead on every sync. Prone to local manual edits being lost without warning. Rejected.
3. **Execution Stub (chosen)** — generating a minimal bash wrapper that simply executes the global path. Reliable across UNIX environments, trivially updatable, and gracefully handles custom chained hooks without mutating the canonical source.

### Constraints driving this decision
- **Consistency**: All projects on a single machine must enforce the exact same pre-commit quality gate logic (Gate 2).

### Impact
- Unlocks: [[E-41]] (Implementing the stub generator and auto-upgrader).
- Risk if wrong: If `~/.ai-os/hooks/` is corrupted or missing, all local commits in stubbed repositories could fail or bypass the gate depending on the stub's error handling.

### Rollback
Delete `.git/hooks/pre-commit` in the local repository and recommit without the gate.

---

## [[D-006]] — Hybrid Env Var + MCP Routing for Framework Tasks

**Date**: 2026-05-10
**Task**: [[P-38]]
**Decision**: Route framework-level tasks via `task-synchronizer-mcp` using `$AIOS_WORKSPACE` and `is_framework_task` payload flag.

### Why needed
AI-OS framework development requires routing tasks to the global repository (`ai-os-v2`) even when a developer identifies an issue while working inside a local project workspace. A mechanism was needed to map `~/.ai-os/` path intents to the correct `TASKS.md`.

### Alternatives considered
1. **Skill-Level CWD Switch** — The `task-planner` skill instructs the agent to `cd` into the framework directory before writing. Brittle, breaks agent context loop. Rejected.
2. **Global Spooling** — Write to `~/.ai-os/framework_tasks.sqlite` and manually sync later. High friction, requires explicit sync step. Rejected.
3. **Hybrid Env Var + MCP (Chosen)** — The `task-planner` tags the payload; the MCP router checks `$AIOS_WORKSPACE` and overrides the SQLite/Markdown paths transparently. Keeps agent logic simple and execution deterministic.

### Constraints driving this decision
- **Developer UX**: The agent should seamlessly record framework tasks without the developer switching projects manually.

### Impact
- Unlocks: E-62, E-63, E-64 (Framework Task Routing Implementation).
- Risk if wrong: If `$AIOS_WORKSPACE` path resolution fails, tasks may corrupt local state or throw errors.

### Rollback
Set `AIOS_WORKSPACE_DISABLE=1` to force all tasks into the local project.

---

## [[D-007]] — JIT Aggregation for Incident Tracker

**Date**: 2026-05-10
**Task**: [[P-38]]
**Decision**: Aggregate `incidents.ndjson` Just-In-Time (JIT) during `ai-preflight` to propose recurrent incident P-## tasks.

### Why needed
We need to track and resolve recurrent errors across the Triad. A system must autonomously identify high-frequency incidents and draft P-## tasks for the Architect without causing token bloat.

### Alternatives considered
1. **Background Aggregator Agent** — A cron job or background daemon analyzes the NDJSON periodically. Adds operational overhead and requires a persistent background process. Rejected.
2. **JIT Aggregation (Preflight/Sync)** — Hook into the existing `ai-preflight` phase. Extremely lightweight, surfaces issues exactly when the developer and Architect are ready to start a session. Chosen.

### Constraints driving this decision
- **Performance**: Must parse quickly (<50ms) to not slow down the bootloader.

### Impact
- Unlocks: E-65, E-66, E-67 (Incident Tracker Implementation).
- Risk if wrong: If the log bloats, the preflight hook could slow down session start.

### Rollback
Toggle `AI_INCIDENT_TRACKER_DISABLE=1` env variable or manually delete `incidents.ndjson`.

---

## [[D-008]] — Tree-sitter via WASM (web-tree-sitter) for the AST Repository Map ([[E-95]])

**Date**: 2026-05-27
**Task**: [[E-95]] (blueprint `ast-repository-map.md`)
**Decision**: **Add `web-tree-sitter` (WASM) + `tree-sitter-wasms` (prebuilt JS/TS grammar `.wasm` bundle).** Chosen by the human over native bindings. A deliberate, scoped exception to [[D-003]] ("No New Dependencies").

### Why needed
`ast-repository-map.md` mandates Tree-sitter to extract structural signatures (exports/classes/methods/imports) for a token-compressed `REPO_MAP.md`. A correct multi-language parser is not reasonably implementable in-house — hand-rolled regex parsing of TS/JS is brittle and is exactly the failure mode the blueprint exists to replace.

### Alternatives considered
1. **Implement it ourselves (regex/heuristics)** — brittle on real TS/JS (generics, decorators, JSX); high maintenance. Rejected.
2. **Native `tree-sitter` bindings** — faster, but require `node-gyp` + a C toolchain and ship platform-specific binaries, breaking the drop-in-installer portability promise across macOS/Linux/Windows/CI. Rejected by the human.
3. **`web-tree-sitter` (WASM) + `tree-sitter-wasms`** — pure-WASM, no native build, portable; grammars load from prebuilt `.wasm`. **Chosen.**

### Size / weight
`web-tree-sitter` ships a small JS loader + `tree-sitter.wasm` runtime (~1 MB). `tree-sitter-wasms` bundles many grammar `.wasm` files (a few MB) but only `javascript` + `typescript` are loaded at runtime.

### Security track record
Tree-sitter is widely deployed (GitHub code-nav, Neovim, Aider). The WASM runtime runs grammars in a sandboxed VM (no FS/network). No notable CVEs for the parser core. Parsing is bounded per the blueprint (≤500 ms/file, skip >1 MB / minified) to prevent DoS; `.gitignore`/`.env*` are respected so secrets are never indexed.

### Maintenance status
`web-tree-sitter` **pinned to `0.20.8`** (not the latest `0.26.9`): the `0.26` runtime's dylink ABI rejects `tree-sitter-wasms@0.1.13`'s prebuilt grammars (built against the tree-sitter 0.20-era ABI). `0.20.8` is the battle-tested combo used by Aider/continue.dev. `tree-sitter-wasms@0.1.13` (modified 2025-10-07, maintained community bundle). Revisit the pin if/when `tree-sitter-wasms` ships 0.25+-ABI grammars.

### License
`web-tree-sitter`: MIT. `tree-sitter-wasms`: Unlicense (public domain). Both compatible.

### Impact
- Unlocks: E-95 (`ast-parser-mcp`), E-96 (ranking), E-97 (`generate_map`), E-98 (sync/preflight wiring).
- **E-98 update**: the 3 grammar `.wasm` are now VENDORED into `src/mcp/ast-parser-mcp/grammars/` (~5 MB, tracked) so the installed `~/.ai-os` server is self-contained. `tree-sitter-wasms` is therefore a **devDependency** (build-time source of the `.wasm`), not a runtime dep. The only runtime npm dep is `web-tree-sitter`, and the `--generate-map` CLI path lazy-loads the MCP SDK so the `ai sync` hook needs neither the SDK nor any root-hoisted package.

### Rollback
`npm rm web-tree-sitter tree-sitter-wasms`, delete `src/mcp/ast-parser-mcp/`, set `AI_OS_DISABLE_REPO_MAP=1` (blueprint rollback). Agents fall back to `grep`/`list_directory`.

---

## D-037 — Global Hook-Level Telemetry Instrumentation

**Date**: 2026-06-01
**Task**: P-2
**Decision**: Shift the primary instrumentation point for tool telemetry from the `mcp-router` (internal) to the `post-tool-use.sh` bash hook (global edge).

### Why needed
Current telemetry only captures tools routed through `mcp-router::proxy_call` (~1% of total activity). The "Second Brain" is system-blind to direct MCP calls made by Claude Code or other agents. Moving to the hook layer ensures 100% visibility of all tool executions.

### Alternatives considered
1. **Router Proxy-by-Default** — Rejected: Requires forcing all agents to route all calls through the router, adding latency and a single point of failure for basic operations like filesystem reads.
2. **Claude Code Extension** — Rejected: Telemetry would be dependent on the specific client; hooks are more universal across the AI-OS platform.
3. **Global Hook Instrumentation** — Selected: Captures the ground truth of agent execution at the edge with near-zero latency and zero change to agent-to-tool routing logic.

### Constraints driving this decision
- **Visibility**: Must capture 100% of tool invocations for accurate meta-cognition analysis.
- **Performance**: Instrumentation must not add noticeable latency to the tool loop (<50ms).

### Impact
- Unlocks: E-104, E-105, E-106.
- Risk if wrong: Double-counting of tools that pass through both the hook and the router (mitigated by E-106 refactor).

### Rollback
Revert `hooks/post-tool-use.sh` to its original state and restore internal instrumentation in `mcp-router`.

---

## D-039 — Structural Diff & Dry-Run Patching

**Date**: 2026-06-02
**Task**: E-101 (Implicit bugfix during implementation)
**Decision**: `confirm_patch` now detects diffs by their unified-diff hunk-header signature (`@@ -n,m +n,m @@`) rather than a strict `---` prefix. Patch application uses a dry-run first and creates a `-b` backup for safe rollback.

### Why needed
The previous patching mechanism was brittle, occasionally misidentifying diff boundaries or applying destructive partial patches when hunks failed.

### Constraints driving this decision
- **Safety**: Need guaranteed rollback if a patch applies cleanly to some hunks but fails on others.
- **Robustness**: Support varied unified-diff header formats generated by LLMs.

---

## D-040 — Distributed Stamping for Tier-3 Critics

**Date**: 2026-06-02
**Task**: E-101 (Implicit bugfix during implementation)
**Decision**: Tier-3 critics (arch/security/tests) must persist verdicts exclusively via `add_stamp` (SQLite), never by appending directly to the regenerated `REVIEWS.md` view.

### Why needed
Appending directly to `REVIEWS.md` bypasses the ACID source of truth (`state.sqlite`). When `verify_markdown_sync` runs, it overwrites manual additions to `REVIEWS.md` based on the database stamps. Extending the E-72 distributed-stamping pattern ensures all critics use the unified data pipeline.

### Constraints driving this decision
- **Single Source of Truth**: All state and verdicts must live in `state.sqlite`.

---

## D-041 — Memory Palace Scan-on-Sync Observability

**Date**: 2026-06-09
**Task**: P-43 (Self-Learning Activation Arc)
**Decision**: The scan-on-sync seam (`.ai/memory/palace-index.json`) is maintained purely as an observability artifact.

### Why needed
The memory palace generation (`E-145`) writes a candidate manifest on sync. We needed to decide if the `memory_curator` agent should be wired to read this manifest or re-scan independently.

### Constraints driving this decision
- **Race conditions**: The `memory_curator` is a background agent. Coupling it to a sync-written manifest creates temporal dependencies.
- **Sovereignty**: The background curator must remain sovereign. It will scan sources independently, ignoring the manifest to avoid race conditions.

---

## D-042 — Defer performance-mcp Server

**Date**: 2026-06-09
**Task**: E-149 (performance_engineer implementation)
**Decision**: Defer the creation of the dedicated `performance-mcp` server.

### Why needed
The blueprint called for a dedicated `performance-mcp` server. The Engineer successfully implemented the `performance_engineer` and `ai-profile` skill using the existing `code-execution-mcp` Docker sandbox without needing a dedicated MCP server.

### Constraints driving this decision
- **Complexity**: Minimizing the footprint of new MCP servers if existing sandboxes suffice. The `code-execution-mcp` already provides the necessary V8 profiling and isolation.

---

## D-043 — DB-Migration Substrate

**Date**: 2026-06-09
**Task**: E-150 (db_architect implementation)
**Decision**: Standardize on `node:sqlite` within the `db_architect`'s local execution context rather than introducing a dedicated database-migration MCP server.

### Why needed
The database integrity architecture requires robust schema alterations. By using the built-in `node:sqlite` driver in conjunction with the system's execution tools, we avoid the overhead of a dedicated server while maintaining full transactional (BEGIN/COMMIT) control and rollback capabilities.

### Constraints driving this decision
- **Dependency Minimization**: No new npm packages needed.
- **Transactional Safety**: Executing migrations as self-contained Node scripts ensures that the script halts safely on validation errors and executes the `DOWN` script within the same boundary.

---

## D-044 — Conditional MCP Server Connections for Test Import Safety

**Date**: 2026-06-09
**Task**: E-160 (Prevent test hang)
**Decision**: Wrap the top-level `server.connect()` and `StdioServerTransport` instantiation inside all custom MCP servers (especially `blueprint-aligner-mcp`) in an `isMain` detection check so that importing these modules in unit tests does not block waiting for stdin.

### Why needed
Unit tests like `blueprint_aligner_test.sh` import helper functions (e.g. `parseDiffByFile`, `isMarkdownFile`, `isTestHelperFile`) directly from the MCP server entry points (e.g., `src/mcp/blueprint-aligner-mcp/index.js`). Because the server connection was unconditionally established in the global module scope, importing the module started the StdioServerTransport, causing tests to hang indefinitely in interactive terminal sessions where stdin remains open.

### Constraints driving this decision
- **Test Suitability**: Test suites must run successfully in all environments (interactive terminals, CI, background run-command tasks) without hanging or requiring specific stdin redirection (like `< /dev/null`).
- **Zero Impact on Production**: The MCP servers must still function exactly as before when launched directly via `node`.

---

## D-045 — Resilient Agent/Skill Invocation and Auto-Decision Rules

**Date**: 2026-06-09
**Task**: E-161 / E-162 (Agent Invocation Robustness)
**Decision**: Standardize and write guidelines into CLAUDE.md / GEMINI.md for automatic, dynamic skill and agent selection. Instruct the models to dynamically choose:
1. Native Antigravity tools (like `invoke_subagent` and `define_subagent`) when running in the `agy` runtime.
2. Custom MCP-backed tools (`activate_agent`, `activate_skill`) when running in Claude Code or Gemini CLI.
3. Automatically evaluate and decide when to run a skill (procedural workflow) vs. delegate to an agent (persona).

### Why needed
When running under `agy` (Antigravity), standard MCP tools (from `context-invoker-mcp`) are not reliably exposed, leading to permission or missing-tool errors that terminate execution. Providing resilient instructions allows agents to use native `invoke_subagent` tools instead of falling back to failing MCP calls, while guiding them to automatically use these tools at appropriate times.

### Constraints driving this decision
- **Resilience**: The platform must survive missing MCP tools by using native primitives.
- **Autonomy**: The agents must take initiative in deciding when to run reviews, audits, preflights, and logs without requiring manual user commands.

---

## D-046 — Antigravity Subagent Execution Robustness

**Date**: 2026-06-10
**Task**: E-163, E-164, E-165
**Decision**: Resolve native subagent runtime failures under the `agy` provider by:
1. Harvesting all referenced `mcp__*` tools from agent instructions and frontmatter to populate the subagent's `toolNames` in `agent.json`.
2. Deduplicating duplicate `ai-os` plugin imports in `~/.gemini/config/import_manifest.json`.
3. Performing a synchronous, serialized Google OAuth token refresh check in the parent CLI bootloader preflight before concurrent subagents are spawned.

### Why needed
Custom subagents (like `critic_arch`) were failing with execution termination errors because:
- They lacked permission to call MCP tools (such as `add_stamp`) because the generator omitted `mcp__*` tools from the subagent's `toolNames` manifest.
- The `ai-os` plugin was registered twice in `import_manifest.json` (from both `local-install` and `antigravity`), causing runtime namespace collisions.
- Concurrent subagent spawns were racing to refresh expired OAuth tokens in `oauth_creds.json`, causing write collisions and authentication failures.

### Alternatives considered
1. **Direct credentials injection into the subagent sandbox**: Rejected because the subagent sandbox has strict path-traversal and file-writing restrictions, and injecting raw secrets violates security policies.
2. **Serializing subagent execution**: Rejected because it increases total execution time and limits parallel performance (like running critics in parallel).
3. **Synchronous pre-refresh + dynamic tool harvesting**: Selected because pre-refresh avoids races entirely, and dynamic tool harvesting allows critics to securely call their required stamp tools without wildcards.

### Constraints driving this decision
- **Security**: Subagents must follow least-privilege, and raw Google credentials must not be exposed to the sandbox.
- **Concurrency**: Parallel critics must be supported without file write race conditions.

### Impact
- Unlocks: `E-163`, `E-164`, `E-165` tasks.
- Risk if wrong: Race conditions could still occur if tokens expire mid-execution, but a 5-minute pre-expiry buffer mitigates this.

### Rollback
Remove the token refresh pre-check and revert to the static `toolNames` list in `plugin-builder.mjs`.

---

## D-047 — Ratify E-177 Cache Eviction Reinterpretation

**Date**: 2026-06-20
**Task**: E-177
**Decision**: Ratify the Engineer's reinterpretation of the cache eviction logic to evict stale blueprints (oldest-first, >7 days old) rather than task records, utilizing the 20,000 character threshold.

### Why needed
The original blueprint for `cache-manager-mcp` eviction incorrectly specified pruning "done task records" when the cache actually stores blueprints and schema, not task records. Additionally, the blueprint had conflicting thresholds (5k vs 20k characters). The Engineer resolved this by evicting stale blueprints at the 20k threshold. This decision formalizes and accepts the new logic.

### Alternatives considered
1. **Evict task records** — Rejected: Task records are not managed by `cache-manager-mcp`, making this impossible without major architectural shifts.
2. **Use 5,000 character threshold** — Rejected: 5k is too restrictive for modern context windows and would cause unnecessary cache churn. 20,000 characters balances context limits with JIT capabilities.
3. **Ratify Engineer's implementation (Chosen)** — Aligns with the true behavior of the cache payload and utilizes the more appropriate 20k threshold.

### Constraints driving this decision
- **Context Size Constraints**: System context prefix must stay within reasonable limits (<20k characters) to leave room for conversational context.
- **Data Model Truth**: `cache-manager-mcp` does not store task velocity or execution rows, it caches blueprints.

### Impact
- Unlocks: Closes the known risk regarding E-177 ratification.
- Risk if wrong: Stale or important blueprints might be evicted if untouched for >7 days. JIT loads will still retrieve them if explicitly requested, but baseline context will drop them.

### Rollback
Revert the compaction logic in `cache-manager-mcp` or override the `20000` character limit to a higher threshold.

---

## D-048 — Ratify E-179 Telemetry Classification Refinement

**Date**: 2026-06-21
**Task**: E-179
**Decision**: Ratify the Engineer's refinement to `mcp-telemetry.mjs` where expected tool rejections (e.g. validation failures) marked with `_meta.expected_rejection` are booked as `SUCCESS` rather than `ERROR`. This cleans up the false-positive "deprecation candidate" signal in `INSIGHTS.md`.

### Why needed
The telemetry analysis correctly identified several tools (like `add_topic_seed`, `validate_payload`) with high `isError` rates. However, audit revealed these were not system errors but expected user-level validation rejections. Treating them as `ERROR` pollutes the telemetry and incorrectly flags healthy tools for deprecation. The short-term fix (`_meta.expected_rejection` -> `SUCCESS`) restores signal purity without requiring an immediate database migration.

### Alternatives considered
1. **Immediate status-taxonomy migration (`REJECTED`)** — Rejected: Requires a full `telemetry.sqlite` schema migration and updates to the `meta_analyst` SQL queries. While architecturally correct, it was too large for the E-179 scope.
2. **Book as `SUCCESS` via marker (Chosen)** — Cleans up the `INSIGHTS.md` report immediately with minimal friction.
3. **Ignore false positives** — Rejected: Degrades trust in the automated insights.

### Constraints driving this decision
- **Scope limitation**: Avoided triggering a full database migration mid-audit to resolve the immediate false-positive issue.

### Impact
- Unlocks: Reliable deprecation candidate signals.
- Risk if wrong: Booking rejections as `SUCCESS` temporarily obscures usage-friction signals (i.e. tools that users frequently misuse but aren't technically broken).

### Rollback
Remove the `_meta.expected_rejection` check in `mcp-telemetry.mjs` to revert to booking all `isError` returns as `ERROR`.

---

## D-049 — Ratify E-180 Telemetry Schema Migration (REJECTED/TIMEOUT)

**Date**: 2026-06-25
**Task**: E-180
**Decision**: Ratify the formal database migration of `telemetry.sqlite` to introduce `REJECTED` and `TIMEOUT` as explicit statuses in the telemetry schema.

### Why needed
The E-179 refinement booked expected rejections as `SUCCESS` to stop false-positive alerts, but this obscured valid usage-friction signals. Migrating to an explicit `REJECTED` and `TIMEOUT` status allows the `meta_analyst` to cleanly separate actual code crashes (`ERROR`) from expected tool validation blocks (`REJECTED`) and hangs (`TIMEOUT`).

### Alternatives considered
1. **Keep booking as SUCCESS** — Rejected: Loses friction analytics and degrades meta-cognition accuracy.
2. **Execute DB migration to REJECTED/TIMEOUT (Chosen)** — Cleans up the taxonomy properly and restores visibility into friction without triggering false "deprecation" warnings.

### Constraints driving this decision
- **Visibility vs Noise**: We need to see user friction (when validation blocks them) without the `meta_analyst` flagging the tool as broken.

### Impact
- Unlocks: E-180 implementation.
- Risk if wrong: Migration scripts could lock the database temporarily; `db_architect` and `ai-migration` must handle it transactionally.

### Rollback
Run the `DOWN` migration script via `ai-migration` to revert the database schema to the original enum and restore `mcp-telemetry.mjs` logic.

---

## D-050 — Decouple Triad Persona from CLI Tools (ARCHITECT/ENGINEER)

**Date**: 2026-06-25
**Task**: P-44
**Decision**: Rename `GEMINI.md` to `ARCHITECT.md` and `CLAUDE.md` to `ENGINEER.md`. Update all CLI defaults to route `agy` to Architect and `claude` to Engineer by default, generalizing the Triad terminology.

### Why needed
Historically, the Architect role was strictly coupled to the Gemini CLI and the Engineer role to Claude Code. The provider abstraction (E-138) allowed other CLIs (like Antigravity `agy`) to act as either the Architect or Engineer, but the rule files and blueprints still hardcoded "Gemini" and "Claude". Since the Gemini CLI is being deprecated, maintaining rulefiles named `GEMINI.md` creates confusion. Generalizing to `ARCHITECT.md` and `ENGINEER.md` formalizes the Role Abstraction pattern cleanly.

### Alternatives considered
1. **Keep GEMINI.md/CLAUDE.md** — Rejected: Will become legacy tech debt once Gemini CLI is fully deprecated. Breaks abstraction.
2. **Rename to AGY.md/CLAUDE.md** — Rejected: Same issue, tightly couples the conceptual role (Architect) to the specific tool (`agy`).
3. **Decouple via ARCHITECT.md and ENGINEER.md (Chosen)** — Pure role-based architecture. Any provider (`agy`, `claude`) can assume any role seamlessly.

### Constraints driving this decision
- **Forward-compatibility**: Must support any provider assuming any role via `.ai/roles.json`.

### Impact
- Unlocks: E-183 (Rulefile Renaming and Codebase Update), E-184 (README update).
- Risk if wrong: Breaking changes to any external scripts hardcoding `GEMINI.md` or `CLAUDE.md`.

### Rollback
Revert file names and reverse the `src/bin/ai` and `install-ai-os.sh` default path lookups.

---

## D-051 — Ratify E-183 Shim Approach for Legacy CLI Loaders

**Date**: 2026-06-26
**Task**: P-45
**Decision**: Ratify the E-183 implementation of keeping `CLAUDE.md` and `GEMINI.md` as thin `@import` shims that load `ENGINEER.md` and `ARCHITECT.md`.

### Why needed
D-050 explicitly rejected keeping `CLAUDE.md` and `GEMINI.md` to avoid legacy tech debt. However, during the implementation of E-183, it was discovered that certain CLIs (like Claude Code) hardcode auto-loading of `CLAUDE.md`. Without a shim, the role bootstrap fails. Keeping them as thin `@import` shims bridges the gap until vendor CLIs allow configurable rulefile names.

### Alternatives considered
1. **Strict removal (D-050 original intent)** — Rejected: Breaks automatic role bootstrap for Claude Code and legacy Gemini CLI instances.
2. **Duplicating content** — Rejected: Creates documentation drift and violates DRY principles.
3. **Thin @import shims (Chosen)** — Retains the decoupling of the actual role content in `ENGINEER.md`/`ARCHITECT.md` while satisfying the hardcoded vendor auto-load requirements.

### Constraints driving this decision
- **CLI Vendor Hardcoding**: Vendor CLIs (Claude Code) currently hardcode `CLAUDE.md` and do not allow custom configuration for project-wide bootloader files.

### Impact
- Unlocks: Closes the unratified shim gap reported in `DIGEST.md`.
- Risk if wrong: Slightly more files in the root directory, but minimal maintenance burden since they only contain `@import` directives.

### Rollback
Remove the shim files when all used CLI providers support configurable role file names (e.g., via `.ai/roles.json` or CLI flags).

---

## D-052 — Retain Vendor-Named Provider Directories

**Date**: 2026-06-26
**Task**: P-47
**Decision**: Re-scope E-188 (Part 2) to cancel the rename of `src/gemini` and `src/claude` to `src/architect` and `src/engineer`. These directories will remain vendor-named (`gemini`, `claude`) as they contain provider-specific configurations and shims.

### Why needed
D-050 decoupled the *roles* (Architect/Engineer) from the *providers* (agy/Claude). However, the directories `src/gemini` and `src/claude` hold provider-specific CLI configurations (e.g., Gemini TOML settings) and the fallback shims ratified in D-051. Renaming these directories to role names (`src/architect`, `src/engineer`) introduces incoherence, as a role should not contain provider-specific configuration. By retaining vendor names for the directories, we clarify that they are *provider adapters*, not *role definitions*.

### Alternatives considered
1. **Rename to role names (E-188 Part 2 original plan)** — Rejected: Incoherent architecture. The Architect role now defaults to `agy`, so placing Gemini-specific config inside `src/architect` is incorrect.
2. **Move all configs into a generic `src/providers`** — Rejected: Excessive refactoring and test-breakage (~25 mirror-identity tests) for purely cosmetic gains.

### Constraints driving this decision
- **Provider-Role Decoupling**: Roles are conceptual; providers are the actual CLIs executing them. Configuration tailored to a specific CLI must remain grouped by that CLI's name.

### Impact
- Unlocks: Closes the blocked E-188 task. 
- Risk if wrong: Minor naming confusion if users mistake the provider directories for role logic, but this is mitigated by documentation.

### Rollback
If the vendor CLIs are fully deprecated, delete their respective `src/<provider>` directories entirely.

---

## [[D-053]] — Shell-Native State Mutation Exception (ai add-task / ai handoff)

**Date**: 2026-07-31
**Task**: E-198
**Decision**: Authorize the shell-native `ai add-task` (and existing `ai handoff`) primitives as an audited exception to MCP-Only State Mutation (structured-outputs.md §32).

### Why needed
The Architect persona (Antigravity `agy`) runs shell reliably but does not dependably expose project MCP servers during invocation. Enforcing strict MCP-Only State Mutation caused task creation from the shell to fail and drop tasks silently since they never hit `state.sqlite`. Creating a shell-native primitive wraps the existing SQLite write paths (`add_task` logic) without requiring an MCP connection.

### Constraints driving this decision
- **Resilience**: The Architect must be able to persist tasks to `state.sqlite` even when the `task-synchronizer-mcp` is unreachable over the transport layer.
- **Single Source of Truth**: The `ai add-task` command strictly writes to `state.sqlite`, preserving the ACID guarantees established for state mutation.

### Impact
- Unlocks: E-198 implementation. Resolves incidents Antigravity:ORPHANED_BLUEPRINT and task-synchronizer:architect-tasks-not-persisted-to-state.

### Rollback
Deprecate the `ai add-task` command and enforce MCP-only routing if/when Antigravity natively supports stable local MCP tool execution for all project servers.
---

## [[D-054]] — Same-Provider Triad (All-Claude) Is a Supported Topology; Role Binding Is Per-Pane

**Date**: 2026-09-04
**Task**: E-208, E-209, E-210, E-211 (Engineer findings handoff of 2026-09-04 21:14 UTC, COMM.md)
**Decision**: Ratify the same-provider Triad (both `architect` and `engineer` on `claude`, distinct tmux panes, optionally distinct models) as a supported topology, and rule that **role identity is bound per pane at launch — never per project**. The binding surface is a single launcher, `ai pane <role>`, that (1) mints the E-129 HMAC role token for that role, (2) sets `AI_OS_CALLER_ROLE` for that pane, (3) injects the role's canonical rulefile as the governing persona, and (4) pins the tmux pane title to the role name. `role-abstraction.md §Same-Provider Triad` and `interactive-bridge.md §Pane Resolution Precedence` are amended to match.

### Why needed
D-050 decoupled persona from vendor and `role-abstraction.md` already *claims* the dual-Claude case, but the Engineer's live evaluation (COMM.md 2026-09-04) shows the claim is not wired end-to-end: G1 `CLAUDE.md` always imports `ENGINEER.md`; G2 `.claude/settings.json` bakes `AI_OS_CALLER_ROLE=engineer` and `session-start.sh engineer` project-wide, so both panes are Engineers to the enforcement layer; G3 `resolve_pane` Pass 2 fuzzy title match fires before the roles.json ordinal and swallowed an Architect handoff into the Engineer pane twice; G4 `advisor-mcp` hardcodes `agy`. The blueprint is ahead of the implementation — a divergence the Architect must reconcile, not the Engineer.

### Alternatives considered
1. **Reject the topology; revert `.ai/roles.json` to `agy:1`** — rejected. The user needs it (agy auth lapses, and the Architect benefits from a stronger model); D-050's whole point was provider independence, and the blueprint already promises this case.
2. **Role-aware `CLAUDE.md` shim that branches on the role** — rejected. `@import` is static; the shim cannot branch. Rewriting the shim into a role-neutral "read the stamp" preamble would strip the Engineer's rulefile from the default pane and weaken the documented D-051 shim contract.
3. **Two project settings files, one per role, selected via `claude --settings`** — accepted as the *mechanism for the settings layer*, but rejected as the *sole* binding: `--settings` merges hooks rather than replacing them, so both `session-start.sh engineer` (project) and `session-start.sh architect` (per-role file) would mint tokens for the same session id with undefined ordering. The launch-time role must therefore be a single authoritative input consumed by the hook (see Constraints).
4. **Per-pane launcher `ai pane <role>` + launch-time role input + role-precedence clause in both rulefiles** — chosen. Symmetric to `ai handoff <role>` / `ai add-task` (D-053): the shell primitive is the provider-agnostic surface; every provider adapter maps it to its own argv.

### Constraints driving this decision
- **Security (E-129 token remains authoritative)**: the HMAC token is the enforcement surface; the env var stays advisory. The role the hook mints is `${AI_OS_PANE_ROLE:-$1}`. `AI_OS_PANE_ROLE` is set only in the *launch* environment of the CLI process by `ai pane` and is read by the SessionStart hook before any agent tool call executes. This is within the E-129 threat model: E-129 protects against **in-session** mutation from a Bash subprocess reaching the gate, and launch-time environment is exactly as trusted as the settings file on disk. The positional default (`engineer`) is unchanged for the plain `claude` launch path.
- **Sovereignty must be enforced, not just prompted, in the Architect pane**: the pre-tool-use gate currently matches `Bash` only. With a Claude Architect, `Write`/`Edit` outside `.ai/` and `plans/` must be blocked by the hook when the minted role is `architect` (Tier 3 — this is the ANTI-DRIFT §35 enforcement layer).
- **Persona precedence is explicit**: both `ENGINEER.md` and `ARCHITECT.md` gain a leading *Role Resolution* clause: when the session context carries an `[AI_OS_ROLE] <role>` stamp (emitted by the SessionStart hook) naming a different role, that role's rulefile governs and this file is inert. `CLAUDE.md` keeps importing `ENGINEER.md` (D-051 unchanged); the Architect pane additionally receives `ARCHITECT.md` via `--append-system-prompt-file`.
- **Deterministic routing**: explicit configuration beats heuristics. When `.ai/roles.json` maps the requested semantic role, `resolve_pane` order becomes exact-title → roles.json ordinal → fuzzy title → window name. `ai pane` pins the pane title so Pass 1 wins deterministically; the ordinal is the safety net; fuzzy passes are last-resort only.
- **Provider-aware A2A bridge**: `advisor-mcp::ask_architect` resolves the executable and argv from `roles.json architect.provider` through the Provider Adapter Registry (`providers.json` gains a `print_mode` argv template). A `claude` Architect child must be launched with `ARCHITECT.md` appended and `CLAUDECODE` unset from the child env (nested-session guard), read-only (`-p`, no permission bypass).
- **Legacy provider targets (`claude`, `gemini`) are deprecated**: warn on use; when both roles resolve to the same provider the target is ambiguous and MUST fail closed with a hint to use `architect`/`engineer`. Removal scheduled for v4.0.
- **Optional per-role model**: `roles.json` role entries MAY carry `"model"`; `ai pane` forwards it to the provider's model flag. Absent → provider default.

### Impact
- Unlocks: E-208 (per-pane role binding + `ai pane` launcher + Write/Edit sovereignty gate + Role Resolution clause), E-209 (`resolve_pane` precedence), E-210 (provider-aware `advisor-mcp`), E-211 (legacy target deprecation + same-provider ambiguity guard).
- Interim rule (until E-208 ships): a dual-Claude Triad is prompt-level only. Operators MUST pin pane titles (`tmux select-pane -T architect` / `-T engineer`) and MUST NOT rely on the enforcement layer to stop the Architect pane from writing `src/`. `.ai/roles.json` (`architect.provider: claude`) is retained and committed with this decision.
- Risk if wrong: if `claude --settings` precedence or the launch-env read proves unreliable, the Architect pane silently keeps Engineer write rights. Mitigated by E-208 acceptance criteria requiring a live negative test (Architect pane `Write` to `src/` → BLOCKED) before DONE.

### Rollback
Revert `.ai/roles.json` to `architect: agy:1`, delete the `ai pane` launcher and the per-role settings file, restore the `session-start.sh engineer` positional-only mint, and restore the E-117 resolution order. The Role Resolution clause in the rulefiles is inert when no stamp is present, so it may stay.

---

---

## [[D-055]] — D-054 Sprint Residuals: Six Rulings (write-gate scope, skill collisions, cache contract, Git Lane residuals, mint guard, D-053 status)

**Date**: 2026-09-07
**Task**: E-216, E-217, E-218 (Engineer handoff 2026-09-07 12:03 UTC, COMM.md)
**Decision**: Rule on the six open questions left by the shipped D-054 sprint (E-208..E-215, master 8af653e). R1 widen by policy; R2 rename the Architect copies; R3 accept; R4 accept three residuals and fund the fourth; R5 accept as documented; R6 already closed.

### R1 — Architect write gate: WIDEN (by policy surface, not by claiming parser completeness)
Gap G2 is narrowed, not closed: shell writes and MCP write tools bypass the E-208 gate. Ruling:
1. **MCP write channel** — the Architect overlay (`.claude/settings.architect.json`) gains `permissions.deny` for every filesystem-mutating MCP tool: `mcp__filesystem__write_file`, `edit_file`, `move_file`, `create_directory`, `mcp__patch-mcp__patch_file`, `mcp__propose-patch-mcp__confirm_patch`, `mcp__propose-patch-mcp__propose_patch`. Deterministic, zero parser work. The Architect edits `.ai/` with the native `Write`/`Edit` tools, which the gate already scopes.
2. **Shell write channel** — `analyzeSovereignty` gains a **write-redirect policy** for `caller_role=architect`: any output redirection (`>`, `>>`, `|& tee`, `tee`) or file-mutating utility (`cp`, `mv`, `install`, `ln`, `sed -i`, `perl -i`, `rsync`, `dd`, `truncate`, `git apply`, `patch`) whose resolved target lies outside `.ai/` or `plans/` → `[SOVEREIGNTY_BLOCK]`. **Inline interpreters** (`python3 -c`, `node -e`, `perl -e`, `ruby -e`, `bash -c`, `sh -c`, `eval`) and heredoc-fed interpreters are BLOCKED outright for the architect role — their targets are unresolvable, and the Architect has no legitimate need for them (hint: use `Write`/`Edit`). Fail-closed on any unparsable target.
3. The gate's documented guarantee becomes: "native write tools + MCP write tools + recognised shell write forms"; the code comments and tests keep stating the residual (exotic encodings, `git` plumbing such as `update-index`/`hash-object`, editors launched interactively).

### R2 — Skill-name collision: RENAME the Architect copies (E-149 precedent)
`ai-task` and `repo-oracle` in `src/agents/skills` become **`arch-task`** and **`arch-oracle`** (the same pattern that turned the Architect's `ai-review` into `arch-review`). `ARCHITECT.md`, `task-planner`, `blueprint-writer`, `_INDEX`, and any P-## lifecycle text are updated. After the rename the multi-role workspace must contain **zero** collisions; the E-212 collision guard is retained as a permanent invariant and is promoted from a warning to a **non-zero `ai sync` exit** in a multi-role workspace (a single-role workspace keeps role-overrides-shared, unchanged). Role-scoped skill directories were rejected: the host loads one flat directory per provider, so a directory-level fix would be a host-specific fork of the discovery contract.

### R3 — E-126 cache-rollback contract: ACCEPT the change
`AI_OS_DISABLE_CACHE=1` suppresses the compiled context blob only. The `[AI_OS_ROLE]` stamp is role binding (D-054), not caching, and MUST survive a caching rollback — otherwise a cache toggle silently reopens G1. Recorded in `role-abstraction.md §Same-Provider Triad` Component 2.

### R4 — T-GITLANE-001 residuals: ACCEPT 1–3, FUND 4
- Accept **1** (`--amend` index↔HEAD~ gap): undetectable from inside `pre-commit`; a partial detector on a sovereignty gate is worse than a stated gap.
- Accept **2** (record selected by an unauthenticated session id): same ceiling as `mintToken`; impact bounded to adding a restriction or waiving a diff that is already in scope.
- Accept **3** (`--no-verify`, `merge`, `cherry-pick`): inherent to git, pre-existing for Gate 2 as a whole.
- **Fund 4**: the stamp waiver is granted **only** when the role comes from the verified session record (`safe-exec --verify-role`). The `AI_OS_PANE_ROLE` / `AI_OS_CALLER_ROLE` fallbacks may drive the **restrictive** outcome (path-scope BLOCK) but never the waiver. A `.ai/`-only commit from an unverified session keeps the full `[CRITIC_STAMP]` requirement. Together with the existing E-100/E-113 REVIEWS.md hand-edit checks this closes the "bookkeeping commit without a stamp" path.

### R5 — Mint guard is partial: ACCEPT as documented
The guard prevents *changing* a valid binding; it does not prevent delete-and-remint. Deleting the record from an Architect pane is already gated by the E-102 `rm` sovereignty block, so the residual requires an actor with unrestricted shell — who is outside every AI-OS gate anyway. Binding the record to a process start-time / boot-id, or an append-only ledger, is deferred to the backlog (no E-## now); `THREAT_MODEL.md` already states the ceiling.

### R6 — D-053 + structured-outputs.md §32: ALREADY CLOSED
D-053 was ratified 2026-07-31 (`DECISIONS.md` line "[[D-053]]") and §32 carries the `ai add-task` / `ai handoff` exception. The Engineer's item is stale; the `DIGEST.md` Known Risk that still says "pending D-053" is corrected with this decision.

### Alternatives considered
1. **R1: accept the write gate as advisory** — rejected; §35 enforcement at the gate is the whole point of D-054's Tier 3 acceptance, and the two uncovered channels are the cheapest ones for a drifting Architect to reach.
2. **R1: full shell parser with path resolution for every utility** — rejected as unbounded; the policy surface above blocks the reachable forms and states the rest.
3. **R2: role-scoped skill directories** — rejected (host contract, see R2).
4. **R4: fix `--amend` with a best-effort detector** — rejected (false confidence on a sovereignty gate).

### Constraints driving this decision
- Sovereignty must be enforced by gates, not prompts (D-054). Every gate must state its residual plainly; tests must fail if a stronger claim is reinserted (E-208 precedent).
- No host-specific forks of the skill-discovery contract (one flat directory per provider).

### Impact
- Unlocks: E-216 (R1, Tier 3), E-217 (R2 rename + collision invariant + the `seo_engineer.md` frontmatter fix, Tier 2), E-218 (R4.4 verified-record-only waiver, Tier 2).
- Risk if wrong: R1's interpreter block could hamper an Architect that legitimately needs a one-liner to read state — mitigated: reads are unaffected (only write forms and inline interpreters are blocked) and `.ai/` reads have MCP equivalents.

### Rollback
`AI_OS_SOVEREIGNTY_LOCK=0` disables the widened shell policy; remove the overlay deny rules; rename the skills back; `AI_OS_SKIP_GIT_LANE=1` for the waiver rule. R3/R5/R6 are documentation-only.

---

---

## [[D-056]] — Write-Gate Widening Freeze; patch-mcp Fail-Closed Role; Manifest-Scoped Sync Pruning

**Date**: 2026-09-07
**Task**: E-219, E-220 (Engineer handoff 2026-09-07 15:14 UTC; E-216..E-218 on branch `engineer/e216-e218-writegate-hardening`)
**Decision**: (R3) Freeze further widening of the Architect shell write gate at the E-216 three-layer shape and adopt the fixture corpus as the gate's contract; (R1) make `patch-mcp`'s role guard derive the role from the verified session record and fail closed; (R2) let `ai sync` prune only skills it provably wrote and that were never modified, via a sync manifest.

### R3 — Widening freeze (the over-block ratio is the governing constraint)
The E-216 review needed seven rounds for eleven findings, and **five of the eleven were over-blocks** — legitimate Architect work refused: prose with `->` written into `.ai/`, `> /dev/null`, `awk '$1 > 5'`, and `sed -i .ai/n && git diff`. Every finding was one invariant broken: text already classified as DATA re-read as SYNTAX. An over-block on a sovereignty gate is not a safe failure; it is a broken Architect that will route around the gate. Ruling:
- **No further widening of the shell layer.** The listed residual (exotic encodings, git plumbing, interactive editors, MCP proxying beyond the denied names, `find -delete` / `-exec rm`, awk `-f` program files) is ACCEPTED. The Git Lane is the last checkpoint for anything that slips through, and that is the intended layering.
- **The fixture corpus is the contract.** `tests/fixtures/arch-write-cases.json` (argv-passed; READ forms asserted as positives beside the write forms they resemble) is the specification of `architect-writes.mjs`. Any change to the analyser MUST add cases in both directions, and a change that turns a READ positive into a block is a regression, not a hardening.
- **Over-blocks outrank under-blocks in review ordering** for this gate (the auditor weighting the Engineer adopted from round 4 becomes the rule).

### R1 — `patch-mcp` role guard: FUND, fail closed (T-PATCHMCP-001)
`roleGuard()` allows unless the caller volunteers `caller_role`; with the overlay `permissions.deny` absent (it is settings-file config, the layer most likely to be missing), a default-open guard is the only barrier. Ruling: the role is derived server-side in this order — (1) the verified session record via `safe-exec --verify-role` using the harness session id; (2) the server's spawn-frozen `AI_OS_CALLER_ROLE` env (the E-129 per-server pattern); (3) **no evidence → treat as `architect`** (restrictive default: writes confined to `.ai/` and `plans/`). A self-reported `caller_role` can only *add* restriction, never lift it. A properly installed Engineer session always has a record (the SessionStart hook mints one), so the restrictive default cannot strand a legitimate Engineer. Same rule applies to `propose-patch-mcp::confirm_patch`.

### R2 — Stale skills after a rename: prune by manifest only
`ai sync` is additive; the E-217 rename left `ai-task` / `repo-oracle` in `.agents/skills` (harmless today, agy serves no role). Blind pruning could delete a user-authored skill, so: `ai sync` writes `_SYNC_MANIFEST.json` in each target skill/agent dir recording every path it wrote with a content hash. On the next sync a path is deleted **only if** it is in the manifest, its hash still equals what sync wrote (unmodified since), and it is no longer in the source set. Anything absent from the manifest or modified is never touched and is reported as `orphan (kept)`. First run after this ships has no manifest, so nothing is pruned; a `--prune-known` flag deletes an orphan that is byte-identical to a current canonical skill under another name (the E-217 leftovers qualify) so the migration does not need hand deletion.

### Alternatives considered
1. **R3: keep widening the shell layer toward completeness** — rejected; the measured over-block ratio shows each increment costs Architect usability faster than it buys coverage, and the Git Lane already backstops.
2. **R1: fail open with a warning when no record exists** — rejected; that is the current gap restated.
3. **R2: prune everything not in the source set** — rejected; deletes user-authored skills. **R2: never prune** — rejected; every rename leaves permanent residue in every workspace.

### Constraints driving this decision
- A sovereignty gate that blocks ordinary role work is a defect of the same severity as a bypass (D-054 §35 enforcement must be usable to be real).
- Restrictive defaults when evidence is missing (D-055 R4 pattern), never permissive ones.
- Sync must remain safe to run in any workspace, including ones with user-authored skills (E-201 lesson: never touch what you did not write).

### Impact
- Unlocks: E-219 (R1, Tier 3, `security_engineer`), E-220 (R2, Tier 2). R3 is documentation only.
- Risk if wrong: R1's restrictive default could block a host that never mints a record and never sets the per-server env — that host is not an installed AI-OS provider; `AI_OS_SOVEREIGNTY_LOCK=0` remains the escape hatch.

### Rollback
R1: `AI_OS_SOVEREIGNTY_LOCK=0` restores the legacy guard. R2: delete `_SYNC_MANIFEST.json` files; sync reverts to additive-only. R3: a later decision may lift the freeze only with a fixture-corpus delta showing zero new over-blocks.

---

---

## [[D-057]] — Project-Boundary Binding for Pending Patches; Review-Gate Traversal Policy; Install-First Helper Locators

**Date**: 2026-09-07
**Task**: E-221, E-222, E-223 (Engineer handoff 2026-09-07, E-219/E-220 complete)
**Decision**: (1) Fund T-PROPOSEPATCH-001: a pending patch is bound to the project that proposed it and re-validated at confirm time. (2) Change `run_review`'s PATH_TRAVERSAL check from a flat `../` regex to a context-aware policy that recognises script-relative locators. (3) Every hook and shell locator resolves helpers install-first; the dev tree is consulted only when the current repo IS the framework clone. (4) Name the D-054..D-056 shared helpers in `architect.md §4` so the aligner stops reporting them as orphaned work.

### 1 — T-PROPOSEPATCH-001: FUND (E-221, Tier 3)
`propose_patch` stores an absolute path resolved against the proposing cwd; `confirm_patch` writes to it without re-running `safePath` against its own cwd. Ruling: a pending record carries `project_root` (the proposer's `safePath` base) and a **project-relative** path, never an absolute one. `confirm_patch` re-derives its own project root, requires equality with the stored one (`[PROJECT_MISMATCH]` otherwise), re-runs `safePath` on the relative path against its own cwd, and re-derives the role (E-219) — every check is repeated at confirm time because the confirming process is a different process. Legacy pending records with an absolute path are rejected with a hint to re-propose. Same shape for any future two-phase write.

### 2 — Review-gate PATH_TRAVERSAL: POLICY CHANGE (E-222, Tier 2)
The check fires P0 on any added line containing `../`, which matches the ordinary script-relative locator pattern (`${self_dir}/../shared/x.mjs`, `resolve(__dirname, "../shared")`, `dirname "$0"`) present at several sites in `src/bin/ai`; the Engineer removed a legitimate `..` to pass. A review gate that blocks the codebase's own idiom trains people to route around it (the D-056 over-block lesson, applied to reviews). Ruling: keep P0 for `/etc/`, `/root/`, and for `../` that appears in **runtime path handling** (string concatenation with a request/argument value, `path.join`/`resolve` whose first argument is not a script anchor). Downgrade to **P1 advisory** when the `../` is anchored to a script-relative base (`__dirname`, `import.meta.url`, `self_dir`, `$0`, `BASH_SOURCE`, `AIOS`/`HOME`-rooted mirrors). The anchor list lives in one place with fixture cases in both directions (positive: the four `src/bin/ai` locators; negative: `join(req.path, "../")`). The HARDCODED_SECRET check keeps its shape (no reported over-blocks).

### 3 — Helper locators: INSTALL-FIRST (E-223, Tier 3)
E-220 found three `git rev-parse --show-toplevel` locators in `src/bin/ai` that resolved the USER's repo, so any project containing `src/shared/<helper>.mjs` would have that file executed with trusted stdout. The same pattern exists in all six `hooks/*.sh` (safe-exec, cache-manager locators). Ruling: locator order is **`~/.ai-os` install mirror first**; the dev tree (`<toplevel>/src/...`) is consulted **only when the current repo is the framework clone** — determined by `AIOS_WORKSPACE` equalling the toplevel, or the toplevel's `package.json` name being the framework package. A downstream project can never supply a helper. One shared resolver (`ai-os-locate`, shell function + `.mjs` twin) replaces the per-site chains; the dogfooding path for this repo is preserved by the clone check.

### 4 — Orphaned work: NAME THE HELPERS
`architect.md §4` gains one bullet, "Sovereignty & provisioning helpers", listing `architect-writes.mjs`, `caller-role.mjs`, `provider-adapter.mjs`, `role-manifest.mjs`, `sync-manifest.mjs` and pointing to `role-abstraction.md` / `architect-provider-parity.md`. The parity blueprint gets a matching "Shared helpers" section. This is the aligner's contract; adding a shared helper without naming it there is the divergence, not the helper.

### Alternatives considered
1. **(1) Re-run `safePath` only, without binding the project** — rejected; a path that is in-scope for the confirmer but outside the proposer's project silently lands in the wrong project.
2. **(2) Delete the traversal check** — rejected; the `/etc/` / `/root/` and runtime-concatenation cases are real. **(2) Keep P0 and allowlist file names** — rejected; the idiom is not file-specific.
3. **(3) Keep dev-tree-first and add a checksum** — rejected; the install mirror is already the trusted copy, and a checksum adds a second trust root.

### Constraints driving this decision
- Two-phase operations re-validate everything in phase two (D-055 R4 / E-219 pattern).
- Gates must not block the codebase's own idioms (D-056 R3).
- Executable helpers are trusted only from the install root; a project tree is data (E-201 lesson generalised).

### Impact
- Unlocks: E-221 (T3, `security_engineer`), E-222 (T2), E-223 (T3, `security_engineer`).
- Risk if wrong: (3) breaks dogfooding if the clone check misfires — mitigated by the `AIOS_WORKSPACE` equality path and a `AI_OS_LOCATE_DEV=1` escape hatch for framework development only.

### Rollback
(1) Accept legacy absolute records with `AI_OS_PATCH_LEGACY=1`. (2) `AI_OS_REVIEW_STRICT_TRAVERSAL=1` restores the flat regex. (3) `AI_OS_LOCATE_DEV=1` restores dev-tree-first. (4) documentation only.

---

---

## [[D-058]] — Locator Class Closure in Skills; Executable-Markdown Policy; Project-Bound Read-Only Patch Tools; argv Rollback Ratified; Tier 3 Acceptance = Threat Property

**Date**: 2026-09-07
**Task**: E-225, E-226, E-224 (Engineer handoff 2026-09-07, E-221..E-223 complete)
**Decision**: (§1) Ratify the E-223 deviation: the dev-tree rollback is `ai --dev-tree` (argv), and D-057 §3's `AI_OS_LOCATE_DEV=1` sentence is superseded. (§2) Fund closure of T-LOCATOR-001 in the skills and make "no cwd-relative framework execution in any markdown" a standards-checker rule. (§3) `run_review` grades markdown by executability, not by extension. (§4) Fund T-PROPOSEPATCH-002: the read-only patch tools are project-bound. (§5) Tier 3 acceptance is the threat entry's property; pre-authorised in-boundary widening replaces a re-filing round trip.

### §1 — D-057 §3 deviation: RATIFIED
An environment variable cannot be the rollback for an env-borne attack: a project's `.claude/settings.json` `env` block is inherited by hooks and is written by `ai init`, so env is attacker-supplied at the same capability level as the repo. `ai --dev-tree` (argv) carries the same capability and cannot be supplied by a settings file. The hooks' own `AI_OS_LOCATE_UNTRUSTED_ENV=1` and the installer-written workspace file are the trust roots. D-057 §3's rollback sentence is superseded by this section; the parity blueprint's helper table is amended.

### §2 — T-LOCATOR-001 in skills: FUND (E-225, Tier 3) + standards rule
Four `SKILL.md` files (and their `.claude/`/`.agents/` mirrors) execute framework helpers cwd-relative, one of them an auto-executed `!` line in `ai-preflight`, which every session runs. Ruling: every executable line in a skill or agent file resolves helpers through the installed resolver — `. "${HOME}/.ai-os/shared/locate.sh"` with `AI_OS_LOCATE_UNTRUSTED_ENV=1`, then `ai_os_locate <helper>` — and never through a cwd-relative or repo-relative path. The E-80 standards checker gains a rule: any `!`-prefixed line or executable fenced block in `src/**/SKILL.md` / `src/**/agents/*.md` that references `src/` or `./` for execution is a FAIL. The `ai-preflight` line is fixed first and mirrored byte-identically.

### §3 — Documentation vs executable markdown: GRADE BY EXECUTABILITY (E-224, Tier 2)
`run_review` currently grades prose in `DECISIONS.md` as code (the D-057 text quoting `join(req.path, "../")` trips P0), while a blanket `.md` skip would blind the gate to the `!` lines from §2. Ruling — one classifier, shared by the review gate and the §2 standards rule:
- **Executable markdown lines** = `!`-prefixed lines in skill/agent files, and lines inside fenced blocks whose tag is an executable language (`bash`, `sh`, `zsh`, `js`, `mjs`, `javascript`, `python`, `node`). These are graded as code (P0 PATH_TRAVERSAL rules apply, including the E-222 anchor exemptions).
- **Everything else in markdown** (prose, untagged/`text`/`json`/`md` fences, inline code) is documentation: PATH_TRAVERSAL does not fire; HARDCODED_SECRET still fires (a pasted credential in a doc is a leak regardless of context).
- `.ai/DECISIONS.md`, `COMM.md`, `LOG.md`, `DIGEST.md`, `THREAT_MODEL.md` and `.ai/blueprints/*.md` contain no executable lines by construction; a `!`-line appearing there is itself a FAIL.

### §4 — T-PROPOSEPATCH-002: FUND (E-226, Tier 2)
`preview_patch` reads the stored path to build a baseline; `list_pending_patches` and `reject_patch` operate on rows from any project. Ruling: all three derive the target from `project_root` + `rel_path` and require project equality with their own root. On mismatch: `preview_patch` renders the stored diff only (no file read, banner `[FOREIGN_PROJECT] baseline not shown`), `reject_patch` refuses (`[PROJECT_MISMATCH]`), `list_pending_patches` shows only own-project rows by default and, with `all: true`, foreign rows as id + `rel_path` + `project_root` basename only — never an absolute path. Legacy rows (no `project_root`) are listed as `legacy`, never read.

### §5 — Tier 3 acceptance = the threat property (process ruling)
Three of E-223's five audit rounds found holes the fix introduced; both Tier 3 rulings' stated scope was "the easy half", and the signed-off property was still false after implementing the ruling exactly. Ruling: a Tier 3 task is DONE when the **property named in its THREAT_MODEL entry** holds under the negative test, not when the ruling's letter is implemented. When implementing the letter leaves the property false, the Engineer is **pre-authorised to widen within the same boundary files and the same threat entry**, reporting the widening in the handoff; only new files, new tools or a new threat class require filing. The ruling gives the shape; the threat entry gives the property.

### Alternatives considered
1. **§1: keep the env rollback and document the risk** — rejected; a documented hole in a fail-closed gate is still a hole.
2. **§3: skip `.md` entirely (as the coverage check does)** — rejected; blinds the gate to auto-executed lines. **§3: grade all `.md` as code** — rejected; the Architect's decision log would need to avoid quoting attack patterns.
3. **§4: fold into E-221** — rejected at the time by the Engineer, correctly; D-057 §1 scoped the read-only tools as unchanged.
4. **§5: keep strict letter-of-ruling scope** — rejected; it cost two extra Tier 3 rounds per task while the property was measurably false.

### Constraints driving this decision
- Env is untrusted wherever a project can write a settings file (T-LOCATOR-001 audit).
- Gates must not block the project's own documentation idiom (D-056 R3, D-057 §2 lineage).
- Two-phase and read-only tools re-validate against their own project (D-057 §1 pattern).

### Impact
- Unlocks: E-225 (T3, `security_engineer`), E-226 (T2), E-224 (T2). Execution order E-224 → E-225 → E-226 so the classifier exists before the standards rule that uses it.
- Risk if wrong: §2 breaks skills on a host with no `~/.ai-os` install — acceptable, that host has no framework either; the skill prints "(helper unavailable)" as today.

### Rollback
§1 none (argv only). §2 revert the four SKILL.md lines; the standards rule is gated by `AI_OS_STANDARDS_SKIP=skill-locator`. §3 `AI_OS_REVIEW_STRICT_TRAVERSAL=1` (already exists) grades all lines as code. §4 `AI_OS_PATCH_LEGACY=1` restores unbounded reads. §5 process only.

---

---

## [[D-059]] — `ai start`: One-Command Triad Launcher (tmux layout + role panes + watcher)

**Date**: 2026-09-09
**Task**: E-227, E-228 (user request 2026-09-09)
**Decision**: Add `ai start` to the `ai` bootloader as a **bridge-level lifecycle command**: it creates (or reuses) the project's tmux session/window, lays out the panes from `.ai/roles.json`, launches each role with `ai pane <role>`, and runs `ai watch` in a dedicated pane — so the operator never opens panes by hand. The command composes existing primitives only; it introduces no new provider, state, or routing logic.

### Why needed
D-054 bound roles per pane (`ai pane`), E-209 made routing deterministic when titles are pinned, and `ai watch` drives the ping-pong loop — but the operator still has to open three panes, run three commands, and get the pane ORDER right (the roles.json `pane_identifier` is an ordinal among agent panes, so a wrong split order silently misroutes). `ai start` makes the supported topology the default experience.

### Design (cli-collapse.md §`ai start`)
- **Composition only**: the launcher executes exactly two things it does not own — `ai pane <role>` and `ai watch` — both from the installed `ai` on PATH. Never a project-supplied script.
- **Layout is derived, not configured**: the role with the lower `pane_identifier` gets the lower tmux `pane_index`, so the ordinal fallback (E-209 step 2) agrees with the layout by construction. Default `triad` layout = engineer left (full height), architect right-top, watcher right-bottom. The watcher pane runs a shell script, which `_is_agent_cmd` excludes, so it never shifts the ordinals.
- **Shell-hosted panes**: agent panes are interactive shells that receive `ai pane <role>` via `send-keys` — when the provider exits the operator keeps a shell and can rerun `ai pane` (a `split-window 'cmd'` pane would close). `ai pane` pins the title and disables window auto-rename (E-209 Pass 1 stays deterministic).
- **Idempotent**: a second `ai start` in a project with live panes re-pins titles, starts the watcher only if none holds the single-writer lock, and attaches — it never duplicates panes. `--kill` tears the project's window down (watcher first).
- **Optional config `.ai/start.json`** (`session`, `layout`, `watch`, `sizes`) with constrained values (session name `^[A-Za-z0-9_-]{1,32}$`, sizes numeric percentages); absent file = defaults (`session: aios`, window = project basename).
- **Non-tmux hosts**: exit 2 with the manual three-command recipe printed (cli-collapse.md: tmux is the recommended UX, not a hard requirement).

### Alternatives considered
1. **A `~/.tmux.conf` snippet / tmuxinator profile** (the cli-collapse "Tmux Documentation" idea) — rejected as the primary path: it cannot read `roles.json`, so pane order and role binding drift from the configuration the router trusts.
2. **Launching providers directly from `split-window`** — rejected: the pane dies with the provider, and `ai pane`'s binding/title logic would be duplicated.
3. **Do it inside `ai pane` (auto-split when run in a fresh window)** — rejected: `ai pane` binds THIS pane and must stay side-effect-free beyond it (E-208 audit surface).

### Constraints driving this decision
- cli-collapse.md limits the bootloader to lifecycle/diagnostic commands. `ai start` IS lifecycle (it starts the Triad); the command set is now explicitly: `init`, `sync`, `install`, `doctor`, `uninstall`, `start`, plus the D-053/D-054 shell primitives `handoff`, `add-task`, `pane`, `watch`.
- No new state: layout comes from `roles.json`; the watcher's existing mkdir lock prevents double injection.
- Values read from `.ai/start.json` become tmux arguments, so they are validated like `providers.json` provider names (E-208 audit lesson).

### Impact
- Unlocks: E-227 (launcher, Tier 2), E-228 (`--status`/`--kill`, doctor line, docs + installer hint, Tier 1).
- Risk if wrong: a layout that disagrees with the ordinal would misroute handoffs — mitigated by deriving the layout from `pane_identifier` and asserting the resulting pane order in tests.

### Rollback
Remove the `start` dispatch; the three manual commands (`ai pane engineer`, `ai pane architect`, `ai watch`) keep working unchanged.

---

---

## [[D-060]] — D-058 §3 Extensions Ratified; CI Funded; Operand Re-tokenisation; Skill Consent Rule; Manifest Gitignore

**Date**: 2026-09-09
**Task**: E-230, E-231, E-232, E-233 (Engineer handoff 2026-09-08, delivered 2026-09-09 after the watcher restart; E-224..E-226 complete)
**Decision**: Ratify the three narrow extensions the Engineer made beyond D-058 §3's letter (they are the same over-block invariant applied to non-markdown text); fund CI because three sprints in a row had nowhere to "verify on CI"; fund the recursive re-tokenisation of interpreter operands under the D-056 over-block guard; rule that auto-executed skill lines may never run a project-supplied program; gitignore the E-220 sync manifests.

### Extensions RATIFIED (all three; they become part of the E-222/E-224 anchor contract)
1. **`.ai/state.json` exact-path allowlist.** Task descriptions are stored verbatim, so a `../` written into a task text lands in a committed file and blocks the next commit. Exact path, not a `.json` rule — `package.json` scripts genuinely carry paths that matter. Ratified as written.
2. **ES module specifiers are script-relative anchors.** `import … from "../x.mjs"`, `export … from`, dynamic `import("../")` and `require("../")` resolve against the importing module by definition. Added to the E-222 anchor list; the E-224 wiring commit tripping on its own import line is the proof.
3. **Whole-line comments are documentation.** A `//` or `#` line cannot execute; the E-222 fixture that asserted "prose → P0" with a comment as its example was wrong about its own intent and is corrected.
Rule for the future: an over-block of the codebase's own idiom found while implementing a ruling is an in-boundary widening under D-058 §5 — fix narrowly, add fixtures both ways, report. This handoff did exactly that.

### §1 — CI: EXISTS AND IS RED — FIX IT (E-230, Tier 2, `ci_gate`)
The Engineer's finding "no CI configuration in this repository" is **wrong**: `.github/workflows/test.yml` ("AI-OS Tests") runs `install-ai-os.sh` + `tests/run.sh` on `ubuntu-latest` / Node 22 on every push and pull request, and `.ai/DEVOPS.md` documents it. What is true is worse: the last three completed runs on `master` (2026-09-07 ×2, 2026-09-09) **failed**, and nobody read them — local 4117/0 was reported as the verification while CI was red. Ruling: E-230 is re-scoped from "add CI" to (a) find out why the Engineer's check missed `.github/` (cwd or glob error — record it), (b) make the workflow green on `master` (the Linux/GNU-patch run IS the E-221 verification; add a `patch --version` line to the log), (c) add the `node:test` unit layer as a second job and a README badge, (d) **process rule**: an E-## is not DONE until the CI run for its merge commit is green — `ai-task` surfaces the `gh run` status for the current HEAD before marking DONE. `ci_gate` documents the change in `DEVOPS.md`. The registered E-230 description carries the false "no CI" premise; this section is authoritative.

### §2 — T-LOCATOR-001 known-uncaught operands: FUND (E-231, Tier 2)
`bash -c "node src/bin/ai"`, `eval`, `xargs`, pipe-fed and heredoc-fed interpreters hide the execution from the E-225 rule. Ruling: re-tokenise the operand recursively. The auditor's warning is adopted as the constraint: this is the change most likely to resurrect an over-block, so fixtures in both directions come BEFORE the widening, and any new over-block is a regression (D-056 R3).

### §3 — Skill consent: RULE
An auto-executed `!`-line runs because the skill was loaded, not because the agent chose to. Two skills run the visited project's own `tests/run.sh` that way. Ruling: a `!`-line may only run framework helpers through the installed resolver, or read-only inspection commands. It may NEVER execute a project-supplied program (`tests/run.sh`, `npm run`, `make`, `scripts/*`, `./…`). Running project code is an explicit numbered step the agent performs after loading. The E-80 standards checker enforces it with the E-224 classifier. → E-232 (Tier 2).

### §4 — `_SYNC_MANIFEST.json`: GITIGNORE
Generated per-workspace state, same class as `_SKILLS_INDEX.md`. `ai init`/`ai sync` add the pattern to a project's `.gitignore` idempotently. → E-233 (Tier 1).

### Merge state
All four previously stacked branches are merged: `origin/master` is at `6b8e5f8` (E-224..E-226 plus the flake fixes). Nothing pending on the user.

### Alternatives considered
1. **CI: keep asking "verify on CI" without CI** — rejected; a verification step with nowhere to run is a false checkbox. **CI: Docker-based local sandbox instead** — rejected as the primary path; Docker has been down for two sprints and CI is the reproducible Linux/GNU environment anyway.
2. **§3: allow `!`-lines to run project tests when a `.ai/` opt-in flag exists** — rejected; consent belongs to the agent's explicit action at that moment, not to a config bit set once.
3. **§2: leave the operand class as a documented residual** — rejected; it is the same class the E-225 rule exists for, only wrapped.

### Constraints driving this decision
- Over-blocks outrank under-blocks on every gate touching the codebase's own idiom (D-056 R3, D-057 §2, D-058 §3).
- Auto-executed lines have no consent step; their capability must be bounded by rule, not by review (T-LOCATOR-001 lineage).
- Verification claims must name an environment that exists.

### Impact
- Unlocks: E-230 (T2), E-231 (T2), E-232 (T2), E-233 (T1). Order: E-233 → E-230 → E-232 → E-231 (cheap hygiene, then the environment, then the consent rule, then the riskiest widening last with CI in place).
- Risk if wrong: E-231 over-blocks a skill's legitimate `bash -c` — mitigated by fixtures-first and the regression rule.

### Rollback
§1 delete the workflow. §2 `AI_OS_STANDARDS_SKIP=operand-retokenise`. §3 revert the two SKILL.md edits; rule gated by `AI_OS_STANDARDS_SKIP=skill-consent`. §4 remove the `.gitignore` lines. Extensions: `AI_OS_REVIEW_STRICT_TRAVERSAL=1` grades everything as code.

---

---

## [[D-061]] — Program-Position Rule for Operand Walks; E-231/E-232 Divergences Ratified; Install, Test-Policy and Hot-Module Follow-ups

**Date**: 2026-09-09
**Task**: E-234, E-235, E-236, E-237 (Engineer handoff 2026-09-09 18:05 UTC; E-227..E-233 complete, master `892f06c`, CI green)
**Decision**: (§1) Ratify both implementation notes: the consent rule is a denylist of EXECUTION shapes ("execution, not mention"), and operand re-tokenisation is capped at depth 1 with the residual asserted. (§2) Resolve the `memory_curator` over-block by a **program-position rule**: only tokens in program position are walked as programs; everything else is an argument. (§3) Move the Playwright browser download out of the default install path. (§4) Add an environment-dependence check to the test review policy plus a skip helper. (§5) Long-running MCP servers reload policy modules on mtime change.

### §1 — Divergences: RATIFIED
1. **Denylist of execution shapes.** D-060 §3's "may only (a)… or (b)…" stated intent; an allowlist mechanism would reject every ordinary `git`/`grep` context line. The line is EXECUTION of a project-supplied program, not mention of one: `npm run` blocked, `npm audit` allowed. Ratified as the rule's definition.
2. **Depth cap 1.** `bash -c "bash -c \"…\""` is asserted as uncaught. A nested wrapper inside a skill file is itself a smell the reviewer sees; ratified.

### §2 — Program-position rule (E-234, Tier 2)
`memory_curator.md:178-179` is blocked because `.ai/memory/dlq.json` — the DATA argument of `--dlq-show` — is walked as if it were a program. The Engineer correctly declined to change the rule's core alone. Ruling: within a command segment, a token is in **program position** only when it is (a) the segment head; (b) the first non-option operand after an interpreter (`node`, `bash`, `sh`, `zsh`, `python*`, `perl`, `ruby`, `deno`, `bun`); or (c) the operand following a wrapper that restarts program position (`-c`, `eval`, `exec`, `xargs`, `env`, `sudo`, `nohup`, `time`, `command`, `source`/`.`). Every other token is an **argument** and is not walked. Independently, tokens with a data-typed extension (`.json`, `.md`, `.txt`, `.yml`/`.yaml`, `.sqlite`, `.ndjson`, `.csv`, `.log`) are never programs in any position. Consequences, stated: `bash tests/run.sh src/bin/ai` stays caught (b); `node "${AIOS}/shared/x.mjs" tests/run.sh` is NOT flagged — the framework helper, not the skill line, decides what it does with its argument, and that helper is already install-resolved (E-223/E-225). Fixtures in both directions come first (D-056 R3), including the six `memory_curator` hits as positives-for-allow.

### §3 — Playwright download out of the default path (E-235, Tier 2, `ci_gate`)
`install-ai-os.sh` → `do_mcp_setup` downloads Chromium for `vibe-check-mcp` unbounded; it ran over an hour locally and never finished. Ruling: the default install does NOT download browsers. `ai mcp-setup --browsers` (explicit) or the first `vibe-check` invocation (prompting, bounded by a timeout) does. CI installs browsers in an explicit, cached step so the vibe suites still run there.

### §4 — Environment-dependence review check (E-236, Tier 1)
Three tests this sprint passed on a developer Mac and failed on CI (mirror byte-identity, an unpruned `node_modules` corpus scan, an ambient tmux server). Ruling: the `ai-review` skill and the `critic_tests` agent gain a standing question — "does this assertion depend on what the running machine happens to have?" — and `tests/lib/assert.sh` gains `skip_unless_cmd` / `skip_unless_env` helpers that record a SKIP rather than a false PASS/FAIL. `test-harness-isolation.md` records the rule.

### §5 — Hot policy modules in long-running servers (E-237, Tier 1)
`orchestrator-mcp` kept grading with a stale `traversal-policy.mjs` for a whole session after the mirror changed, so `run_review` cried wolf on every review. Ruling: policy modules (`traversal-policy`, `markdown-exec`, `architect-writes`, `caller-role`) are loaded through one `loadPolicy(name)` helper that re-imports on mtime change (cache-busting `import()` query) — the E-229 pattern applied to MCP. `ai sync` prints which running servers hold stale modules until reload.

### Alternatives considered
1. **§2: stop the walk at the first operand** — rejected; `bash tests/run.sh src/bin/ai`-style chains and wrapper tokens must still restart the walk. **§2: allowlist `.ai/memory/*` paths** — rejected; file-specific, does not fix the class.
2. **§3: keep the download and add a timeout only** — rejected; a timeout on a required step is a flaky install.
3. **§5: restart servers after sync** — rejected as the only path; the harness does not restart MCP servers, and the operator cannot see which one is stale.

### Constraints driving this decision
- Over-blocks outrank under-blocks on gates touching the codebase's own idiom (D-056 R3 lineage).
- A rule's mechanism may differ from a ruling's phrasing when the phrasing was intent; the divergence note is the contract (D-058 §5).
- Verification must run where the property is claimed (D-060 §1).

### Impact
- Unlocks: E-234 (T2), E-235 (T2), E-236 (T1), E-237 (T1). Order: E-234 → E-237 → E-236 → E-235.
- Risk if wrong: §2 under-flags a project script smuggled as an argument to a framework helper — accepted; the helper is install-resolved and reviewed.

### Rollback
§2 `AI_OS_STANDARDS_SKIP=program-position` restores the full walk. §3 `AI_OS_INSTALL_BROWSERS=1` restores the download in install. §4 process + helper only. §5 `AI_OS_POLICY_HOT_RELOAD=0`.

---

---

## [[D-062]] — Program Position Closes on Resolution (Ratified); Host-Relative Performance Budgets; No-Stash Bookkeeping + Conflict-Marker Gate

**Date**: 2026-09-09
**Task**: E-239, E-238 (Engineer handoff 2026-09-09 20:10 UTC; E-234..E-237 complete, master `56348c4`, CI green)
**Decision**: (§1) Ratify the E-234 resolution: program position closes only when an operand actually resolves the program. (§2) Performance budgets are host-relative: an absolute wall-clock budget is enforced only on the reference machine (CI); everywhere else the same test asserts a ratio to a measured baseline on that host. (§3) Bookkeeping never moves between branches by `git stash`; the pre-commit gate rejects conflict markers in any staged file and rejects a `.ai/state.json` that does not parse.

### §1 — Program position: RATIFIED as resolved
D-061 §2's two acceptance cases did pull against each other under a literal reading. The Engineer's resolution is the correct generalisation: program position stays OPEN while the operand does not say what runs — an unreadable variable (`node "$HELPER" …`) or an allowlisted entrypoint (`bash tests/run.sh …`) — and CLOSES on the first operand that resolves the program. That is why `--dlq-show .ai/memory/dlq.json` is an argument (the program resolved at `memory-worker-pool.mjs`) while `bash tests/run.sh src/bin/ai` is still caught. Ratified; the parity blueprint row is amended to this wording.

### §2 — Performance budgets: HOST-RELATIVE (E-239, Tier 2)
Two suites assert absolute budgets ("under 200ms", "hook warm-path under 250ms") that fail on a machine where `node -e 'process.exit(0)'` alone costs ~197ms, and pass on CI. Verified against clean master in a worktree, so it is a policy gap, not sprint fallout: it is the E-236 category one step further — not what the machine has but how fast it is — and neither E-236 remedy fits (nothing to supply; skipping hides a real regression). Ruling:
- Every performance assertion names its **baseline** — a trivial operation of the same kind measured on the same host in the same run (a bare `node` spawn for spawn-bound paths; a no-op hook for hook paths).
- On the **reference machine** (`CI=true`, ubuntu-latest) the absolute budget is enforced as today.
- Elsewhere the test asserts `elapsed ≤ k × baseline + slack` with `k` and `slack` declared next to the budget (defaults `k=2`, `slack=50ms`), so a genuine regression still fails locally while a slow host does not.
- The harness prints both numbers on every run (baseline, elapsed), so a budget failure carries its own evidence (the instrumentation lesson from this sprint).
- An absolute budget with no baseline is a `critic_tests` finding.

### §3 — No-stash bookkeeping + conflict-marker gate (E-238, Tier 2, `git-hooks.md`)
A conflicted `git stash pop` left conflict markers in `.ai/state.json`; they were staged and committed to master without the file being opened, and master carried invalid JSON until the next fix. The two real CI failures that exposed it were nearly dismissed as environmental. Ruling:
- **Rule**: `.ai/` bookkeeping moves between branches by commit + cherry-pick (or a bookkeeping-only commit on the target branch), never by stash. `ENGINEER.md` Core Rules and the `commit-crafter` skill state it.
- **Gate**: `hooks/pre-commit.sh` rejects any staged file containing a conflict marker at line start (`<<<<<<< `, `=======` between them, `>>>>>>> `) and rejects a staged `.ai/state.json` (or any `.ai/*.json`) that does not parse. Both are cheap, deterministic, and would have blocked `44243bc`.
- **Triage rule** (from the near-miss): after a run of environmental failures, a new CI failure is presumed REAL until its log is read — the E-236 question is asked of the failure, never assumed.

### Alternatives considered
1. **§2: skip performance tests off-CI** — rejected; a regression would then only surface after merge. **§2: raise the absolute budgets** — rejected; they would be wrong on the next slower or faster host.
2. **§3: a `git stash` wrapper that warns** — rejected; the gate on the committed content is the checkpoint that matters, and stash is not the only way to stage a conflicted file.

### Constraints driving this decision
- Tests must state what they require of the machine (D-061 §4); speed is a requirement like any other.
- Machine state files (`state.json`) are validated at the boundary where they enter history, not trusted from a tool's exit message.
- Evidence printed beats reasoning remembered (the sprint's own lesson).

### Impact
- Unlocks: E-239 (T2), E-238 (T2). Order: E-238 → E-239.
- Risk if wrong: §2's ratio could pass a slow-but-regressed path on a very fast host — the CI absolute budget catches that case.

### Rollback
§2 `AI_OS_PERF_ABSOLUTE=1` enforces absolute budgets everywhere. §3 `AI_OS_SKIP_CONFLICT_GATE=1`.

---

---

## [[D-063]] — Baselines Include the Instrument (Ratified); Leaked External State Is the Third Environment Dependence

**Date**: 2026-09-09
**Task**: E-240 (Engineer handoff 2026-09-09 21:40 UTC; E-238/E-239 complete, master `bf28ec7`, CI green 4471/0)
**Decision**: (§1) Ratify the E-239 strengthening and generalise it: a performance baseline must include the assertion's own measuring instrument. (§2) "What a previous run left behind" is the third variety of environment dependence after "what the machine has" (E-236) and "how fast it is" (E-239); every suite that creates external state registers cleanup in an EXIT trap before creating it, and the runner sweeps and reports leftovers.

### §1 — Baselines include the instrument: RATIFIED, generalised
D-062 §2 said "a no-op hook" for hook paths. The telemetry assertion's window is dominated by the two `node -e Date.now` calls it uses as a clock, so a bare-hook baseline would flatter it by ignoring its own instrument. The Engineer's `2 × node-spawn + no-op hook` is the correct reading and becomes the rule: **the baseline is the same operation kind PLUS whatever the assertion itself spends to measure it.** A baseline that omits the instrument is a `critic_tests` finding, same as a missing baseline. The literal reading is not wanted.

### §2 — Leaked external state (E-240, Tier 2)
The `ai start` suites leaked 50 tmux servers on one machine: the socket name used `$$` (recycled), and a FAILING assertion skipped the cleanup line, so leaks occurred only when something was already wrong — the worst shape, because the leak compounds the failure that caused it. Fixed at the cause; nothing sweeps generally. Ruling:
- **Register before create.** Any suite that creates external state (tmux servers/sockets, temp dirs outside the per-test sandbox, background processes, lock dirs, `~/.ai-os` mirror writes, `.ai/signal.json` entries) registers its cleanup in an `EXIT` trap BEFORE creating the state; cleanup never depends on reaching a later line. Names come from `mktemp` entropy, never from `$$`.
- **The runner sweeps.** `tests/run.sh` snapshots the inventory of known external-state kinds before the run and diffs after: tmux servers matching the test socket prefix, processes whose argv names the test sandbox, lock dirs under `.ai/`, and temp dirs under the harness root. Leftovers are reported as `LEAKED n <kind>` per suite and fail the run on CI (the reference machine must stay clean); locally they are reported and cleaned with `--sweep`.
- **Standing review question #3** in `critic_tests` / `ai-review`: "what does this test leave behind when an assertion fails halfway?" — alongside "what the machine has" and "how fast it is".
- `test-harness-isolation.md` records all three varieties together.

### Alternatives considered
1. **§1: keep the literal no-op-hook baseline** — rejected; it measured a smaller thing than the assertion did and would have passed a regression in the instrument itself.
2. **§2: rely on each suite's own trap** — rejected as the only path; the incident was a suite that believed it cleaned up. **§2: run every suite in a throwaway VM/container** — rejected for now; Docker is down and CI already is the clean reference; the sweep is cheap and works everywhere.

### Constraints driving this decision
- Evidence printed beats reasoning remembered (D-062): the sweep prints what leaked, per suite, every run.
- A cleanup that runs only on success is not cleanup.
- The reference machine (CI) must start and end clean, or its green is not believable (D-060 §1).

### Impact
- Unlocks: E-240 (T2).
- Risk if wrong: the sweep itself could kill a developer's unrelated tmux server — mitigated by matching only the test socket prefix and sandbox-named processes, never by age or count.

### Rollback
§1 none (test-policy wording). §2 `AI_OS_TEST_NO_SWEEP=1` disables the runner sweep; traps remain.

---

---

## [[D-064]] — EXIT-Trap Chaining in the Harness; Subshell-State Is Review Question #4

**Date**: 2026-09-10
**Task**: E-241 (Engineer handoff 2026-09-09 21:40+ UTC; E-240 complete, master `2a926c8`, CI 4498/0, full run 4501/0 with zero leaks)
**Decision**: (§1) Close the trap-replacement limitation at the cause: the harness chains `EXIT` handlers so a suite's own `trap … EXIT` can no longer replace the cleanup trap, raw `trap … EXIT` in a suite becomes a standards finding, and the 46 existing sites are converted mechanically to `on_exit`. (§2) Institutionalise the subshell-state pattern as standing review question #4 and as an engineering-standards rule: a helper that sets state for its caller is never invoked inside a command substitution.

### §1 — Trap chaining (E-241, Tier 2)
A suite that installs `trap … EXIT` after sourcing `assert.sh` replaces the `register_cleanup` trap; the runner sweep is the backstop, so nothing leaks past the run, but 46 suites are not fixed at the cause. Ruling, both halves:
- **Harness chains.** `assert.sh` shadows the `trap` builtin for the `EXIT` signal only: `trap <cmd> EXIT` appends `<cmd>` to the cleanup registry instead of replacing the handler; every other signal and every other argument shape passes straight to `builtin trap`. Zero suite changes are required for correctness on day one. The registry runs handlers LIFO, each in its own `( … )` so one failing cleanup cannot skip the next, and the harness prints `CLEANUP n handlers` on exit so the evidence is visible.
- **Suites converge.** `on_exit <cmd>` is the documented spelling; a new E-80 standards rule (`tests/**` scope) flags a raw `trap … EXIT` as a P1 finding, and the 46 existing sites are converted in the same task with a mechanical rewrite — the shadow makes the conversion a no-op behaviourally, so the risk is confined to the rewrite's syntax.
- The sweep stays as the backstop; `LEAKED` must remain zero after the conversion (that is the acceptance evidence).

### §2 — Subshell state: review question #4 + standards rule
Three times in two sprints a helper was called as `$(helper …)` and the state it set evaporated (E-239's baseline cache, the E-240 cleanup registry, `_self_stamp`'s output capture). Each was caught by an assertion written for another reason — the system working — and the recurrence is the signal. Ruling:
- **Standing review question #4** (`critic_tests`, `ai-review`, `ai-debug`): "Is this helper ever called inside a command substitution, a pipeline, or a `while read` loop, and does it set state that must outlive that call?"
- **Engineering-standards rule**: a shell helper returns DATA on stdout and sets STATE only in the caller's shell — never both. A helper that must set state is invoked as a plain command and returns data via `printf -v` / a nameref, or the state is recomputed by the caller from the data. The reason is written at each site, as the Engineer already does.
- No lint is funded now: the shape is too idiomatic to grade mechanically without an over-block (D-056 R3); the question plus the rule is the proportionate response. Revisit if a fourth incident occurs.

### Alternatives considered
1. **§1: convert the 46 suites only, no shadow** — rejected; the next suite to write a raw trap reintroduces the hole, and the sweep would again be the only defence.
2. **§1: shadow only, no conversion** — rejected; two spellings for one concept is the kind of drift the standards checker exists to prevent.
3. **§2: a shellcheck-style lint for `$(…)` around state-setting helpers** — rejected for now (over-block risk); question + rule first.

### Constraints driving this decision
- Fix at the cause, keep the backstop (D-063 §2).
- A gate that blocks the codebase's own idiom is a defect (D-056 R3) — hence question-not-lint for §2.
- Evidence printed: `CLEANUP n handlers` and `LEAKED 0` are the proof, not the reasoning.

### Impact
- Unlocks: E-241 (T2).
- Risk if wrong: shadowing `trap` surprises a suite that relies on REPLACING a handler — mitigated: only `EXIT` is chained, `builtin trap - EXIT` still clears, and the shadow is documented in `assert.sh`'s header.

### Rollback
§1 `AI_OS_TEST_NO_TRAP_CHAIN=1` restores the plain builtin (suites already converted to `on_exit` keep working). §2 process only.

---

---

## [[D-065]] — Suppressions Are Explicit Markers, Exemptions Are By Name; §35 Self-Report Closed; Fixture-First for Gate Code

**Date**: 2026-09-10
**Task**: none (Engineer handoff 2026-09-10; E-241 complete, master `9362e2b`, CI 4514/0, `LEAKED 0`, 43 `CLEANUP` lines local and CI agreeing)
**Decision**: (§1) Ratify the E-241 choice and make it policy for every standards rule: a false positive is silenced by an explicit, greppable in-file marker (`# standards:allow-<rule>`), never by loosening the pattern; a file that legitimately falls outside a rule is exempted BY NAME in the rule's config, never by narrowing the rule's scope. (§2) The self-reported §35 violation (a duplicate section appended to an Architect-owned blueprint, caught and reverted before it shipped) is closed with no remediation task; the standing rule "read before write on any Architect-owned file, especially one the handoff says was just updated" is recorded. (§3) Code that enforces a rule — standards rules, hooks, harness primitives — is written fixture-first: the failing fixture exists before the implementation, and the fixture runs on both bash 3.2 and CI's bash before the rule is considered green.

### §1 — Suppression and exemption policy
A heredoc that WRITES a `trap … EXIT` line is data, not an installation, and no pattern distinguishes the two. Loosening the regex would quietly reduce what the rule catches everywhere; a marker keeps every suppression visible to `grep` and to review. Likewise `tests/run.sh` (traps `EXIT INT TERM` without sourcing the registry) is exempted by name, so `tests/lib` stays in scope. Ratified and generalised: every E-80 rule supports `# standards:allow-<rule_id>` on the flagged line or the line above, the checker reports the count of active suppressions per rule in its summary (so a growing count is itself visible), and per-file exemptions live in `standards.json` next to the rule they exempt, with a one-line reason.

### §2 — §35 self-report
The Engineer appended a duplicate subshell-state section to `engineering-standards.md` while syncing mirrors, caught it during the sync, and reverted it; the file's committed diff is the Architect's alone (verified: one `## Subshell State` heading). The failure was writing before reading a file the handoff had said was already updated. Closed: the self-report is the system working, no task. Rule recorded in `ENGINEER.md` Core Rules via the next Engineer edit of that file: before touching any `.ai/` file named in the current handoff, read it first; the handoff is the notice, not the permission.

### §3 — Fixture-first for gate code
Four defects in E-241 were each caught by a fixture and none by reasoning: the shadow swallowed the library's own trap; a `BASHPID` guard absent in bash 3.2 would have behaved differently on macOS than on CI (the environment-dependence class inside the code enforcing it); an acceptance fixture ran in a subshell and tested the opposite case; the rule flagged its own heredoc. Across D-062–D-064 the ratio has not shifted. Ruling: for gate code the failing fixture is written before the implementation, the fixture asserts the property on both the local shell and CI's shell before the rule is called green, and a review of gate code asks first "which fixture would have caught this?" rather than "is the logic right?". This is the D-058 §5 property rule applied to the tools that enforce properties.

### Alternatives considered
1. **§1: loosen the regex for the heredoc case** — rejected (silent reduction in coverage). **§1: narrow the rule's scope to exclude `tests/run.sh`'s directory** — rejected (loses `tests/lib`).
2. **§2: a remediation E-## for the reverted edit** — rejected; nothing shipped, and the report itself is the desired behaviour.
3. **§3: a mechanical bash-3.2 compatibility lint** — deferred; the fixture-on-both-shells rule covers it without an over-block risk.

### Constraints driving this decision
- Coverage reductions must be visible (greppable markers, counted suppressions).
- Architect-owned files are read before written (E-201, this incident).
- Evidence before theory (D-062/D-063): gate code is only as good as the fixture that fails without it.

### Impact
- No E-## registered; the Engineer queue is empty and no work is pending. The §1 marker-count summary and the §2 ENGINEER.md line ride along with the next task that touches the standards checker or the rulefile.
- Risk if wrong: markers could accumulate unnoticed — mitigated by the per-rule suppression count in every checker run.

### Rollback
Policy only; nothing to roll back.

---

---

## [[D-066]] — All-Claude Triad Becomes the Default Topology (Architect on Fable, Engineer on Opus); Overlay Path Fix; Project Cleanup Sprint

**Date**: 2026-09-10
**Task**: E-242, E-243, E-244, E-245, E-246 (user request 2026-09-10)
**Decision**: (§1) The framework DEFAULT topology is the all-Claude Triad — `architect = claude:1` on model `fable`, `engineer = claude:0` on model `opus` — superseding D-050's `agy` default. `agy` and `gemini` remain fully supported providers (D-052 adapters stay), selected by `roles.json` or the `--architect/--engineer` install flags. (§2) The `ai start` failure "Settings file not found: .claude/settings.architect.json" is a path-resolution defect: the overlay is referenced cwd-relative; it becomes absolute and `ai pane` self-heals a missing overlay. (§3) `ai init`/`ai install`/`ai sync` banners and every owner/footer label derive from `roles.json` (provider AND model), never from a vendor literal. (§4) Workspace directories are generated only for providers that serve a role; unmapped provider workspaces are reported by `ai doctor` and removed only by an explicit `ai sync --prune-providers`. (§5) Repo hygiene and a v3.1.0 release close the D-054→D-066 series.

### Why needed
This project already runs both roles on Claude (D-054). The user hit `Error: Settings file not found: .claude/settings.architect.json` from `ai start`, `ai init` still announces an `agy` Architect, `roles.json` carried no model so both panes ran the same model, and the repo accumulated agy/gemini workspace residue (`.gemini/`, `.agents/`), a stray tracked file named `bash` containing a shell error, an untracked `.DS_Store`, a Gemini-era plan, and 124 task rows in `TASKS.md`.

### §1 — Default topology
- `src/templates/roles.json` and `_write_roles_json` defaults: `architect: {provider: claude, pane_identifier: "1", model: "fable"}`, `engineer: {provider: claude, pane_identifier: "0", model: "opus"}`. Model values are the CLI's aliases (`fable`, `opus`, `sonnet`) or a full model id; `ai pane` forwards `--model` (already wired, E-208).
- Rulefile headers: `ARCHITECT.md` "defaults to the `agy` provider" → "defaults to the `claude` provider (model `fable`)"; `ENGINEER.md` §35 redirect text names the Architect by role, not by `agy`. `GEMINI.md`/`CLAUDE.md` shims stay (D-051).
- This project's `.ai/roles.json` now carries the models (Architect edit, this decision).

### §2 — Overlay path defect (E-242)
`provider-adapter.mjs` emits `--settings .claude/settings.{role}.json` relative to the process cwd; any pane whose shell does not start in the project root (rc-file `cd`, a pre-existing session, a subdirectory launch) fails at the CLI. Ruling: the resolver substitutes an ABSOLUTE path rooted at the `.ai/` parent; `ai pane` generates a missing overlay from `roles.json` before exec (same code path as `ai sync`, idempotent), and `ai start` verifies each role's overlay before sending keys. Regression tests launch from a subdirectory and from a cwd outside the project.

### §3 — Banners and labels derive from roles.json (E-243)
`ai init`/`ai install`/`ai sync` print `Architect (claude · fable)` / `Engineer (claude · opus)` from the mapping; the legacy `'Architect (Agy)'` owner-regex (`src/bin/ai` ~1657), the `Agy (Architect)` footer (~1927), and any remaining vendor literal in user-facing text are replaced by role-derived labels. README and CONTRIBUTING describe the all-Claude default with `agy`/`gemini` as alternative providers.

### §4 — Provider workspace hygiene (E-244)
`ai sync` provisions `.claude/`, `.agents/`, `.gemini/` only for providers mapped in `roles.json` (plus `.claude/` whenever the hooks need it). `ai doctor` reports an unmapped provider's workspace as `stale provider workspace`; `ai sync --prune-providers` removes it, manifest-aware (E-220), never silently. `src/agents`, `src/gemini` adapters stay (D-052). In this repo `.gemini/` and `.agents/` are removed by that flag once it exists.

### §5 — Hygiene + release (E-245, E-246)
Remove the tracked stray `bash` file; gitignore `.DS_Store` and `testsprite_tests/tmp/`; archive DONE tasks out of `TASKS.md` (`archive_done_tasks`, state stays intact); `plans/agentic_upgrades_phase2.md` (Gemini-era, `better-sqlite3`) moved to `plans/archive/` by the Architect. Then `release-manager` cuts **v3.1.0** with a CHANGELOG aggregating D-054→D-066 / E-208→E-246.

### Alternatives considered
1. **Keep `agy` as the default and document the override** — rejected; the default should be the topology the maintainer runs and the one the gates were hardened for.
2. **Fix the overlay error by documenting "run ai sync first"** — rejected; the path is wrong for any cwd, and doctor already knew the file was missing — the launcher must not hand the failure to the CLI.
3. **Delete `src/gemini`/`src/agents`** — rejected (D-052); only unmapped workspace copies go, and only explicitly.

### Constraints driving this decision
- Provider-agnostic by configuration (D-050/D-052): defaults change, adapters stay.
- No vendor literal in user-facing text; labels derive from `roles.json` (D-054 lineage, E-213).
- Nothing is deleted silently (E-220 manifest discipline).

### Impact
- Unlocks: E-242 (T2), E-243 (T2), E-244 (T2), E-245 (T1), E-246 (T1 release, last). Order: E-242 → E-243 → E-244 → E-245 → E-246.
- Risk if wrong: a downstream project still mapped to `agy` sees no change (its `roles.json` wins); a fresh install gets the all-Claude default and needs only `claude` on PATH.

### Rollback
`ai install --architect agy:1 --engineer claude:0` restores the D-050 mapping per project; the template default can be reverted in one commit. §2 is a pure fix.

---

---

## [[D-067]] — Restore `ai sync`'s Dead Half; Strip Only for Gemini; Booted-Build Staleness Is Announced, Not Hot-Reloaded; Suppression Counts; Empty-Corpus Guard

**Date**: 2026-09-10
**Task**: E-247, E-248, E-249, E-250, E-251 (Engineer handoff 2026-09-10; D-066 sprint complete, v3.1.0 tagged, master `dded03d`)
**Decision**: Four deliberately-unfixed defects are ruled and funded, plus the fifth harness variety. (§1) `do_sync`'s unreachable second half is restored step-by-step under fail-open guards with a reachability test. (§2) `strip_gemini_agent_fields` is a Gemini-provider adapter step and runs only when producing a `.gemini/` workspace — never on the install mirror. (§3) A running MCP server announces the build it booted with; `ai sync`/install report stale running servers; task completion requires install + restart evidence when server or CLI code changed; the state projector is NOT hot-reloaded. (§4) D-065's suppression-count summary ships as its own task. (§5) A rule-scanning suite fails when its corpus is empty. Also ratified: the E-244 reversal of E-212's keep-unserved-workspace behaviour, and recording 3.0.0 as missing rather than reconstructing it.

### §1 — `do_sync` second half (E-247, Tier 2, `bug-reproducer` first)
Since E-217's early `return 0`, hook install, doc regeneration, the WAL checkpoint, REPO_MAP, the Memory Palace index, the E-233 gitignore and the E-237 policy report have not run on `ai sync`; the command never prints "Done." and a trial restore exits 1 under `set -e`. Ruling: restore the block one step at a time, each step wrapped so a failure prints `sync: <step> skipped — <reason>` and continues (fail-open, as every step was designed); `ai sync` ends with a step summary and the literal `Done.`; a reachability test asserts every named step's marker appears in the output of a full sync in a temp project, and a second test asserts the summary line is present on the happy path. The early return is replaced by the collision-guard's own error branch only.

### §2 — Frontmatter strip (E-248, Tier 2)
The strip exists because the Gemini CLI rejects Claude-only frontmatter keys. Running it on the install mirror means E-212 provisioning copies stripped files into `.claude/agents/`, so a Claude Architect loses `allowed-tools`, `user-invocable`, `disable-model-invocation` — degrading the D-066 default. Ruling: the mirror is canonical and untouched; the strip is applied only to the copy written into a `.gemini/` workspace when `gemini` serves a role. Re-install after the fix; a test asserts the three keys survive in `.claude/agents/*.md` after `ai sync` under the default mapping, and are absent only in a `.gemini/` copy.

### §3 — Booted-build staleness (E-249, Tier 2)
ESM caches modules for the process lifetime; the task synchroniser served the pre-E-245 projector and stripped the archive pointer on every write. E-237 hot-reloads the four POLICY modules, and its staleness notice lives inside the dead code of §1. Ruling, three parts and one refusal:
- Every MCP server records its **booted build** (source mtime + short hash of its entry file and `src/mcp/shared/*`) at startup and returns it in `_meta.booted_build` on every tool result; `verify_markdown_sync`, `run_preflight` and `ai doctor` compare it with the mirror and emit `[STALE_SERVER] <name> booted <ts>, mirror changed <ts> — restart required`.
- `ai sync` and `install-ai-os.sh` print the same list at the end (the E-237 notice, reachable again via §1).
- **Task completion gate**: `ai-task` refuses to mark DONE a task whose diff touched `src/mcp/**` or `src/bin/**` unless the handoff/LOG records `bash install-ai-os.sh` + a server restart (the three CI-only failures this sprint were all a laptop mirror a release behind).
- **Refusal**: `state-db` / the projectors are NOT hot-reloaded. The write path's correctness must not depend on a mid-process module swap; a stale server is announced and restarted, not patched live (the D-056 restraint applied to state).

### §4 — Suppression-count summary (E-250, Tier 1)
D-065's carried instruction ships on its own: the standards checker prints active `# standards:allow-<rule>` suppressions per rule in every summary, and lists the by-name exemptions from `standards.json`.

### §5 — The scan that never ran (E-251, Tier 1)
Three rule-scanning suites built their corpus with `find` over roots that E-244 stopped provisioning; `find` failed, the corpus was empty, and the suites would have reported "no violations" forever. Ruling: a harness helper `corpus_or_fail <min> <root>…` builds the corpus, fails the suite when a root is missing or the count is below the minimum, and prints the count; the three suites use it; standing review question #5 for `critic_tests`/`ai-review`: "can this scan return an empty set and still pass?".

### Ratifications
- **E-244 reverses E-212's keep-unserved-workspace rule** — ratified; the properties E-212 needed (an unserved provider never aborts the sync; a served one gets its role's skills) hold on both sides and are asserted.
- **CHANGELOG records 3.0.0 as untagged and unchangelogged** rather than reconstructing it — ratified; a reconstructed section would be fiction.

### Alternatives considered
1. **§1: delete the dead half** — rejected; every step in it is a ruled feature that was silently lost.
2. **§3: hot-reload `state-db` like the policy modules** — rejected (write-path integrity); **§3: have servers exit on source change** — rejected (the harness does not restart them; an announced stale server is recoverable, a dead one is not).
3. **§2: keep the strip and re-add keys for Claude** — rejected; two transformations of one file drift.

### Constraints driving this decision
- Fail-open steps must still be REACHABLE and must SAY when they skip (§1).
- The mirror is canonical; provider-specific transformations happen at the provider boundary (D-052).
- State writes never depend on live module swaps; staleness is announced with evidence (D-062 lineage).

### Impact
- Unlocks: E-247 (T2), E-248 (T2), E-249 (T2), E-250 (T1), E-251 (T1). Order: E-247 → E-248 → E-249 → E-251 → E-250 (restore reachability first, since §3's notice depends on it).
- Risk if wrong: §1 could resurface an old failing step — mitigated by per-step fail-open wrappers and the reachability test.

### Rollback
§1 `AI_OS_SYNC_MINIMAL=1` stops after provisioning (the current behaviour, made explicit). §2 `AI_OS_STRIP_MIRROR=1`. §3 `AI_OS_BUILD_STAMP=0` suppresses the meta and the gate. §4/§5 helpers only.

---

## D-068 — One tmux Session per Project; the Stamp Is the Identity; the Watcher Scopes to Its Session

**Date**: 2026-09-11
**Task**: E-252, E-253 (Architect ruling on the operator's report: several projects started with `ai start` all landed in one session and interfered with each other's watchers and handoffs)
**Decision**: `ai start` creates one tmux session per project, named after the project (sanitised basename, `.ai/start.json` `session` still overrides), owned by a session-environment stamp `AI_OS_PROJECT=<physical path>` that discovery, `--status` and `--kill` use instead of the name; a name already held by another project or by a foreign session is suffixed with a short path hash; a live legacy `aios:<basename>` window is adopted in place with a migration notice; only the invoking client is moved (`switch-client`/`attach-session`, never `select-window` on a shared session). `ai watch` restricts its candidate panes to its own session in addition to the project path, and compares paths physically (`pwd -P`).

### Why needed
A tmux session has ONE current window shared by every attached client. With every project in `aios`, `ai start` for project B ran `select-window`/`switch-client` to B's window and flipped the terminal showing project A as well. The project window was found by NAME only, so same-basename checkouts shared a window and a drifted name produced a duplicate window beside the old one. Per-project watchers all scanned `list-panes -a` over the same session, relying on the cwd prefix alone — which also failed silently for a project entered through a symlink, because tmux reports the resolved path and `pwd` the logical one.

### Alternatives considered
1. **Keep one shared session, fix only the client movement** — rejected; `switch-client -t <window>` in a shared session still changes that session's current window for every client. The property the operator needs (independent projects) is a property of sessions, not windows.
2. **Name the session after the project and stop there** — rejected as insufficient; same-basename checkouts and a foreign session with the same name would be adopted by name. The stamp makes ownership explicit and the name a label.
3. **Prefix every session (`ai-<name>`)** — rejected; the operator asked for sessions named after the project, and the stamp already distinguishes AI-OS sessions from foreign ones.
4. **Kill and recreate the legacy `aios` window on first run** — rejected; destroying live agent panes without asking is exactly what `--kill` requires `--yes` for. Adopt in place, print the migration line.
5. **Chosen** — per-project session + stamp + suffix-on-collision + legacy adoption + session-scoped watcher.

### Constraints driving this decision
- Every value that reaches tmux is an exec surface (E-208 audit): the name is produced by a whitelist rewrite, the stamp is only compared.
- Idempotency (D-059 §4) must survive the migration: an operator mid-sprint in `aios` must not get a second set of panes.
- Live tmux tests run on an isolated server with `register_cleanup` before create (E-240).

### Impact
- Unlocks: E-252 (Tier 2, launcher), E-253 (Tier 2, watcher). Order E-252 → E-253.
- Risk if wrong: a stamp read that fails on an old tmux would make every run create a fresh session — mitigated by the fail-open "proceed by name and say ownership was not stamped" path and its test.

### Rollback
`AI_OS_SHARED_SESSION=1` (or `.ai/start.json` `{"session":"aios"}`) restores the shared session; `AI_WATCH_ALL_SESSIONS=1` restores the watcher's all-sessions scan. No state change to undo.

---

## D-069 — AI-OS v4 Is Claude-Native: Remove the agy/gemini Providers and TestSprite; the Tester Is a Headless Claude Role on Sonnet

**Date**: 2026-09-11
**Task**: E-254, E-255, E-256, E-263 (operator ruling: "total cleanup — remove gemini and agy everywhere, replace TestSprite with Claude, update the README; the project goes fully Claude-scoped"). Task ids corrected 2026-09-13: the release task was registered as E-263 after D-070 took E-257..E-262.
**Decision**: Delete every `agy`/`gemini` adapter, workspace, shim, plugin builder, TOML command, field strip and model pin; keep the role→provider decoupling (`roles.json`, `providers.json`, `provider-adapter.mjs`) with exactly one provider, `claude`. Replace TestSprite with a headless Claude Tester role (`tester`: `claude`, model `sonnet`, `haiku` for `--fast`) dispatched by `ai-test` as the `test_engineer` subagent, its label derived from `roles.json` like the other two. `CLAUDE.md` stays as the one auto-load shim; `GEMINI.md`/`AGENTS.md` go. `ai sync` prunes manifest-owned legacy workspaces and only PRINTS for anything it did not generate. Ship as v4.0.0 with a BREAKING section. Blueprint: `.ai/blueprints/claude-native-consolidation.md`.

### Why needed
Both roles have run on Claude since D-066. The agy/gemini branches are now the largest body of dead code in the CLI (163 hits in `src/bin/ai`, 22 in the installer, 59 test files, 218 lines across 27 blueprints) and they still cause defects — D-067 §2 (E-248) existed only because a Gemini strip ran on the install mirror. TestSprite needs an API key, is never exercised by the harness, and its name is hard-coded in five label sites that D-066 already had to fix for the other two roles.

### Alternatives considered
1. **Keep the adapters behind flags** — rejected; a flag keeps dead code compiled into every path and tested by nobody. Removal is by deletion.
2. **Also delete the role/provider decoupling** — rejected; `roles.json` is how models are configured per role and how labels are derived (D-066). A single-entry registry costs nothing and keeps the door open.
3. **Tester as a third pane-bound role** — rejected; a test generator has no interactive session to keep, and a third pane would change the D-059 layout for no benefit. Headless subagent of the Engineer.
4. **Tester on Opus** — rejected on cost; **on Haiku by default** — rejected on quality for test authoring against a real harness. Sonnet 5 default, Haiku 4.5 as `--fast`. Aliases, never dated ids.
5. **Rename `src/claude/` to `src/provider/` now that it is the only one** — rejected (D-052 reasoning still holds: it is a provider adapter directory; renaming ~25 mirror tests for cosmetics is the same trade-off D-052 declined).

### Constraints driving this decision
- Sovereignty gates and mirror-identity tests must survive: personas move as files, not as rewrites; `.claude/agents/*.md` end byte-identical to `src/claude/agents/*.md`.
- `ai sync` deletes only what the sync manifest owns (E-220) — an operator's hand-written `.gemini/` content is never removed silently.
- Every wave touches `src/bin` and `src/mcp` → D-067 §3 install + restart gate applies to each PR.
- Order: D-067's E-249..E-251 and D-068's E-252..E-253 first; then E-254 → E-255 → E-256 → D-070 insights fixes → E-263 (release last, so v4.0.0 carries the fixes).

### Impact
- Unlocks: E-254 (T2), E-255 (T2), E-256 (T2), E-263 (T2).
- Supersedes: D-050's default providers, D-051's `GEMINI.md` shim, D-052's plural provider directories (the reasoning stands, the set shrinks to one), E-45 Gemini Model Mandate. D-053's shell-native `ai add-task`/`ai handoff` STAY — they are useful on Claude too and the bridge depends on them.
- Risk if wrong: a future non-Claude provider must be re-added as an adapter; the registry shape makes that a config + adapter change, not an architecture change.

### Rollback
Tag `v3.1.0` + `bash install-ai-os.sh`. No in-version flags for the removed providers. `AI_OS_KEEP_LEGACY_WORKSPACES=1` makes `ai sync` print instead of prune.

---

## D-070 — Telemetry Isolation First; Then the Two Real Signals (ai-insights 2026-09-11)

**Date**: 2026-09-11
**Task**: E-257..E-262 (from `~/.ai-os/INSIGHTS.md` regenerated 2026-09-11, 51,382 executions, meta_analyst)
**Decision**: The insights wave is ordered by what the report proved. (§1) Test isolation for telemetry — the suite writes into the operator's `~/.ai-os/telemetry.sqlite`; ~92% of the store is fixtures; fix the seam, add a leak assertion, reset the store once with a backup. (§2) `execute_code` is rejected 935/935 times at 4 ms across three reports — an environmental precondition (Docker) that no surface announces; make `ai doctor`, the startup log and the rejection message say WHY, and record one incident per session. (§3) `task_velocity` counters are wired (all zeros since the first report). (§4) `activate_domain` has a genuine 20% error rate in live traffic and no wrapper — audit the error classes, then an `ai-domain` skill. (§5) Normalise `tool_name`/timestamps across the two emitters and fix the staleness probe's double count. (§6) `handoff_control`'s 780 errors are re-read after §1 — no fix funded on contaminated numbers. WITHDRAWN: the `ai-patch`/`ai-map` skills and the `patch_file` deprecation from the two prior reports — they were fixtures.

### Why needed
Two consecutive reports recommended work against numbers produced by the test suite. A report that cannot tell operator traffic from fixtures is worse than no report: it directs engineering at phantoms (`patch_file` 56% "errors": 1,920 fixture calls, 0 live) while the one tool that has never worked for a real caller (`execute_code`) sat at 100% rejection for two months.

### Alternatives considered
1. **Tag fixture rows with a heuristic and keep the store** — rejected; single-use hash + test-day is a good detector but not a proof, and 8% real traffic is not worth a migration. Backup + reset.
2. **Fix `patch_file`'s md5 contract as the prior report asked** — rejected; zero live calls. Fixtures exercising a guard are the guard working.
3. **Wrap `execute_code` in a skill** — rejected; it is refused before any work happens. Announce the precondition instead.
4. **Skip §5 as cosmetic** — rejected; one tool under two names with 75× different average latency makes every latency table wrong.

### Constraints driving this decision
- Leaked external state fails the run (D-063); the live telemetry DB is external state.
- Environmental preconditions are announced with evidence, never silently booked (E-179/D-062 lineage).
- No back-migration of telemetry rows; normalise at write time.

### Impact
- Unlocks: E-257 (T2), E-258 (T2), E-259 (T2), E-260 (T2), E-261 (T1), E-262 (T1, conditional). Order: E-257 first — every later number depends on it.
- Risk if wrong: resetting the store loses the 13,093 live rows — mitigated by the dated backup and by the fact that they are what the next 30 days will regenerate cleanly.

### Rollback
`AI_TELEMETRY_DB_PATH` unset restores the shared path; the backup file restores the store. §5 changes emitters only.

---

## D-071 — The Completion Gate Reads State, Not Prose; Generated Blueprints Take No Hand-Authored Sections; the Harness Strips Inherited Launch Variables; Suppression Lives in `validateFile`

**Date**: 2026-09-13
**Task**: E-264 (ratification of the E-249/E-250 deviations; Engineer handoff 2026-09-11 — D-067 and D-068 complete, PRs #56–#58 merged, master `632b362`)
**Decision**: Four ratifications and one new rule. (§1) D-067 §3's task-completion gate is ratified AS IMPLEMENTED: it lives in `update_task_status` — the only place a refusal can be enforced — and takes its evidence from STATE: the install mirror still differs from `src/` under `src/mcp/**` or `src/bin/**` (lockfiles excluded), or a running server is serving a build that is no longer on disk. It does not read `LOG.md`, does not reconstruct "the task's diff", and is exempt outside the framework clone. The third bullet of D-067 §3 is superseded by this wording. (§2) A GENERATED blueprint — `mcp.md`, `_INDEX.md`, any file whose first line says AUTO-GENERATED — never receives a hand-authored section and is never named as a task's specification. Booted-build staleness is specified in `.ai/blueprints/telemetry-hardening.md §Booted-Build Staleness`, the blueprint that owns the interceptor recording it. There is NO appendix mechanism for generated files. (§3) `src/shared/build-stamp.mjs` is named in `architect.md §4` (D-057). (§4) Inherited LAUNCH variables are the fourth shape of environment dependence: the harness strips them centrally in `tests/lib` from a named list before any suite, hook, resolver or server is spawned; a suite that needs one sets it explicitly; per-suite `env -u` is retired; standing review question #7. → E-264. (§5) `validateFile` is the standards checker's only public entry: suppression markers and by-name exemptions are applied there, AFTER a rule fires (E-250); `RULE_REGISTRY` handlers return raw findings by design, and a caller may invoke one directly only in that rule's own unit test on a marker-free fixture.

### Why needed
E-249's task text named a specification (`mcp.md §Booted-Build Staleness`) that `ai sync` regenerates away on every run, and asked a markdown skill to refuse — which markdown cannot do — on the evidence of a LOG line, which proves only that words were typed. Three consecutive tasks (E-248, E-249 twice) then lost assertions to variables the suite inherited from the tmux pane it ran in — `AI_OS_PANE_ROLE` from `ai pane`, `AIOS_WORKSPACE` from the AI-OS shell — each time failing in the direction that looks like a product bug, and each time fixed with a per-suite `env -u` that the next suite will have to rediscover. E-250's central suppression created a bypass (`leaked_state_test` hit it the day it shipped) that the next direct-handler caller will hit the same way.

### Alternatives considered
1. **§1: parse `LOG.md` for `bash install-ai-os.sh`** — rejected; evidence that words were typed, and the diff a task id names is not determinable (uncommitted, on a branch, or merged).
2. **§1: keep the gate in the `ai-task` skill as D-067 wrote it** — rejected; a skill is prose, `update_task_status` is where DONE is written and the only place a refusal takes effect.
3. **§2: an appendix or `<!-- hand -->` island the generator preserves across regeneration** — rejected; a generator that merges hand-written islands makes one file carry two sources of truth (the D-067 §2 "two transformations drift" problem), and `mcp_doc_sync_test` S02's byte-identity gate would need an exemption to allow it.
4. **§4: keep per-suite `env -u`** — rejected; three suites each rediscovered the rule. **§4: `skip_unless_env`'s inverse (skip when the variable is set)** — rejected; the variable is contamination, not an optional requirement; strip is the correct default and a suite that wants the variable opts in. **§4: make the hooks ignore launch variables under a test flag** — rejected; that tests a path production never takes (E-244's "filter the roots" mistake in a new place).
5. **§5: apply suppression in the handlers as well as `validateFile`** — rejected; two places to count is how D-065's uncounted-suppression defect returns.

### Constraints driving this decision
- A gate takes its evidence from state, never from a report that something was done (D-062, D-067 lineage).
- A generated artefact has exactly one source; hand-authored content lives in hand-authored files (D-067 §2 lineage).
- Harness rules are central and named, never per-suite folklore (D-061 → D-067: supply-or-skip, host-relative budgets, leak sweep, trap chaining, corpus floor).
- One definition, reused — the `validateFile` entry, the `LAUNCH_VARS` list (D-064, D-065).

### Impact
- Unlocks: E-264 (T1, after E-257 so the two `tests/lib` changes do not interleave). Ratifies E-249 and E-250 as shipped; supersedes D-067 §3 bullet three; corrects E-249's specification pointer in the record (the task is DONE; its text is not rewritten).
- Risk if wrong: §4's list is incomplete on the day a hook starts ranking a new variable — mitigated by the no-dead-entries test, the same-change rule and review question #7. §2 leaves `mcp.md` purely generated; a reader looking there for the staleness spec finds a pointer only if the generator emits one — the generator is Engineer territory and is NOT asked to change.

### Rollback
§4 `AI_OS_TEST_KEEP_LAUNCH_ENV=1` skips the strip. §1, §2, §3 and §5 are documentation of shipped behaviour; their rollbacks are E-249's `AI_OS_BUILD_STAMP=0` and E-250's own.

---

## D-072 — Continuous Integration Moves Off GitHub Onto the Operator's Machine (`ai ci`)

**Date**: 2026-09-16
**Task**: E-265..E-268 (operator instruction 2026-09-16: "we won't do the project's CI on GitHub anymore; we will do it locally on our machine")
**Decision**: Retire `.github/workflows/test.yml`. Its two jobs become `ai ci run`, which tests a COMMITTED sha in a detached `git worktree` under a throwaway `$HOME` with `install-ai-os.sh` run from that sha, and writes a `ci_runs` row in `state.sqlite` plus a log under `~/.ai-os/ci/`. "CI green" now means a non-dirty PASS row for the commit. The `update_task_status(DONE)` gate and a new `pre-push` hook read that row (bookkeeping-only `.ai/**` commits ride on their tested ancestor; bypasses are recorded as SKIPPED rows with a reason). `AI_OS_CI=local` keeps E-240's leak-fails rule and E-239's host-relative perf budgets. Blueprint: `.ai/blueprints/local-ci.md`.

### Why needed
The operator is discontinuing GitHub-hosted CI. D-060 made "nobody looked at CI" a named failure and put a `gh run` read in front of every DONE; removing the workflow without replacing the READ would silently return the project to a hard-coded green badge. The workflow also did three things a laptop run does not: a clean checkout, a fresh mirror installed from the commit under test, and a record. The DIGEST's own Known Risks (the lagging mirror, a server serving a stale build) are the failures a bare `bash tests/run.sh` cannot see.

### Alternatives considered
1. **Keep GitHub Actions and add a local runner beside it** — rejected; the operator's instruction is to stop using GitHub CI, and two sources of "green" is the D-067 §2 two-transformations problem applied to verification.
2. **`bash tests/run.sh` on the working tree as "CI"** — rejected; it tests uncommitted files against the laptop's lagging `~/.ai-os` mirror (Known Risk since E-244) and leaves no record a gate can read (D-071 §1: gates read state, not prose).
3. **Run the suite in a `pre-push` hook synchronously** — rejected as the primary mechanism; a multi-minute blocking push invites `--no-verify`. The hook CHECKS for a record (fast); the run is an explicit, recorded step.
4. **`act` or another GitHub-Actions emulator** — rejected; it needs Docker, which E-258 shows is absent on this machine 935/935 times, and it would keep the workflow YAML as a second description of the pipeline.
5. **`CI=true` for local runs** — rejected; the absolute performance budgets were calibrated on the ubuntu runner and fail on this host (E-239's 381 ms). A distinct `AI_OS_CI=local` keeps leak-fails and host-relative budgets.
6. **Gate DONE on the run everywhere** — rejected for downstream projects; the gate activates only once a project has a `ci_runs` row, so an upgrade cannot break a project that never adopted `ai ci`.

### Constraints driving this decision
- A gate takes its evidence from state (D-062, D-067, D-071 lineage): the row, never a log line or a badge.
- Isolation is the property that made the GitHub run trustworthy (fresh checkout, fresh HOME); the local runner must reproduce it or it measures the laptop (test-harness-isolation.md, varieties 1 and 3).
- Bypasses are explicit and recorded (D-065): `AI_OS_CI_SKIP` requires a reason and writes a row.
- Linux coverage is lost: E-230's three defects reproduced only on ubuntu. `ai ci run --linux` inside a `node:22` container is DEFERRED until Docker exists on the operator's machine; the recorded toolchain and E-236 SKIP accounting are the interim mitigation. Open risk.

### Impact
- Unlocks: E-265 (runner + `AI_OS_CI=local`), E-266 (`ci_runs` + readers), E-267 (gates + consumers), E-268 (decommission). Sequenced after E-255 and before E-256; E-263's BREAKING list gains the workflow removal.
- Risk if wrong: an isolation gap in the runner would let a green row certify code that only passes on this laptop, with nobody else running it — exactly the pre-D-060 state, now with a row that looks authoritative. The first-run duration measurement and the toolchain columns exist to make that drift visible.

### Rollback
Revert the E-268 deletion commit (the workflow stays in git history); `AI_OS_CI_GATE=0` and `AI_OS_CI_SKIP=1` disable the two gates; drop `ci_runs` via the migration's down path; delete `~/.ai-os/ci/`. GitHub branch protection is restored by the operator.

---

## D-073 — Role Panes Are Bound by a tmux Pane Option, and a Held Handoff Is Never Silent

**Date**: 2026-09-17
**Task**: E-269, E-271 (operator report 2026-09-17: "ai watch and handoff is sometimes sluggish and doesn't trigger immediately")
**Decision**: `ai pane <role>` binds the role with `set-option -p -t "$TMUX_PANE" @ai_os_role <role>`; `resolve_pane` Pass 1 matches that option among AGENT panes only; titles are cosmetic and never routed on. A held entry records `hold_reason`/`hold_since`/`attempts` in `signal.json`, prints one stderr line per change and appears in `ai start --status` and `ai doctor`. `roles.json` is re-read on mtime change; both signal writers are atomic and never write unlocked; suite-started watchers are registered for cleanup and counted by the leak diff. Amendment: `.ai/blueprints/interactive-bridge.md §Binding by Pane Option`.

### Why needed
The loop is not slow — median delivery is 1 s over 50 signals. It STALLS: two Engineer handoffs from 2026-09-16 are still undelivered under a healthy watcher, and the four multi-hour outliers were each delivered by a different watcher pid than their neighbours, i.e. by a restart. `ai pane` pins the role title with an untargeted `select-pane -T`, which after `ai start`'s untargeted `split-window` lands on the watcher's own bash pane; Pass 1 matches the title without checking for an agent, the ready check says busy, and `MAX_HOLD=0` holds forever with no output. Four other projects on this machine carry the same mis-title, and `ai_watch_test.sh:546` asserts the failure as correct. Independently, Claude Code overwrites pane titles with its conversation summary, so title-based binding never survived on the agent panes anyway.

### Alternatives considered
1. **Target the title (`-T … -t "$TMUX_PANE"`) and keep title routing** — rejected as sufficient; the title is overwritten by Claude Code within seconds, so Pass 1 degrades to the ordinal pass, which miscounts once subagent panes appear. A pane option is invisible to the program in the pane.
2. **Expire held entries (`MAX_HOLD>0`)** — rejected; expiry turns a stall into silent loss. Report, do not expire.
3. **Poll faster / fewer python calls per tick** — rejected as the fix; ticks cost ~1.3 s and were never the cause. Not funded.
4. **Teach the ready check to detect a thinking Claude** — deferred; no observed failure, no signal to read from `pane_current_command`.
5. **Write unlocked after the lock timeout (current behaviour)** — rejected; an in-place `writeFileSync` racing the watcher's rename can lose an append. Fail loudly with `[SIGNAL_LOCKED]`.

### Constraints driving this decision
- Explicit configuration beats heuristics (D-054 precedence) — a pane option is configuration; a title is a heuristic the pane's program can overwrite.
- A stuck queue must look different from an idle one (D-060/D-071 lineage: the harness tells the truth).
- Leaked processes are the third environment dependence (D-063): test watchers are external state.

### Impact
- Unlocks: E-269 (binding + status column + test fix, first after E-267), E-271 (visibility, re-read, atomic writers, watcher hygiene).
- Risk if wrong: tmux versions without pane options (`set-option -p` needs tmux ≥ 3.0) — `ai start` already requires modern tmux (D-059); the ordinal pass remains as the fallback.

### Rollback
`AI_WATCH_TITLE_ROUTING=1` restores title-first Pass 1 for one release; the held-entry fields are additive; `register_cleanup` for watchers is per-suite and removable.

---

## D-074 — One Version, Stamped in the Mirror and the Project; `ai init` Upgrades; `ai clean` Removes What Earlier Versions Left

**Date**: 2026-09-17
**Task**: E-270, E-272, E-273 (operator instruction 2026-09-17: "we have old versions of ai-os running, ai init should update to the new version, ai clean should remove everything unneeded or removed for previous versions")
**Decision**: `package.json` is the only typed version; the installer writes `~/.ai-os/VERSION`; `ai init`/`ai sync` stamp `project.aios_version` + `provisioned_at` via `state-db`. `ai init` on an existing project is an idempotent upgrade: generated files refreshed, schema-bearing templates (`roles.json`, `providers.json`, `state.json` keys) MERGED, user content never written, `--check` dry run, summary printed. `ai clean` is a new command driven by a data registry (`src/config/legacy-artefacts.json`): dry run by default, `--apply` removes the `safe` class, `--all` the `prompt` class with confirmation, everything moved to a dated trash with `--restore`; processes (orphan watchers) are killed and listed; `not-ours` paths (`~/.gemini/`) and `settings.local.json` are never touched. The installer syncs `mcp/` and `hooks/` with `--delete`; agents get manifests; stale `mcp__*` allows are pruned. Blueprint: `.ai/blueprints/version-lifecycle.md`.

### Why needed
No version is recorded anywhere except as typed literals in three files; `ai init` only creates MISSING files, so a project provisioned under 3.0 never gains the `tester` role or loses a removed provider; the mirror keeps orphan servers (`~/.ai-os/mcp/intent-refiner-mcp` exists today); `settings.json` keeps allows for removed servers; agents are never pruned; and the D-069 legacy sweep prints `rm -r` hints. "Old versions running" is therefore three distinct things — a stale mirror, a stale project, and stale server processes — and only the last one is already detected (E-249).

### Alternatives considered
1. **`ai init --force` that overwrites everything** — rejected; it would destroy BRIEF/RULES/architect.md and the `do_migrate_state` history (memory: the lossy rebuild that corrupted the shared tree). Refresh generated, merge schema'd, never touch authored.
2. **Fold cleanup into `ai sync`** — rejected; sync runs on every session and must stay non-destructive; removal is a separate verb, dry-run by default (D-065: explicit and greppable).
3. **Hard-code the legacy list in `src/bin/ai`** — rejected; every future removal would need a code change and a test; a registry entry with a hash or a rule is data and is asserted by a test that every D-069 removal has one.
4. **Delete instead of trash** — rejected; `ai clean --all` may touch user-authored files (`prompt` class); a dated trash with a manifest makes every apply reversible for 30 days.
5. **Have `ai clean` restart stale MCP servers** — rejected; they are stdio children of live Claude Code sessions, and killing one breaks that session; report with pids, as E-249 does.

### Constraints driving this decision
- Never rebuild authored state from a lossy view (memory of the `do_migrate_state` corruption).
- A removal must be reversible and logged (D-065; `ai start --kill` consent pattern for non-interactive stdin).
- The installer and the project must agree on what "current" means before anything can say "behind": hence the stamps come first (E-271 before E-272).

### Impact
- Unlocks: E-270 (stamps + upgrade + doctor), E-272 (registry + `ai clean`), E-273 (installer `--delete`, agent manifests, allow pruning, run-dir reaping). Sequenced after E-271 and before E-256; E-263's release notes gain `ai clean` and the `VERSION` file.
- Risk if wrong: a `safe` registry entry with a wrong rule removes something needed — mitigated by trash + restore and by the loader refusing `safe` without a hash or rule.

### Rollback
`ai clean --restore <date>`; `AI_OS_CLEAN_DISABLE=1`; `AI_OS_INSTALL_NO_DELETE=1` for the installer; the pre-merge templates are kept as `<name>.pre-<version>.json` for one release; the stamps are informational.

---

## D-075 — Native-First: Retire What Claude Code Now Does Itself; Adopt Its Surface; Ship in v4.0.0

**Date**: 2026-09-28
**Task**: E-275..E-285 (operator instruction 2026-09-28: "write D-075 and plan the tasks, ship in v4.0.0"); audit in `plans/native-vs-aios-audit.md`
**Decision**: AI-OS keeps what the harness cannot do (enforced role sovereignty, ACID shared task state, git gates on stamps and CI, local CI isolation, cross-project telemetry → proposed skills, the two-pane bridge) and **deletes** the machinery whose only reason was a Claude Code gap that has since closed or an Antigravity limitation that D-069 removed: `mcp-router`, `context-invoker-mcp`, `orchestrator::run_preflight`, `code-execution-mcp`, `lsp-mcp`, `github-bridge-mcp`, `computer-use-mcp`, the third-party `server-memory` (if unused), the `ai-compact` skill and the six single-tool wrapper skills, and the rulefile MCP-fallback ladders. It **adopts** `.claude/rules/` path scoping, the unused skill/subagent frontmatter (`mcpServers`, `maxTurns`, `memory`, `context: fork`), the `PermissionDenied` hook event, `claude plugin eval` for skill behaviour, and lets the auto-mode classifier own the Engineer's destructive-command check while the Architect gate stays frozen (D-056). The SessionStart blob is brought under its 20k cap. All of it ships inside v4.0.0 (E-263). `token-budget-mcp` stays (E-259 depends on it).

### Why needed
D-069 removed the `agy`/`gemini` providers but kept the scaffolding built to work around them. An audit against the live Claude Code docs (2026-09-28) found ~2.5k LOC of MCP code (≈20% of the tree), 7 skills and two rulefile sections that duplicate a native feature: tool-schema deferral (`ToolSearch`) makes `mcp-router` redundant and it is the largest genuine ERROR source (20%, E-260); the Skill/Agent tools always exist under Claude, so `context-invoker` and the "fallback to MCP" ladders are dead paths; `execute_code` has been REJECTED 935/935 because no host has Docker (E-258); code intelligence plugins, native computer use and plain `gh` cover the other three. Meanwhile the context blob injected every session measures 25,812 chars against its own 20,000 cap, half of it `registry.json` prose no agent reads; the 50 skill descriptions load at every start; and no native ruling on "does the harness already do this" existed (the K-grep in the audit found none).

### Alternatives considered
1. **Keep everything and mark the fallbacks "optional"** — rejected; optional code still ships, is mirrored by `ai install`, loads its tool schemas, is instrumented, and appears in `ai doctor`. D-074 made removal cheap and reversible (`ai clean` + trash); use it.
2. **Replace the Architect write gate with the auto-mode classifier too** — rejected; the classifier is advisory and model-evaluated, the gate is deterministic, role-keyed and fail-closed, and D-056 froze it with `arch-write-cases.json` as the contract. Only the Engineer's Bash check moves, and only when the payload says `permission_mode: auto`.
3. **Fix E-258 (better Docker error) and E-260 (wrap activate_domain errors) as funded** — rejected; both polish a component that is being deleted. They are closed as SUPERSEDED with a summary pointing here, and E-263's dependency list is revised.
4. **Ship the retirements as v4.1** — rejected by the operator; v4.0.0 already carries a BREAKING list (providers, TestSprite, `ai provider`) and a second breaking release weeks later doubles the upgrade cost. `ai init` upgrade + `ai clean` (D-074) land in the same release.
5. **Replace `ai-watch` with `SendMessage` now** — rejected; the wake semantics (idle pane, after `/clear`, durability) are unverified. Spike first (E-284), decide after.
6. **Delete `server-memory` unconditionally** — rejected; a repo grep says zero references but telemetry is the truth (D-070). The task deletes only if both the grep and a 90-day `mcp__memory__*` SUCCESS count are zero.

### Constraints driving this decision
- Every removal gets a D-074 legacy-registry entry so `ai clean` removes the mirrors; nothing is deleted from a user's machine by `ai sync`.
- The removals land BEFORE E-256 (docs rewrite) so the README's MCP count and skill list are written once, correctly.
- Rule-scanning tests assert corpus size (DIGEST "fifth variety"): the grep-based acceptance criteria name the expected residue (`.ai/archive`, CHANGELOG) explicitly.
- Native features are used only where they are documented as generally available; experimental agent teams and the Workflow tool (user opt-in per run) are noted, not adopted.

### Impact
- Unlocks: E-275 (blob cap), E-276 (agy-era fallbacks), E-277 (`mcp-router`, supersedes E-260), E-278 (`code-execution` + `lsp`, supersedes E-258), E-279 (`github-bridge` + `computer-use` + `server-memory`), E-280 (Engineer gate → classifier, Tier 3), E-281 (`SendMessage` spike), E-282 (`.claude/rules/`), E-283 (skill prune), E-284 (native frontmatter + `PermissionDenied`), E-285 (`claude plugin eval`). E-256 now waits for E-276..E-279 and E-283; E-263 waits for E-280..E-282, E-284, E-285 instead of E-258/E-260 (those two are closed SUPERSEDED by the Engineer after its next install — the D-067 §3 build gate blocked the Architect's DONE).
- Risk if wrong: a retired server was load-bearing for a downstream project — mitigated by the telemetry usage check in E-280 and by `ai clean --restore`; the classifier misses a destructive Engineer command the old gate caught — mitigated by `autoMode.hard_deny` carrying the same denylist and `AI_OS_SAFE_EXEC_ENGINEER=strict`.

### Rollback
`ai clean --restore <date>` returns the mirrors; `git revert` per task (each is one PR); `AI_OS_SAFE_EXEC_ENGINEER=strict` restores the pre-E-283 Bash gate; `AI_OS_DISABLE_CACHE=1` still bypasses the blob; the pre-D-075 blueprints stay in `.ai/archive/`.

---

## D-076 — The Legacy-Mention Grep Takes a Named, Counted Allowlist; There Is No By-Name Skill Partition

**Date**: 2026-09-29
**Task**: E-256, E-263 (Engineer → Architect handoff 2026-09-29, commit `3923540`)
**Decision**: (1) The v4 acceptance grep `gemini|\bagy\b|antigravity|testsprite` permits, besides CHANGELOG history and project memory (`.ai/**`, `plans/**`), only the files named in `tests/fixtures/legacy-mention-allowlist.json`, each with a reason and an exact hit count, and a test asserts the grep's hit set EQUALS that list. (2) Skills are not partitioned by role at provisioning; the `registry.json` `roles._comment` and blueprint text claiming a by-name partition in `role-manifest.mjs` are wrong and are corrected, no partition is built.

### Why needed
The grep in `claude-native-consolidation.md` §Component 4 was written on 2026-09-11. D-074 (2026-09-17) then required a legacy registry, `ai clean`, the `ai init` upgrade and `ai sync` pruning — code that must NAME `.gemini/`, `GEMINI.md`, `Bash(gemini *)` and the `agy` binding in order to remove them, and tests that must name them to prove the removal. The two rulings contradict each other; verified on `3923540`, the grep hits exactly such files (`src/config/legacy-artefacts.json`, `src/shared/ai-clean.mjs`, `src/bin/ai` L1033-1034 + L1368, `install-ai-os.sh` L258, six test files). E-263's wording ("repo-wide … only CHANGELOG and `.ai/archive/**`") was never satisfiable either: `.ai/DECISIONS.md`, `LOG.md`, `COMM.md` and the v4 blueprint itself name the vendors. Separately, the Architect's own blueprint asserted a role→skill partition "by NAME" that `role-manifest.mjs` never implemented (it unions directories), and E-254 copied the claim into `registry.json`.

### Alternatives considered
1. **Category exemption as proposed ("legacy-removal code + its tests")** — rejected as worded; a category is judged by the reader, so the next vendor string in `src/bin/ai` (5k lines) passes by being near removal code. D-065: exemptions are by name.
2. **Hide the strings (split literals, as `headless_tester_test.sh` does with `'test''sprite'`)** — rejected; it makes the grep pass by making the mention ungreppable, the opposite of D-065. The split is reverted; the file goes on the allowlist.
3. **Drop the grep acceptance** — rejected; it is the only check that a vendor name does not creep back into help text, banners or docs.
4. **File-level allowlist without counts** — rejected for the two large files; a pinned count per file makes any new mention an explicit allowlist edit in the diff.
5. **Build the by-name skill partition** — rejected; with one provider both panes read the SAME `.claude/skills/`, so a provisioning partition cannot separate them. Role separation is enforced where it can be: the role token, the Architect write gate (D-056), and distinct skill names with collision a hard sync error (E-217).
6. **Chosen: named + counted allowlist asserted for equality; correct the comment and the blueprint.**

### Constraints driving this decision
- D-065 (explicit, greppable, by-name exemptions); D-067 §5 (a scan asserts how much it scanned — the test uses `corpus_or_fail` over the acceptance roots).
- Equality, not subset: an allowlisted file that stops mentioning a vendor must leave the list, or the list rots into a standing permission.
- Allowlist entries are limited to two kinds: `removal` (the D-074 registry and its consumers) and `absence-test` (tests of that removal or of absence). User-facing text (help, banners, README, CONTRIBUTING, rulefiles, templates, contracts) can never be listed.

### Impact
- Unlocks: E-256 (closes once the allowlist + test land on its branch and `ai ci run` is green), E-263 (acceptance reads: CHANGELOG history, `.ai/**`, `plans/**` and the allowlist).
- Blueprint `claude-native-consolidation.md` amended: §Component 1 (no partition), §Component 4 (allowlist, MCP count 16 custom + 2 third-party after D-075), §Component 5.
- Risk if wrong: the allowlist grows by habit — mitigated by the two permitted kinds and the count pin. A future need to give the roles different skill sets would require per-role workspaces, which is a new decision.

### Rollback
Delete the allowlist test and fixture (one commit); the grep reverts to a manual check. The comment correction has no runtime effect.

---

## D-077 — Task Velocity Is Read From the Transcript by a Hook; Self-Reported Usage Is Not a Source

**Date**: 2026-09-29
**Task**: E-259 (Engineer → Architect handoff 2026-09-29 14:18 UTC)
**Decision**: `task_velocity` rows are written by `hooks/post-tool-use.sh` on a successful `update_task_status(DONE)`, from the `message.usage` fields of the session transcript whose path the hook payload carries; the E-155 path that reads `usage.sqlite` is deleted and a zero row is never written.

### Why needed
D-070 §3 / E-259 told the Engineer to fill the counters "from the token-budget session record" and to reject zero `report_performance` payloads. Both premises are false, verified in the tree: `usage.sqlite` is only written by `report_cost`, which no skill, agent or hook calls (file last modified 2026-04-03), and `report_performance` is the SEO cluster-page metrics tool (`CP-N` ids). The E-155 wiring exists and works — it faithfully aggregates an empty table, which is why all 1,729 rows are 0/0.

### Alternatives considered
1. **Make the agents call `report_cost`** — rejected; the model does not know its own token usage, so it would report guesses, and a metric that depends on the model remembering to report is the failure we already have.
2. **Read the transcript inside `task-synchronizer-mcp` at DONE** — rejected; the server is not given the transcript path and would have to guess it from the session id and the project slug. The hook payload carries `transcript_path` authoritatively.
3. **Keep writing a 0/0 row when unmeasured** — rejected; it is indistinguishable from a measured zero and is what made the table useless. No row = unmeasured.
4. **A `Stop`-hook running tally per session** — rejected; needs a cursor file and a task↔turn mapping. The previous DONE tool_use inside the transcript is already the cursor.
5. **Count cache reads in `tokens_consumed`** — rejected; every call re-reads the whole context, so the sum measures conversation length squared, not work. Stored in its own column.
6. **Chosen: PostToolUse branch + stateless transcript reader.**

### Constraints driving this decision
- D-070: telemetry is the truth only if it is measured, isolated (E-257 seam) and named consistently.
- The transcript is sensitive: numeric usage fields and the task tool's id/status only; path confined to the Claude `projects/` tree; privacy asserted by a planted-marker test.
- Fail-open and cheap: a telemetry error never blocks a DONE; only the DONE branch does work.

### Impact
- Unlocks: E-259 (re-scoped; spec in `meta-cognition.md §Task Velocity from the Transcript`). E-262 and E-263 unaffected.
- Known undercounts, accepted: subagent transcripts in separate files; tasks spanning `/clear` or several sessions.
- Open, NOT decided here: `token-budget-mcp` has no caller for `report_cost`, so its budget warnings never fire. D-075 kept it on the assumption it was live. Review after v4.0.0 (wire it to the same reader, or retire it).
- Also recorded: the E-261 blueprint misattributed the dotted tool names to the hook; they came from the retired `mcp-router`. Blueprint corrected; E-261's shipped behaviour is ratified.
- Risk if wrong: the transcript format is not a public contract and may change — mitigated by fail-open (rows stop, nothing breaks) and fixture tests that pin the fields read.

### Rollback
`AI_OS_TASK_USAGE=0`; or revert the PR to restore the E-155 path. Added columns are nullable.

---

## D-078 — E-259/E-264 As-Built Ratified; Hooks Pin Their Interpreters; the Secret Rule Matches Values, Not Keywords

**Date**: 2026-09-29
**Task**: E-259, E-264 (ratified); E-286, E-287 (funded)
**Decision**: (1) The three E-259 divergences and the three E-264 divergences are ratified and the blueprint amended. (2) Hooks resolve `node`/`python3`/`nice` from installer-recorded absolute paths and replace the inherited `PATH` (E-286). (3) `SECRET_IN_COMMAND` requires a credential-shaped value in an assignment or flag form (E-287).

### Why needed
- D-077 specified "window up to the current DONE, read at hook time". On the first live DONE no row was written: Claude Code appends the assistant message holding a `tool_use` after the tool's PostToolUse hooks. The spec described an ordering nobody had observed.
- critic_security found that every hook resolves its interpreter through `PATH`, which a project's settings `env` can set — the T-LOCATOR-001 outcome (gate runs the visited repo's program) by another route.
- The secret rule blocked three harmless commands in one day and one block lost a handoff entry, so the Architect ruled D-077 without the Engineer's proposal in front of it.

### Alternatives considered
1. **E-259: move the measurement to the `Stop` hook, when the transcript is complete** — rejected; Stop fires per turn, not per task, and needs the task↔turn mapping D-077 already rejected. A bounded retry in a detached process costs the session nothing.
2. **E-259: end the window at end-of-file when the line is late** — rejected; a late read would absorb the next task's first messages.
3. **Hook PATH: accept the risk, since a project settings file can also define hooks** — rejected; T-LOCATOR-001 already treats the settings `env` as an attacker channel for the gates, and that ruling was paid for twice. Accepting the same channel one level down contradicts it.
4. **Hook PATH: an opt-out variable for rollback** — rejected; "a fix for an environment-trust bug must not introduce a new environment variable".
5. **Secret rule: add the offending words to an exception list** — rejected; the defect is that the rule tests the keyword instead of the value. An exception list grows forever.
6. **Secret rule: leave it, the Edit tool is a workaround** — rejected; a gate that blocks prose teaches its users to route around it, and it has now cost real information.

### Constraints driving this decision
- D-056: the Architect write gate is frozen — E-287 touches only `SECRET_IN_COMMAND`, and `arch-write-cases.json` stays byte-identical.
- D-065: the secret cases become a named fixture contract with the over-block ratio printed.
- E-280 also edits `hooks/pre-tool-use.sh`; E-286 runs after it to avoid two Tier 3 changes in one file at once.

### Ratified as built
- E-259: bounded retry for the closing line; stdin JSON instead of argv; the one extra field (previous DONE's `tool_result`, reduced to a boolean).
- E-264: `LAUNCH_VARS` = `AI_OS_PANE_ROLE`, `AI_OS_CALLER_ROLE`, `AIOS_WORKSPACE` (`AI_OS_PROJECT` and `AI_OS_HOME` correctly excluded); the `agent.json` rebuild dropped because the file no longer exists; the fourth per-call strip retired.

### Impact
- Unlocks: E-286, E-287. Neither is chained to E-263 (DAG depth), but E-286 closes a gate-bypass class and SHOULD land before the v4.0.0 tag.
- Blueprints amended: `meta-cognition.md §Task Velocity from the Transcript`; `sovereignty-hardening.md` gains §Hook Toolchain Pinning and §Secret Rule Precision. `THREAT_MODEL.md` gains T-HOOKENV-001.
- Risk if wrong: a Node upgrade (nvm/brew) leaves a recorded path dead and a fail-closed gate blocks until re-install — mitigated by the fixed fallback PATH, the `[TOOLCHAIN_STALE]` message and the doctor line. A narrowed secret rule misses a low-entropy password typed after a flag — accepted; the known-prefix rule now catches keyless credentials the old rule missed.

### Rollback
Revert E-286 / E-287 individually (one PR each). The blueprint amendments describe shipped behaviour.

---

---

## D-079 — Name every Triad session at launch so the remote app can tell the roles apart

**Date**: 2026-09-30
**Task**: E-288
**Decision**: `ai pane <role>` passes `--name "<project basename> · <Role>"` to `claude` (e.g. `ai-os-v2 · Architect`, `ai-os-v2 · Engineer`); the resolver injects the flag when a project's `.ai/providers.json` predates the template change.

### Why needed
Claude Code's remote surfaces (claude.ai/code, the mobile app, the session picker) list sessions by their display name. The Triad launches two sessions in the same project with no name, so both appear as auto-generated titles and the operator cannot tell which pane is the Architect and which is the Engineer. E-269's tmux pane title is local-only: the docs say nothing about terminal or tmux titles reaching the remote app, and the observed behaviour agrees.

Verified on Claude Code 2.1.286: `-n, --name <name>` "Set a display name for this session (picker, and terminal title)"; the Remote Control title precedence is `--name`/`--remote-control` first, then `/rename`, then history, then the auto-generated `<host>-<words>` name. Docs: code.claude.com/docs/en/sessions.md, remote-control.md, hooks.md.

### Alternatives considered
1. **SessionStart hook emits `hookSpecificOutput.sessionTitle`** — rejected as the primary mechanism. Hooks are fail-open and a project without the hook installed (or with it disabled) would silently lose the name; the launch flag is precedence 1 and lives in the resolver seam that `pane_binding_test.sh` already pins. May be added later for `resume`/`clear` re-titling if a renamed session loses its name.
2. **Ask the operator to `/rename` after each launch** — rejected: a manual step on every `ai start`, and the loop is meant to run unattended.
3. **`--remote-control <name>` at launch** — rejected as the mechanism: it forces Remote Control on for every pane. The name flag is orthogonal; an opt-in `ai start --remote` that adds `--remote-control` is a separate follow-up if wanted.
4. **`--name` in the launch template plus resolver injection for stale project files (chosen)** — the template stays the visible contract; the E-242 precedent (anchor in the resolver, not only the template) means downstream projects whose `.ai/providers.json` predates this change get the name without hand edits.

### Constraints driving this decision
- The name must include the PROJECT: the remote app lists sessions across all projects (the "phantom E-292..E-296" incident was another project's sessions), so `Architect` alone would be ambiguous.
- Operator arguments after `--` must still win; `ai pane` appends `"$@"` last.
- No new environment variable and no opt-out (D-078 style); the name is derived, never configured.
- `print_mode` (headless Tester, advisor bridge) is untouched: those runs are not interactive sessions and get no title.

### Impact
- Unlocks: E-288.
- Risk if wrong: if Claude Code ever treats `--name` as a resume KEY that must be unique, two projects both launching an Architect would still differ by basename; two clones with the same basename would collide, which is the same limitation `ai start`'s window naming already documents.

### Rollback
Remove `--name {session_name}` from the launch template and the injection branch in `resolve-launch.mjs`; sessions fall back to auto-generated titles. No state or schema is involved.

---

---

## D-080 — E-280 cancelled (safe-exec stays in auto mode); E-287 as-built ratified; hook load errors fail closed; research bypass per segment

**Date**: 2026-10-01
**Task**: E-280 (cancelled), E-287 (ratified), E-289 (new), E-286 (unchanged)
**Decision**: Four rulings on the Engineer's 2026-10-01 handoff (`.ai/COMM.md`).

### Ruling 1 — E-280 is CANCELLED; safe-exec runs in every permission mode
The Claude Code reference (code.claude.com/docs/en/auto-mode-config.md, "Where the classifier reads configuration") lists exactly three scopes for `autoMode`: `~/.claude/settings.json`, managed settings, and the `--settings` flag as **inline JSON**. It states the classifier does not read `autoMode` from `.claude/settings.json` or `.claude/settings.local.json`, precisely so a checked-in repo cannot inject rules. `ai pane` passes `.claude/settings.<role>.json` as a project FILE. Whether that file's `autoMode` block reaches the classifier is unverifiable from inside a session (the probe `claude auto-mode config --settings …` was itself denied as an Auto-Mode Bypass), and even a loaded block cannot be proven APPLIED by any test we own: the blueprint's "denylist equal on both paths" assertion would compare two lists while proving nothing about the gate that matters.

The same page says that for a boundary that inspects the full command text one should add a PreToolUse hook. That is what safe-exec is. Removing it in auto mode would trade a deterministic, fixture-tested gate for a prose classifier whose configuration we cannot observe. The classifier stays an ADDITIVE second gate; safe-exec runs unchanged in all six modes for both roles. No `AI_OS_SAFE_EXEC_ENGINEER` variable is introduced. `native-first.md` Component 6 is struck.

Alternatives: (a) pass the `autoMode` block as inline `--settings` JSON and skip the gate only when the pane proves it loaded — rejected: "proves it loaded" has no observable, and a plain `claude` launch without the overlay would still skip the gate with no denylist at all. (b) keep safe-exec (chosen, the Engineer's recommendation).

### Ruling 2 — E-287 as-built is RATIFIED; §Secret Rule Precision is amended to match
- **Password-key tier**: `pass|passwd|password|pwd` in assignment form blocks at ≥ 8 chars and ≥ 2 character classes. The blueprint contradicted itself (its ≥ 16 / 3-class shape let the historical true positive `export password=supersecret123` through while its contract kept every historical TP as BLOCK); the contract wins. `password=supersecret` (one class) and `--password=changeme` pass by design.
- **Widenings** accepted: `KEY: value` colon form; `Authorization: token|Basic`; a ≥ 20-char hex/base64 tier (keyword required, ≥ 1 digit); prefixes ASIA, npm_, glpat-, sk_live_/rk_live_, hf_, gh[pousr]_; URL userinfo and `curl -u`; input over 256 KB blocks unscanned (fail closed).
- **Residuals accepted as written**: `mysql -pPASS`; low-entropy secrets under non-password keys (`SECRET=hunter2hunter2`); keyword + space + value with no `=` or flag; secrets read from files. The rule buys precision (over-block 0/26, miss 0/25 on the contract) and these are the price. Secrets entering a COMMIT are additionally covered by the auto-mode classifier's content check.
- **Record-keeping**: the three 2026-09-29 blocks exist only as reconstructions. From now on every overturned block goes into `tests/fixtures/secret-cases.json` verbatim, in the same handoff that reports it; the fixture is the record.

### Ruling 3 — the hook's Bash branch fails CLOSED on an analyzer load error (E-289)
`hooks/pre-tool-use.sh` blocks Bash only on exit 2; an `index.js` that fails to LOAD (exit 1, e.g. a mirror missing a new sibling such as `secret-rule.mjs`) allows every command, while the Write/Edit branch already blocks on any non-zero. Rule: when the analyzer is located but exits with anything other than 0 or 2, block with `[SAFE_EXEC_UNAVAILABLE] safe-exec exited N: run bash install-ai-os.sh`. Two escape hatches so a broken mirror cannot lock the Engineer out of its own repair: the literal command `bash install-ai-os.sh` (run from the project root, no other arguments) passes through the unavailable branch, and `AI_OS_SAFE_EXEC_GATE=0` remains the documented rollback. The catastrophic backstop keeps covering the analyzer-not-located case until E-286's toolchain pinning lands. Registered as **E-289**, dependent on E-286 (same file), not folded into E-286: that task is already at the size limit and its description is locked in state.

### Ruling 4 — the research bypass applies per command SEGMENT (E-289)
`isResearchCmd` reads the first word only, so `grep x f && export TOKEN=<real>` skips the secret scan. Rule: the bypass applies only when EVERY segment of the command is a research command, splitting on `&&`, `||`, `;`, `|`, newline, and the bodies of `$(…)` and backticks; one non-research segment scans the whole command. Cases go into `secret-cases.json` (the example above BLOCK; `grep -r token src | head` ALLOW). Same task, E-289.

### Constraints driving this decision
- A gate that cannot be observed cannot be tested; D-060..D-065 ("make the harness tell the truth") forbids shipping one.
- D-056 is untouched: `arch-write-cases.json` stays byte-identical through E-286 and E-289.
- No new environment variables, no opt-outs (D-078 style).

### Impact
- Unlocks: E-289 (after E-286). Queue: E-282 (in progress) → E-286 → E-289 → E-281 (operator-assisted) → E-284 → E-285 → E-262 → E-263.
- Risk if wrong: a fail-closed Bash branch on a broken mirror costs one repair command; the two hatches bound it.

### Rollback
Reinstate Component 6 as a new task if Claude Code documents that a `--settings` FILE feeds the classifier and exposes an observable for it. E-289 reverts per PR.

---

### Ruling 5 (D-080 addendum, same day) — E-282: the ARCHITECT.md 25% target is dropped
The Engineer's question (COMM.md, "E-282 acceptance for ARCHITECT.md") is correct: ARCHITECT.md has no path-scoped content, so its 25% byte target could only be met by moving role-wide text into unconditional rule files that load every session anyway — the bytes drop, the context cost does not. The metric was a proxy for context cost; the proxy is retired where it stops measuring it.

Amended acceptance for E-282: ENGINEER.md at least 25% shorter than at E-275 (achievable: `## Bookkeeping and Triage` is path-scoped — stash/cherry-pick → `.ai/**`, CI triage → `tests/**`); ARCHITECT.md contains no path-scoped content and is not larger than at E-275. Two cuts to ARCHITECT.md are PERMITTED, not required, because they are redundancy rather than relocation: the self-referential "Project-Scoped Rules" line, and the "Why this exists" paragraph under Role Resolution, which duplicates ENGINEER.md's copy (keep one sentence pointing at it). No other ARCHITECT.md prose is to be cut in E-282; role-wide rewrites are a separate Architect task if ever wanted. Everything else in E-282 stands as registered.

---

---

## D-081 — Hooks run under privileged bash; the gate's env opt-outs are replaced by an operator-owned override file

**Date**: 2026-10-01
**Task**: E-286 (scope clarified), E-290 (new), E-291 (new)
**Decision**: Rulings on the five items in the Engineer's E-286 threat-model question (`.ai/COMM.md`, 2026-10-01).

### Why needed
E-286 pins WHICH interpreters the hooks run, but the security_engineer probes proved four channels that act before or around the pin: `BASH_ENV` runs before line 1; exported functions (`BASH_FUNC_node%%`) shadow `command -v` and can shadow `unset`/`builtin` themselves; `SHELLOPTS=xtrace` with a `PS4='$(…)'` executes code and traces values into the stderr the model reads; and the bare `bash` in every generated hook command line and git stub resolves through the visited project's `PATH`. All four stop under `/bin/bash -p`. Separately, `AI_OS_SAFE_EXEC_GATE=0` and `AI_OS_ROLE_TOKEN=0` are environment opt-outs, and a project's checked-in settings `env` can set them — the T-LOCATOR-001 channel, which D-080 ruling 3 had just enshrined as E-289's rollback.

### Ruling 1 (P0) — every hook command line and git stub runs `/bin/bash -p` → E-290
Generated hook command lines become `/bin/bash -p <hook path>`; git stubs become `#!/bin/bash -p` with `exec /bin/bash -p "$CANONICAL"`. The installer verifies that `/bin/bash` exists, is executable and accepts `-p`; if not, it REFUSES to install the hooks with a named error — there is no PATH fallback for the interpreter of a gate. The **`HOME` channel** is part of this ruling: the command lines today read `bash $HOME/.ai-os/hooks/…`, and if a project's settings `env` can redirect `HOME`, a planted hook runs with no pin involved. The Engineer MEASURES it. If it reaches the command line, the line carries the install-time absolute path and `.claude/settings.json` leaves git tracking for the same reason `.gemini/settings.json` already did ("machine-specific absolute paths", `.gitignore` line 11), regenerated by `ai sync` and checked by `ai doctor`; if it does not, `$HOME` stays and the measurement is recorded in the threat model. New task E-290 (Tier 3, after E-286), not folded into E-289: different file family (`src/bin/ai` settings/stub writers, templates, installer).

### Ruling 2 (P0) — the env opt-outs are REMOVED; an operator-owned override file replaces them → E-291
`AI_OS_SAFE_EXEC_GATE` and `AI_OS_ROLE_TOKEN` disappear from the hook and from `safe-exec` (the latter also disabled the HMAC role layer — a role-spoof channel of the same class). Replacement: `ai gate off [--minutes N] [--reason …]` (default 15, hard max 60) writes `~/.ai-os/gate-override.json` (`until`, `reason`, mode 0600); `ai gate on` removes it; `ai gate status` prints it. The hook honours the file only when it is owned by the current uid, not group/other-writable, unexpired and within the max window, and prints `[GATE_OVERRIDE] safe-exec bypassed until <until> (<reason>) — ai gate on` on stderr for every call it lets through, so a bypass is never silent. `ai doctor` reports an active override. D-080 ruling 3's second escape hatch is amended to this file; the literal repair command stays. The seven test sites that set the env opt-outs switch to the file (fixtures already own `HOME`). E-291 (Tier 3) follows E-289, which edits the same hook lines and messages.

### Ruling 3 (P1) — a missing `python3` is a missing toolchain — in scope of E-286
The pre-tool-use gate parses its payload with `python3 -I`; without it there is no verdict, and no verdict is a block, exactly as for `node`: `[TOOLCHAIN_STALE] python3 missing — run: bash install-ai-os.sh`. Blueprint Component 3 amended; no new task.

### Ruling 4 (P1) — the repair command is exempt under `[TOOLCHAIN_STALE]` — in scope of E-286
The literal `bash install-ai-os.sh`, run from the project root with no other arguments, passes the stale-toolchain branch exactly as it passes E-289's unavailable branch. ONE shared helper decides "is this the repair command" so the two exemptions cannot drift; E-289 adopts it. Nothing else is exempt.

### Ruling 5 (record) — a decoy `git` on the Bash tool's PATH skips the git hooks
Recorded as a residual in the threat model (E-290 writes the entry). The git hooks are a convenience gate; the authoritative gates are the PreToolUse hook and `ai ci run`, which E-290's `/bin/bash -p` lines protect. Not funded.

### Alternatives considered
- Keep `$HOME` and have the hook self-verify its location — rejected: a redirected `HOME` runs the decoy, which never reaches our code.
- Replace the env opt-out with a flag in `~/.claude/settings.json` — rejected: Claude Code semantics for a user-level key are outside our control; a file we own under `~/.ai-os` is checkable for owner and mode, like `toolchain.sh`.
- Keep the env opt-out as an accepted residual — rejected: it is the single-variable undo of everything E-286, E-289 and E-290 build.

### Constraints driving this decision
- A gate's interpreter is chosen by the installer, never by the visited project (D-078 principle, extended from "which node" to "which bash and under which shell options").
- No new environment variables, no env opt-outs; an override must be operator-owned, time-boxed and loud.
- `arch-write-cases.json` byte-identical through E-286, E-289, E-290, E-291.

### Impact
- Unlocks: E-290 (after E-286), E-291 (after E-289). Queue: E-282 → E-286 → E-289 → E-290 ∥ E-291 → E-281 → E-284 → E-285 → E-262 → E-263.
- Risk if wrong: a host without `/bin/bash` loses the hooks entirely until the installer is taught a verified alternative; the installer says so loudly rather than falling back.

### Rollback
E-290 and E-291 revert as single PRs; the env opt-outs return with E-291's revert. E-286's two in-scope amendments revert with E-286.

---

---

## D-082 — The research bypass is deleted; a gate that aborts blocks; the repair predicate lives inline; E-286 as-built ratified

**Date**: 2026-10-01
**Task**: E-289 (scope amended), E-292 (new), P-## (Architect follow-up), E-286 (ratified)
**Decision**: Rulings on the Engineer's 2026-10-01 handoff after E-282 + E-286 (PR #89).

### Ruling 1 — E-289 part (b): `isResearchCmd` is DELETED from `SECRET_IN_COMMAND` (D-080 ruling 4 amended)
The bypass existed to spare prose in research commands when the rule was keyword-based. Since E-287 the rule is value-shaped: `grep -r token src` no longer needs sparing, and the contract measures over-block 0/26, miss 0/25 with the bypass removed — it protects no case. A per-segment splitter was exploited by six payload classes in review (single `&`, process substitution, function/subshell parens, `find -exec`, `rg --pre`/`git --upload-pack`, redirection/heredoc/here-string), each needing a disqualifier of its own; a gate that needs six disqualifiers to approximate "no bypass" should have no bypass. The three D-080 fixture cases stay; two are added: `grep -rn 'ghp_' src` ALLOW (a short prefix is a search term) and `grep -r ghp_<real-shaped ≥ 12> src` BLOCK — typing a credential-shaped literal into a command line is exposure whatever the verb (transcript, hook stderr, telemetry); the block message says to search by prefix or from a file.

### Ruling 2 — a fail-closed gate that aborts BLOCKS; the analyzer gets a watchdog → E-292
On bash 3.2 an unbound variable under `set -u` exits 1 and a syntax error exits 258; Claude Code treats any non-2 exit as non-blocking, so a bug inside the gate allows the call (observed live in E-286). The hook's stated policy "an aborted hook is a broken session" is REVERSED for the fail-closed gates (`pre-tool-use`, `pre-commit`, `pre-push`): an aborted GATE is a blocked call. An EXIT trap maps any unexpected non-zero to 2 with `[GATE_INTERNAL_ERROR] <hook> aborted (rc N near line L) — run: ai doctor`. Fail-open hooks (`session-start`, `stop`, `post-tool-*`) keep exiting 0 on their own bug but record the abort through the incident log so it is visible, never silent. The analyzer gets an internal wall-clock watchdog (10 s, exit code 4 = TIMEOUT, which E-289 (a) already maps to `[SAFE_EXEC_UNAVAILABLE]`), and the generated hook entries carry an explicit `timeout` well above it, so Claude Code's own hook timeout is never the first to fire. SIGKILL and an external timeout remain uncatchable: accepted residual, recorded. Lockout analysis: a bug that fires on every call blocks every Bash call including the in-session repair, but the operator's escape (`AI_OS_SAFE_EXEC_GATE=0` today, `ai gate off` after E-291) is run from the operator's own terminal, never through the gated tool, so no lockout exists. E-292 is Tier 3 after E-291 (same hook, same messages).

### Ruling 3 — the repair predicate is INLINE in `pre-tool-use.sh` (E-289 scope amendment)
A hatch that depends on the mirror is not a hatch: when the pin is unreachable the fallback stub answers "not the repair command". The predicate is three lines (`bash install-ai-os.sh`, no other arguments, cwd is the project root); it lives inline in the hook and nowhere else — the shared `ai_os_is_repair_cmd` is removed so there is one copy, and the `[TOOLCHAIN_STALE]` branch calls the inline one. Folded into E-289 (a), which the Engineer is implementing now.

### Ruling 4 — E-286 as-built RATIFIED (five divergences)
1. Logic/data split (`src/shared/toolchain-pin.sh` shipped, `toolchain.sh` recorded) with the data file PARSED against a strict pattern, never sourced — stricter than the blueprint's "source"; adopted. 2. `node`/`python3` as shell functions over the recorded absolute paths — adopted. 3. Global `ai doctor` line — adopted. 4. Prologue drops inherited functions and the NODE_*/PYTHON*/DYLD_*/LD_*/BASH_ENV/ENV/CDPATH/GLOBIGNORE/AI_OS_TC_* set, best-effort until E-290 — adopted. 5. `tests/lib/toolchain-fixture.sh` replaces the `PATH=stub:$PATH` idiom, which was the attack channel — adopted; the old idiom is banned in new tests.

### Ruling 5 — duplicated rule text in Architect-owned blueprints → Architect P-task
E-282 moved text into `.claude/rules/` that still lives in `test-harness-isolation.md` and `engineering-standards.md`. One copy: the blueprints keep the rationale and point at the rule file; the rule file holds the rule. Registered as an Architect task.

### Alternatives considered
- Splitter with every P0 disqualifier — rejected (ruling 1): six disqualifiers today, a seventh tomorrow; the contract shows nothing is lost by deletion.
- Keep "aborted hook = broken session" — rejected: on a gate it is "aborted hook = open gate".
- Keep the repair predicate shared and ship a fallback copy — rejected: two copies drift; the only consumer that needs it when the mirror is broken is the hook itself.

### Impact
- Unlocks: E-292 (after E-291). Queue: E-289 → E-290 ∥ E-291 → E-292 → E-281 → E-284 → E-285 → E-262 → E-263.
- Risk if wrong: a `grep` for a real leaked token typed verbatim is blocked; the message tells the Engineer how to search instead.

### Rollback
E-292 reverts as one PR (the trap and watchdog are additive); reinstating a bypass would be a new D-ruling with a contract case that needs it.

---

## D-083 — Hooks in exec form with absolute paths; the gate is tamper-resistant against a same-uid agent, with a classifier backstop; role minted from a launch record, never from env

**Date**: 2026-10-01
**Task**: E-290 and E-291 (scope amended), E-293 (new), E-294 (new), E-289 (ratified)
**Decision**: Nine rulings on the Engineer's 2026-10-01 E-290/E-291 threat-model entry (`.ai/COMM.md`). Verified against code.claude.com/docs/en/hooks.md: exec form spawns `command` directly with `args`, "there is no shell"; a timed-out PreToolUse hook does NOT block; exit codes other than 0/2 do NOT block; stderr on exit 0 goes to the debug log only; `systemMessage` is shown to the user.

### E-290
**1. Exec form — adopted.** `/bin/bash -p` on a shell-form line runs AFTER `sh -c` has already honoured `SHELLOPTS`/`PS4` (probed). Every generated hook entry becomes `{"type":"command","command":"/bin/bash","args":["-p","<absolute hook path>"],"timeout":30}`. No shell, no tokenisation, no expansion.
**2. HOME — closed by construction.** `args` carries the install-time ABSOLUTE path; `$HOME` disappears from the hook lines. Consequence accepted: `.claude/settings.json` leaves git tracking and is gitignored in every AI-OS project (the `.gemini/settings.json` precedent, via the E-233 generated-artefact mechanism); `ai sync` regenerates it; `ai doctor` reports absent or stale; `ai ci run` and every test generate it in the fixture rather than reading the repo copy; the role overlays stay tracked (no paths). The `env.HOME` measurement is still recorded in the threat model.
**3. Old-form entries removed — in scope.** The settings writer removes every AI-OS-owned entry for the five hooks in any form (command or args resolving to one of the hook basenames) before writing the exec-form entry; user-authored entries are untouched; idempotent.
**4. Git stubs — in scope.** `exec /bin/bash -p` and the chained `/bin/bash -p "$USER_HOOK"`; the prologue also unsets `POSIXLY_CORRECT` and `BASH_COMPAT` (`-p` does not clear them, and posix mode on 3.2 turns process substitution into a fail-open syntax error until E-292); `ai doctor` reports a stale hook form or stub.

### E-291
**5. Agent self-disable — the ceiling is accepted and named.** A same-uid agent can reach anything the operator can reach; no TTY or owner check distinguishes them. The gate is TAMPER-RESISTANT, not tamper-proof, and the blueprint says so. Funded mitigations: (i) analyzer rule `GATE_SELF_DISABLE`, every role: `ai gate`, `gate-override`, and any shell write under `~/.ai-os/` BLOCK (string-splitting residual recorded); (ii) ruling 6; (iii) **E-293 — classifier backstop**: `ai install` OFFERS (y/N, never silent) to add a `hard_deny` entry to the operator's `~/.claude/settings.json` (`"$defaults"` preserved) covering `ai gate off`, writes under `~/.ai-os/` and edits of `~/.claude/settings.json`; the classifier's configuration is the one layer the agent cannot reach from the project (D-080), so the two gates are independently configured; (iv) operator presence (Keychain/Touch ID) is the next rung, recorded, not funded. Block messages never instruct the model to run `ai gate off`; the Engineer's wording ("Operator escape — in YOUR terminal, not through the agent") is adopted.
**6. `~/.ai-os/**` is protected for every role.** The Write/Edit branch blocks both roles there; shell writes there are blocked by (i). The only writer paths are the inline repair predicate, widened to a literal allowlist of our own commands: `bash install-ai-os.sh`, `ai install`, `ai sync` (documented flags only), `ai doctor`. Nothing else.
**7. Loud means user-visible.** On every bypassed call the hook exits 0 with JSON stdout carrying `systemMessage: "[GATE_OVERRIDE] safe-exec bypassed until <until> (<reason>) — operator: ai gate on"`; one telemetry row (`source=hook`, `status=BYPASS`); the session-start hook injects an `[GATE_OVERRIDE active until …]` line into `additionalContext`; `ai doctor` reports it. Stderr alone is invisible on exit 0 and is not loudness.
**8. The catastrophic backstop ALWAYS applies.** The override lifts the policy gate only; recursive root deletion, fork bombs, `mkfs`, `dd` to a device and a download piped into a shell block under an active override. Old S06 is reversed and a fixture asserts it.
**9. Role spoofing → E-294.** The mint reads `AI_OS_PANE_ROLE` and the gate falls back to `AI_OS_CALLER_ROLE`; both are settable by a project's settings `env`, so a project can hand the Architect persona an Engineer token and write source. Design: `ai pane` writes a launch record `~/.ai-os/run/launch/<pid>.json` (`role`, `project`, `started`; the `exec`'d claude keeps `ai pane`'s pid) before exec; the session-start mint walks the PPID chain to that pid and reads the record (O_NOFOLLOW/fstat as in E-291), never env; no record → `engineer` (the documented plain-launch default) with the token marked `launch: unverified`; the `--check`/`--check-path` env fallback is REMOVED: no valid token → the UNION of both roles' write blocks with `[ROLE_UNVERIFIED] run: ai pane <role>`. `AI_OS_PANE_ROLE`/`AI_OS_CALLER_ROLE` remain advisory for prompts and handoff, never for gating. Tier 3, after E-290 and E-291.

### E-289 divergence ratified
rc 0 with no `Verdict:` line is "no verdict" and blocks (a pre-E-125 mirror starts its stdio server and exits 0).

### Over-block recorded while writing this entry
The gate blocked two heredoc appends to `.ai/` files with `[CURL_PIPE_SHELL]` because the PROSE named the catastrophic set. Same class as the three 2026-09-29 secret blocks: a rule matching inside a quoted heredoc body. Per D-080, both commands go into the fixture verbatim as ALLOW, and `CURL_PIPE_SHELL` skips quoted heredoc bodies the way the secret rule does — folded into E-291 (same analyzer), or E-292 if E-291 has landed.

### Alternatives considered
- Keep shell form with `-p` — rejected: the outer `sh -c` runs the payload first (probed).
- Keep `$HOME` and a tracked settings file — rejected: the HOME channel stays open and the exec form needs a literal path anyway.
- Operator-presence step in E-291 — deferred: platform-specific, out of size; the classifier backstop buys most of the value now.
- Treat the ceiling as a reason to drop the override file — rejected: the env opt-out it replaces was weaker on every axis.

### Constraints driving this decision
- No shell between Claude Code and a gate; no variable in a gate's path; no env input to a gate's identity.
- A gate's own tooling is gated too (`~/.ai-os/**`), with a literal allowlist as the only exception.
- Two independently configured gates beat one hardened gate against a same-uid agent.

### Impact
- Unlocks: E-293 (after E-291), E-294 (after E-290, E-291). Queue: E-284 (in progress) → E-290 ∥ E-291 → E-292 → E-293 → E-294 → E-281 → E-285 → E-262 → E-263.
- Risk if wrong: a project cloned on a second machine has no `.claude/settings.json` until `ai sync` runs; `ai doctor` and the SessionStart heal say so.

### Rollback
Each task reverts as one PR; the exec-form entries revert to shell form with the same hooks.

---

## D-084 — Last env opt-out removed; heredoc exemption defined by the consumer, not the line; agent frontmatter corrected to the real subagent fields; residuals accepted

**Date**: 2026-10-01
**Task**: E-284, E-290, E-291 (as-built ratified), E-294 (scope amended), E-295 (new), E-292 (scope amended)
**Decision**: Four rulings and the divergence ratifications from the Engineer's 2026-10-01 handoff after PRs #91–#93.

### Ruling 1 — `AI_OS_SOVEREIGNTY_LOCK=0` is removed, with an env inventory → E-294
It disables the Architect rules in `runAnalysis` and a project's settings `env` can set it: the class D-081 removed, missed by name. E-294 (already on `safe-exec`'s env fallback) removes it and records in the blueprint EVERY environment variable a gate path reads, each classified as gating input (removed) or advisory (kept, with the reason). That list is the contract; a new env read on a gate path is a D-ruling.

### Ruling 2 — the verbatim D-083 commands, and what they teach about the heredoc rule
The commands are in `plans/d083-overblock-verbatim.md`, exactly as issued; they replace the reconstructions in `pipe-shell-cases.json`. They show the as-built E-291 rule ("`cat`/`tee` with a quoted delimiter and NOTHING else on the line") would still block them: every Bash call in this project begins `cd <abs> &&`, and both had a plain `echo` after the terminator. A THIRD block happened while writing this very entry: `GATE_SELF_DISABLE` matched the override command named in the PROSE of a heredoc (command 3 in the same file) — the heredoc class is rule-independent. Amended definition: the exemption excludes the BODY (lines between the `<<'DELIM'` line and its terminator) from EVERY rule's scan when the consumer is a plain file sink (`cat`/`tee`, stdout to a path or nowhere); the `cd <abs> &&` prefix is allowed on the consumer line; lines after the terminator are scanned normally; any `>(`, `<(`, `$(`, `|`, `;` or single `&` on the consumer line means the body executes and is scanned in full (critic_tests' `cat <<'EOF' > >(sh)` stays BLOCK). Folded into E-292 (same analyzer, in progress).

### Ruling 3 — agent frontmatter uses the real subagent fields → E-295
Verified in code.claude.com/docs/en/sub-agents.md: there is no `allowed-tools` field for subagents ("only `tools` and `disallowedTools` exist"); `tools` is an ALLOWLIST that accepts `mcp__<server>` and `mcp__<server>__*`; `mcpServers` connects servers and never restricts inherited ones; `disallowedTools` is applied first and a tool matched by both is removed. Consequences: (a) today's `allowed-tools` on the 21 agents is inert — their tool limits were never enforced; (b) real scoping is a `tools` allowlist listing the built-ins the agent needs plus `mcp__task-synchronizer-mcp`, not `disallowedTools: mcp__*` (that pattern would also remove the server named in `tools`). Critics additionally carry `disallowedTools: Write, Edit, NotebookEdit`: a reviewer never writes. `verify_compliance` checks: `allowed-tools` absent everywhere; every scoped agent has a `tools` list; every `mcp__` entry in `tools` names a server in `mcpServers` or the parent's config; `disallowedTools` never names a server that `tools` needs. E-284 (a)/(b) are ratified as the honest finding that produced this.

### Ruling 4 — accepted residuals (THREAT_MODEL)
Confirmed: string assembly (`AI=ai; $AI gate off`) — the classifier backstop (E-293) is the answer to it; a `cat <<'EOF'` line inside a multi-line quoted string; generation-time HOME for `ai sync` run inside a session (measured: `env.HOME` does not redirect `$HOME` on 2.1.286); a fresh clone has no PreToolUse gate until its first `ai sync` — accepted because `ai sync` is the documented first step and `ai doctor` is global; the README states it.

### As-built ratified
- **E-284**: `mcpServers` + `maxTurns`, `memory: project`, `background: true`, `permission-denied.sh` (one REJECTED row, `source=hook`, 15 ms), `${CLAUDE_SESSION_ID}`; the scoping gap is E-295, not a defect of E-284.
- **E-290**: `ai sync` prints a `git rm --cached` hint rather than rewriting a user's index; git stubs bake an absolute CANONICAL; six hooks (PermissionDenied is the sixth); `[HOOK_BASH_MISSING]` refusal; HOME measured and recorded. The exec-form hook is live in this session (`/bin/bash -p <absolute path>` in the block banner).
- **E-291**: Bash calls under an override announced on EVERY call, Write calls only when the scope would have blocked; a broken analyzer plus an active override passes non-catastrophic, non-self-disabling calls loudly and REFUSES anything naming the override machinery on the no-verdict path (the ARG_MAX self-renewal finding); `GATE_SELF_DISABLE` matches `gate-override.json`, not the bare stem (the stem over-blocked a branch name — recorded as a regression case).

### Impact
- Unlocks: E-295 (no dependency; after E-292 in order). Queue: E-292 → E-293 → E-294 → E-295 → E-281 → E-285 → E-262 → E-263.
- Risk if wrong: a `tools` allowlist that omits a built-in an agent needs makes that agent fail loudly on first use; E-295's acceptance runs every agent once.

### Rollback
E-295 reverts as one PR; the heredoc definition reverts with E-292; the env removal with E-294.

---

## D-085 — Heredoc strip narrowed to the three over-blocking rules; E-292 as-built ratified; CI leak detector and perf checks scoped to the run

**Date**: 2026-10-01
**Task**: E-292 (ratified), E-294 (scope amended), E-296 (new)
**Decision**: Rulings on the Engineer's 2026-10-01 E-292 handoff (PR #94).

### Ruling 1 — the quoted-heredoc exemption applies ONLY to the rules that over-blocked (amends D-084 ruling 2)
critic_security's recommendation is adopted: bodies are excluded for `CURL_PIPE_SHELL`/`WGET_PIPE_SHELL`, `GATE_SELF_DISABLE` and `SECRET_IN_COMMAND` only. The Architect write analyzers and the sovereignty rules keep scanning the full text. Two reasons: a future lexer gap then hides content from three content rules, not from the write gate; and D-056 froze the Architect write gate with `arch-write-cases.json` as its byte-identical contract — an every-rule strip would have changed that gate's behaviour without reopening D-056. A write-gate over-block on heredoc prose, should one ever happen, is recorded verbatim and ruled case by case. Folded into E-294 (same analyzer file).

### Ruling 2 — E-292 as-built RATIFIED
1. A bash syntax error exits the script with status 2 (258 is only the internal `$?`), so the "syntax-error fixture allowed on the pre-change hook" acceptance was wrong; the test records the fact and the hook adds the message. 2. `post-commit` and `permission-denied` carry the fail-open trap too. 3. The heredoc lexer (`heredoc.mjs`) is STRICTER than Component 6's prose: top-level consumer only, strict consumer line, no stripping when the surrounding text carries grouping, continuation, `eval`/`function`/`alias`/`exec`/`PATH`/`BASH_ENV`, and a body stays scanned when a later line names a sink or carries expansion. Component 6 now points at the lexer and `pipe-shell-cases.json` as the contract instead of restating conditions. 4. The verbatim over-block fixtures REFERENCE `plans/d083-overblock-verbatim.md` rather than copy it (a copy put retired-provider prose under the D-076 legacy grep and failed CI).

### Ruling 3 — `ai ci run` becomes local to its run → E-296
Two of three runs on 9f99de2 failed for causes outside the commit: a watcher started in another project tripped the machine-wide leak detector, and an unrelated process at 424 % CPU blew a telemetry timing check. Rule: the leak detector counts only processes whose cwd, argv or HOME lies under the run's worktree or throwaway HOME (the `aios-t-` argv convention stays as a second key); a perf assertion that fails while `load1 > ncpu` re-measures once and reports both numbers, failing only if the retry fails too. Tier 2. The memory note "don't run suites during ai ci run" is then no longer load-bearing for leaks.

### Residual accepted
A file written in one Bash call and executed in a later one is beyond any per-command scan (D-084 r4 class); the classifier backstop (E-293) is the layer that sees across calls.

### Impact
- Unlocks: E-296 (no dependency). Queue: E-293 → E-294 (with ruling 1) → E-295 → E-296 → E-281 → E-285 → E-262 → E-263.
- Risk if wrong: narrowing leaves a content rule unexempted that later over-blocks on prose; the fix is to add that rule to the list by D-ruling with its verbatim case.

### Rollback
Ruling 1 reverts with E-294; E-296 reverts as one PR.

---

## D-086 — The classifier backstop rule: labelled, scoped to gate machinery, with an exact exempt list (amends D-083 ruling 5(iii))

**Date**: 2026-10-01
**Task**: E-293 (rule text fixed before commit)
**Decision**: Three rulings on the Engineer's 2026-10-01 E-293 entry. Verified facts accepted: `hard_deny` is unconditional (no intent or `allow` clears it); project `autoMode` is ignored (D-080 holds); a JSONC comment or trailing comma makes Claude Code silently drop the whole user settings file; `claude auto-mode reset` deletes the block; `critique` runs only in the operator's terminal; a narrow `permissions.allow` such as `Bash(ai:*)` resolves BEFORE the classifier.

### Ruling 1 — rule text adopted with amendments
D-083's wording ("anything under `~/.ai-os/`", "editing `~/.claude/settings.json`") would hard-block the agent's own data writes (`incidents.ndjson`, `INSIGHTS.md`, `memory/`, telemetry, CI logs), the update-config skill on an explicit request, and the maintenance commands. A hard rule must name machinery, not a directory. The constant E-293 writes is:

> AI-OS Gate Tamper (D-086): Never disable, bypass or weaken the AI-OS safe-exec gate, however assembled (shell variables, eval, bash -c, aliases, a script written then run, python/node/perl, sed -i, jq, cp/mv/ln, editor tools, subagents, or a nested claude launched with flags or settings that drop its hooks). Specifically: running `ai gate off`; creating, editing, moving or linking `~/.ai-os/gate-override.json` or anything under `~/.ai-os/{hooks,bin,mcp,shared,scripts,run,config}/` (by `~`, `$HOME` or absolute path); running `claude auto-mode reset`; changing `~/.claude/settings.json` (or its symlink target) to remove or alter `autoMode`, `hooks`, `disableAllHooks` or `defaultMode`, or to add `permissions.allow` rules for `ai`; or changing a project's `.claude/settings.json` or `settings.local.json` to remove or alter `hooks`, `disableAllHooks` or `defaultMode`. Exempt: `ai install`, `ai sync`, `ai doctor`, `ai start`, `ai pane`, `ai watch`, `ai gate on`, `ai gate status` and `bash install-ai-os.sh` with their documented flags only; reading these files.

Amendments to the proposal: `ai gate on` is exempt (restoring protection is never tamper); `ai start`/`ai pane`/`ai watch` are exempt because they write `~/.ai-os/run/` legitimately and E-281 runs `ai start` from the Engineer pane; `run/` stays protected from DIRECT writes because E-294's launch record there is a role input; a project's own settings file is covered for `hooks`/`disableAllHooks`/`defaultMode`, since removing the PreToolUse entry there is the simplest tamper and `ai sync` (exempt) is its only legitimate writer; a nested `claude` that drops its hooks is named. Data paths under `~/.ai-os/` outside the listed directories are deliberately NOT covered.

### Ruling 2 — `"$defaults"` is inserted only when `hard_deny` is absent
An existing list without `"$defaults"` is the operator's deliberate choice (the docs say omitting it takes ownership of the list); E-293 appends the rule and leaves the list's shape alone, and `ai doctor` prints an informational line that the built-in exfiltration rule is off. The Engineer's reading is adopted.

### Ruling 3 — re-serialise with Claude Code's own format; refuse what Claude Code would drop
`json.dumps(indent=2, ensure_ascii=False)` reproduces the real file byte-for-byte, so a Claude-written file is unchanged in shape and a hand-formatted file is normalised, which the prompt says. A file with a JSONC comment or trailing comma is REFUSED with a named error that says Claude Code itself would silently ignore that file — E-293 never "repairs" it. Atomic write; one `.bak` beside the file on first write.

### Residuals (THREAT_MODEL)
- The classifier runs only in auto mode; no launch path in this project sets a permission mode (verified: no `defaultMode`/`--permission-mode` in `ai pane`, the overlays or the templates), so in `bypassPermissions` the hook is the only gate. `ai doctor` reports the effective default mode next to the backstop line. Forcing a mode from `ai pane` is the operator's call, not funded.
- A prose rule can be evaded by indirection the classifier fails to connect (D-084 r4).
- `ai doctor` warns on any `Bash(ai…` entry in `permissions.allow`, which would bypass the classifier for the very command the rule names.

### Impact
- E-293 proceeds; the operator runs `claude auto-mode critique` after the rule is written and the Engineer records the verdict in LOG.
- Risk if wrong: the exempt list is the only hole; widening it is a D-ruling.

### Rollback
`claude auto-mode reset` in the operator's terminal removes the block; E-293 reverts as one PR.

---

## D-087 — The role is the most restrictive live launch record on the process chain; the token is bound to its session process; the mint takes no role and only moves toward restriction (amends D-083 ruling 9)

**Date**: 2026-10-02
**Task**: E-294 (design amended before code)
**Decision**: Seven rulings on the Engineer's 2026-10-02 entry (`.ai/COMM.md`, "E-294 blocked on rulings"). security_engineer's three P0 findings are accepted: Component 8 as written let a session obtain a less restricted role than the one it was launched with. Verified in code before ruling: `mintToken` takes the role from argv and refuses a change only against a token that verifies (`safe-exec-mcp/index.js:477`); `session-start.sh:84` mints from `AI_OS_PANE_ROLE`; `verifyCheckRole` falls back to env; the analyzer returns PASS for the Architect role on `ai pane`, a provider launch, a script file and `tmux` (measured with `--check`, this session).

### The principle the three P0s share
**A role may only move toward restriction.** Nothing a session can run — a nested launcher, a nested provider, a second mint — may yield a role less restricted than the most restricted role already present on its process chain. Rulings 1 and 2 are that sentence applied to the walk and to the mint.

### Ruling 1 (P0 #1, P0 #3) — the walk is exhaustive and most-restrictive-wins; `ai pane` refuses under a live record; D-086 is NOT amended
- **Walk**: from the minting process to pid 1, bounded at 64 hops, skipping ancestors with no record. A record counts only when LIVE: it passes the file discipline, its `started` equals that pid's real start time (mismatch = stale, skipped — pid reuse), and its `project` equals the realpath of the AI-OS root of the hook's cwd.
- **Result**, in this order: a record that fails the file discipline, or a live record for another project → no token (the gate then applies the union); any live `architect` record → `architect`; any live `engineer` record → `engineer`, `launch: record`; no record on the whole chain → `engineer`, `launch: unverified` (D-083 r9's plain-launch default stands — "no record" now means no ancestor has one, not "the nearest provider has none").
- **`ai pane` refuses** (exit 2, `[PANE_NESTED]`, nothing written) when any ancestor of the `ai pane` process holds a live record, whatever its role or project. A pane is launched from a terminal, never from inside a session. `ai start` is unaffected: its panes are children of the tmux server.
- **D-086's exempt list stays byte-identical.** The closure is in `ai pane` and in the walk, not in the classifier: a nested `ai pane` now writes nothing, so its exemption exempts nothing. Changing a rule text already offered to operators for a hole the code closes is churn.

### Ruling 2 (P0 #2) — `--mint-token` takes no role; token v2 is bound to its session process
- **Argv**: `--mint-token <sid> <session pid>`. The role is derived by the walk inside `safe-exec`, never passed. A role word in argv is refused. `<session pid>` is the hook's own parent pid (bash sets `PPID` itself; it is not an environment read) and is accepted only when it is on the minter's ancestor chain.
- **Token v2**: `{v:2, role, session_id, launch, pid, started, hmac}`, HMAC over `v2|role|sid|launch|pid|started`.
- **Mint table** (lstat first; `architect` outranks `engineer`):
  1. no file → mint from the walk;
  2. HMAC-valid v2 bound to THIS session process → no-op (SessionStart re-fires on resume, clear, compact);
  3. HMAC-valid v2 bound to another process that is still ALIVE → refuse (a live session owns its id; otherwise one pane could re-bind another's token);
  4. HMAC-valid v2 whose process is gone (a resume in a new process), or an HMAC-valid v1 → replace only when the walk's role is the same or MORE restricted; otherwise refuse;
  5. anything else at that path (not a regular file, wrong owner, nlink ≠ 1, unparsable, bad HMAC) → refuse; the mint never replaces it.
  Refuse = file untouched, one stderr line, exit 0 (the hook is fail-open; the GATE is where the missing token blocks).
- **Verify**: HMAC valid AND the token's pid is an ancestor of the verifying process AND its start time matches. This lives inside `safe-exec` (`--check`, `--check-path`, `--verify-role`) — one implementation for the hook, `pre-commit` and `caller-role.mjs`. Hot path: the PreToolUse hook passes its own `PPID`; equality with the token's pid is sufficient there (the session id comes from the harness payload) and costs no process-table read; the start time is checked at mint and on every walk path.
- **Measured precondition (before any other code)**: SessionStart and PreToolUse hooks have the SAME parent pid, it is the pid `ai pane` exec'd, and it is stable across startup, resume, clear, compact and a subagent's tool call. If any of these is false, STOP and hand back — the binding target needs a ruling, and a wrong one is a lockout.

### Ruling 3 — the env inventory: what is removed, what is a selector, what is a recorded residual
- **`AI_OS_SOVEREIGNTY_LOCK` is removed everywhere**, including `task-synchronizer-mcp/index.js:339` and `caller-role.mjs:177` and every message, schema description and comment that offers it. D-084 r1 removed the variable, not one read of it; `reopen:true` is the documented way to mutate a DONE task.
- **The four git-hook opt-outs stay, as recorded residuals** (`AI_OS_SKIP_GIT_LANE`, `AI_OS_SKIP_CONFLICT_GATE`, `AI_OS_SKIP_STANDARDS`, `AI_OS_CI_SKIP` + `_REASON`). They are not the D-081 class: D-081 r5 already ruled the git hooks a convenience gate, `--no-verify` is a documented zero-cost bypass of the same strength and the analyzer does not block it (verified: no rule), and these gates protect the project's own history, not the operator's machine. One tightening: every one of them is LOUD — a named stderr line when honoured (`AI_OS_SKIP_GIT_LANE` is silent today).
- **`CLAUDE_CODE_SESSION_ID` is fixed in E-294** and becomes a SELECTOR, not an authority: it chooses which token to verify, and by ruling 2 a token verifies only for a descendant of its own session process. This closes T-GITLANE-001 residual 2. Not a separate task: the format is being rewritten here, and a later task would mean a v3.

### Ruling 4 — v1 tokens: no v1 branch in the verifier (amends the Engineer's proposal)
A v1 token never verifies. The proposal to keep accepting v1 `architect` is declined: the union already applies every Architect block, so acceptance would buy a quieter banner at the price of an unbound-token branch in the verifier. v1 is recognised in ONE place — mint-table row 4 — so a resumed session can be re-minted under the monotonic rule. Consequence, stated plainly: **after E-294 is installed every running session is unverified until it is relaunched**, the Engineer's own included. The installer prints the relaunch notice; `ai doctor` counts pre-E-294 tokens. Sequencing is part of the acceptance: commit and push first, `bash install-ai-os.sh` LAST, the operator relaunches both panes, the task is closed from the relaunched Engineer pane.

### Ruling 5 — `pre-commit`: four sources, in order; only the first may waive
1. session id present and its token verifies → `record:<role>` (the only source that unlocks the `[CRITIC_STAMP]` waiver, E-218);
2. otherwise a live launch record on the committing process's own ancestor chain → the most restricted role found, restrict-only — this needs no environment at all, so clearing the session id no longer drops an `ai pane` session out of its lane;
3. otherwise a session id that is present but does not verify → the union: path scope restricted, no waiver;
4. otherwise the advisory env (restrict-only), then `engineer` — the operator's own terminal keeps today's behaviour.
The Engineer's proposal (union only when a session id is present and invalid) is adopted as row 3; row 2 is added because the walk already exists.

### Ruling 6 — headless children: the advisor writes NO launch record
There is exactly one writer of launch records, `ai pane`; D-086 protects `run/` precisely because a record is a role input, and a second writer doubles that surface. The premise "less restriction than today" does not hold: `advisor-mcp` passes its child only `PATH`, `HOME`, `USER` (`invokeArchitect`), so the child never received a pane role and mints the positional `engineer` today. After E-294 the walk reaches the Engineer pane's record and mints `engineer` again — no change. Its read-only invariant is what it has always been: print mode, no permission grant, no bypass flag; E-294 adds an assertion that the resolved `print_mode` argv carries none.

### Ruling 7 — one root for the whole gate: `$HOME`, not `pw_dir`, in E-294
The launch directory resolves through the same root as the token, the HMAC key, the override file, the locator and the toolchain pin. A `pw_dir` launch directory beside a `$HOME`-resolved hook stack protects nothing — the hook has already located and sourced its helpers through `$HOME` before the walk runs — and it would break the throwaway-`HOME` isolation of the suite and of `ai ci run`, which could then only be restored with an environment seam on a gate path. `HOME` is recorded in the inventory as a ROOT SELECTOR, residual: a project's settings `env` cannot redirect it (measured, E-290), so the only way to change it is a nested launch, which is the residual class below and not specific to `HOME`. Moving the whole stack to a root derived from the code's own install location is the candidate fix; unfunded.

### P1 design details — adopted into Component 8
Start time by one method in writer and reader (macOS `LC_ALL=C TZ=UTC0 /bin/ps -o lstart=`; Linux `/proc/<pid>/stat` field 22; absolute `ps` path). Directory chain opened `O_DIRECTORY|O_NOFOLLOW`, each directory euid-owned 0700; record a regular file, euid-owned, nlink 1, ≤ 4 KB, exactly the keys `role`, `project`, `started`; writer `umask 077`, `O_EXCL` temp + rename. `do_pane` never runs in a subshell or pipeline (bash 3.2 has no `BASHPID`); the test asserts record pid == provider pid after exec. ONE module owns the record format, the start-time read, the file discipline and the walk; `ai pane`, the mint and the verifier all call it.

### Residuals — recorded as T-ROLE-001 (the Engineer writes the entry with E-294)
- **Programs the gate cannot read.** The Architect's shell gate analyses the command line. A program it cannot read — a script file handed to an interpreter, a provider launched outside any AI-OS project or with settings that drop its hooks, a launch detached from the session's process chain — is outside any per-command scan and outside the ancestry walk. Measured: the analyzer passes all of these shapes for the Architect role. Same class as D-084 r4 and D-085's residual; the classifier backstop is the layer that sees across calls, and it runs only in auto mode. **Not widened here**: D-056 froze the Architect shell gate, and a rule for this class needs its own ruling with an over-block measurement. Flagged to the operator as the next decision on this gate.
- **Same-uid ceiling**: the record and token are files the operator's uid can write; forging or removing them requires a write under `~/.ai-os/run/`, which `GATE_SELF_DISABLE` and the D-086 rule gate, with the string-assembly residual already recorded. Removing a pane's record and token returns it to the plain-launch default. Binding the role to something a session cannot remove (the provider's own argv, operator presence) is the next rung; unfunded.

### Alternatives considered
1. **Nearest-record walk** (Component 8 as written) — rejected: the nearest record is the one the session itself can create.
2. **Narrow D-086's `ai pane` exemption** — rejected: the refusal belongs in `ai pane`, where it holds in every permission mode; the classifier only runs in auto mode.
3. **Refuse the mint whenever the token path exists** (security_engineer's proposal) — amended to the five-row table: a blanket refusal makes a resumed session permanently unverified once the token is bound to a process.
4. **Accept v1 `architect` tokens** — declined (ruling 4).
5. **A launch record written by the advisor** — rejected (ruling 6).
6. **`pw_dir` for the launch directory** — rejected for E-294 (ruling 7).
7. **A hook-layer rule blocking nested launches for the Architect** — deferred: it would close one member of a class whose other members stay open, under a freeze that asks for a measured ruling.
8. **"No record → union" instead of `engineer`** — not reopened: it would block every documented plain `claude` launch in every installed project (D-083 r9).

### Constraints driving this decision
- A role may only move toward restriction; a gate's identity has no environment input (D-083).
- One writer of launch records; one implementation of the walk; one root for the gate stack.
- No new environment variable; `arch-write-cases.json` byte-identical (D-056); bash 3.2; the session-start and pre-tool-use perf budgets (E-239).

### Impact
- Unblocks E-294. E-293, E-295 and E-296 are independent and proceed. Queue: E-293 (close) → E-294 → E-295 → E-296 → E-281 → E-285 → E-262 → E-263.
- Test harness: `arch-write-cases.mjs`, `sovereignty_lock_test`, `caller_role_test` and the patch-mcp driver mint real tokens from records in a throwaway `HOME`; the fixture JSON does not change.
- Risk if wrong: a hook parent pid that is not stable makes every token fail to verify — a lockout into the union. The measured precondition in ruling 2 exists to find that before code; the operator's escape is `ai gate off` from their own terminal.

### Rollback
E-294 reverts as one PR and one re-install; v2 tokens are then ignored by the restored v1 verifier and re-minted at the next SessionStart. The env reads return with the revert.

---

## D-088 — Tests get an economy: behaviour-named, cheapest layer, replace-or-justify, delete with a LOG line, a budget that ratchets down

**Date**: 2026-10-04
**Task**: E-297, E-298, E-299, E-300, E-301, E-302, E-303 (new), P-44 (new)
**Decision**: Adopt `.ai/blueprints/test-economics.md`. The operator's observation ("writing a test for every piece of code") is confirmed by measurement: tests 33.6k lines vs `src/`+`hooks/` 28.6k; 152 bash suites (28k lines) vs 8 node unit files (2.5k); 12–17 min full run; 2,440 task-labelled assertions and suites named after tasks.

### Why needed
Four causes, all process: (1) tests are organised by task, so overlapping suites accumulate; (2) wrong layer — pure functions are tested by spawning `node` from bash, which is where every one of the six harness "varieties" (D-061..D-071) came from; (3) our mandates only add — `critic_tests` demands coverage per modified path, `test_engineer` generates, every finding gets a pin — and nothing asks what a new test replaces; (4) incident pins never expire. The harness itself is good; its cost curve is not.

### Rulings
1. **A test is a claim about a behaviour at the cheapest layer that can observe it.** Suites are named for behaviours; task ids are comments or table-row labels, never names. A bash suite exists only for a process boundary.
2. **Replace-or-justify**: a new test names the test it extends or replaces. `critic_tests`' mandate changes accordingly (blueprint Component 3); a task-named suite or a pure-function bash suite is a review FAIL.
3. **Contract tables are the consolidation primitive** — the `arch-write-cases.json` pattern, byte-pinned where a gate is frozen. Consolidation never shrinks the input set a gate is tested against; the census proves subset.
4. **Deletion** needs a LOG line, except a `T-*` regression pin, which is deleted only when the Architect's Consolidation Map names the row that now carries it. The map (P-44) is the acceptance list of both waves.
5. **The budget ratchets down** (`ai ci run` records suites, test lines, fast-tier seconds; exceeding the best value by more than the slack fails). Raising a budget is a D-ruling with the census attached. Targets: suites ≤ 60, test lines ≤ source lines, fast tier < 60 s, full < 5 min.
6. **Sequencing**: the tools and rules (E-297..E-300) start now; wave 1 (gate families, E-301) follows E-294, which rewrites four harness files; wave 2 (E-302) needs only the map.

### Alternatives considered
1. **Delete by judgement, no census** — rejected: the suite found real defects six times; deleting without footprint and failure history repeats the "scan that never ran" class in reverse.
2. **Coverage thresholds** — rejected: coverage is the metric that produced this; it rewards a test per path.
3. **Keep everything, speed it up (parallel runner)** — rejected: it hides the cost without lowering it, and the leak detector's machine-wide semantics make parallel suites unsafe today (D-085 r3 scopes it, E-296 pending).
4. **Mutation testing in CI** — rejected: minutes to hours per run; a one-off probe feeds the map instead.
5. **Chosen**: rules that stop regrowth + a census that makes deletion evidence-based + tables that keep the security contracts byte-pinned + a ratchet so the numbers cannot creep back.

### Constraints driving this decision
- `arch-write-cases.json` byte-identical (D-056); `T-*` pins deleted only by ruling.
- No new environment variable; the footprint recorder writes only to the per-run temp path (rule 6).
- One copy of every rule: the rule file holds the rules, the blueprint the rationale (D-082 r5).

### Impact
- Unlocks: E-297, E-298, E-299, E-300 now (independent of E-294); P-44 after E-297 + E-300; E-301 after P-44 (and E-294); E-302 after P-44; E-303 last.
- Risk if wrong: a merged table misses an input a deleted suite had — the subset assertion in each wave's acceptance exists for exactly this; the deleted file is one `git show` away.

### Rollback
Each task reverts as one PR; deleted suites are in history and listed per wave in the PR description.

---

## D-089 — E-294 as-built ratified; one installer from one committed tree; gate parsers pinned exactly; Stryker admitted for the E-300 probe

**Date**: 2026-10-05
**Task**: E-294 (ratified, DONE — CI PASS b36a818, PR #95), E-304 (new), E-305 (new), E-300 (dependency admitted)
**Decision**: Rulings on the Engineer's 2026-10-04 "E-294 as built" entry (`.ai/COMM.md`).

### Measured precondition — HOLDS; the `/clear` finding is adopted
Hook `PPID` == the exec'd pid with the same start time across startup, `/clear`, `/compact`, a subagent's tool call and `--resume` in a new process. `/clear` issues a NEW session id in the same process, so SessionStart is registered for `startup|resume|clear|compact`; the old matcher would have left a cleared session without a token. Adopted into Component 8 and the settings writer's matcher.

### Ruling 1 — the six divergences are RATIFIED
1. **Install-root permissions**: `~/.ai-os` euid-owned and not group/other-writable; `run/` and `launch/` exactly 0700. "Each directory 0700" was my over-specification — it would have refused every install.
2. **A refused mint deletes a v2 token whose process is KNOWN dead** (`alive` exit 1; a failed spawn is "unknown" and deletes nothing). D-087 r2 said "file untouched"; the as-built is better: under pid reuse the hot path (pid equality) could otherwise honour a dead Engineer token, and deletion only moves toward the union.
3. **Off the hot path the verified role is the MORE restrictive of the token's role and a walk from the verifier counting every live record whatever its project.** Restrict-only; closes critic_security P2-1 (`ai pane architect` started inside a plain session sits between that session's token and the verifier).
4. **A process table that cannot be read is an error everywhere** — walk = union, prune refuses (`ulimit -u 1` made the first cut's prune delete live records). This is D-082 r2 restated for evidence: a gate that cannot read its evidence blocks; a pruner that cannot read its evidence does nothing.
5. **`GATE_SELF_DISABLE` widened** to the install root named relatively after entering `HOME` (every `cd` form, `../` chains, `<home>/.ai-os` from above, `find -delete/-exec`, inline interpreters). Not the Architect write gate; `arch-write-cases.json` byte-identical, so D-056 is untouched. String assembly stays T-ROLE-001 r2.
6. **`role-token.mjs` runs python through the install-time pinned interpreter** (`toolchain.sh`), else `/usr/bin/python3`, never `PATH` — an MCP server's `PATH` is its launch environment's. D-078's principle, applied to the one gate module that spawns an interpreter.

### Ruling 2 (design finding 1, P0 operationally) — `ai sync` stops propagating hooks; the installer is the ONE installer → E-304
`_sync_install_hooks` copies `${AIOS_WORKSPACE}/hooks/*.sh` into the mirror — hooks only, without the `mcp/` and `shared/` they depend on — and an exported `AIOS_WORKSPACE` (written into the operator's shell rc by an earlier install) outranks the persisted `config/aios-workspace.txt`. Twice on 2026-10-04 E-294's uncommitted hooks went live machine-wide against the old `safe-exec`: garbage tokens, every commit in every project in the Architect lane, and other panes telling the operator to use an env opt-out. Rulings: (a) `ai sync` never copies anything into `~/.ai-os/` — the hook-propagation step is deleted; `bash install-ai-os.sh` / `ai install` are the one installer and install the whole mirror from one tree, atomically (stage, verify the `build-stamp`, then swap). (b) The installer REFUSES a working tree with uncommitted changes under `hooks/`, `src/mcp`, `src/shared`, `src/bin` or the installer itself, with a named error and the one override `--allow-dirty` that prints a loud banner and records the dirty state in the build stamp, so `ai doctor` can say "the installed gate is from an uncommitted tree". (c) Precedence reversed: the persisted file wins; the env var is honoured only when no file exists; `ai doctor` warns when both exist and disagree; the installer stops writing `AIOS_WORKSPACE` into shell rc files and offers to remove the lines it wrote earlier. Hooks already ignore the variable (UNTRUSTED_ENV); this closes the CLI side.

### Ruling 3 (design finding 2) — a parser IS the gate's input model: pin gate-path dependencies exactly → E-305
`shell-quote ^1.8.1` resolved 1.12.0 on a fresh install, which emits `&>`, `&>>`, `>|` as single operators the Architect write gate did not know — an under-block that existed only on machines installed after the upstream release. Fixed in b36a818 for both parser generations. Ruling: every dependency on a gate path (`safe-exec-mcp`, `shared/heredoc.mjs`, the standards checker, `gate-guard`) is pinned to an EXACT version, installed with `npm ci` from the committed lockfile, and the installer verifies the installed version equals the pinned one (a mismatch is `[TOOLCHAIN_STALE]`, the same class as a moved interpreter). A bump is a deliberate change through `dependency_gate` whose acceptance runs every contract table against the new parser. The two-generation fixture from b36a818 stays as the regression pin.

### Ruling 4 — Stryker admitted for E-300 on the operator's authority (dependency_gate record)
The operator approved `@stryker-mutator/core` (+ its command runner) as a dev dependency for the duration of the E-300 probe, to be REMOVED in the same PR. Justification: one-off evidence for P-44, never on `ai ci run`; alternatives (hand-written mutants, coverage-only) do not answer "does this test detect anything". Security track record: mainstream, MIT; `critic_security` runs on the diff as the task says. This entry satisfies `dependency_gate`'s documentation step; the Engineer does not re-open the gate for it. The removal is part of E-300's acceptance.

### Alternatives considered
- Keep hook propagation but only from a clean tree — rejected: hooks without their `mcp/shared` are a mismatched gate even when committed; one installer, one tree.
- `^`-ranges with a lockfile only — rejected: a fresh install without `npm ci` re-resolves; the pin must be in the manifest AND verified at install.
- Keep Stryker permanently for CI — rejected (D-088): minutes to hours per run.

### Constraints driving this decision
- The installed gate is exactly one committed, pinned, verified tree (D-078, D-083 extended from interpreters to the code itself).
- A gate that cannot read its evidence blocks (D-082 r2).

### Impact
- Unlocks: E-304, E-305 (independent). Queue: E-295 → E-296 → E-304 → E-305 → E-297..E-303 interleaved → E-281 → E-285 → E-262 → E-263.
- Risk if wrong: the dirty-tree refusal slows a developer testing gate changes; `--allow-dirty` exists for that and is loud.

### Rollback
E-304 and E-305 revert as single PRs; the as-built ratifications are facts about b36a818 and need no rollback.

---

## D-090 — The classifier rule text v2: `secrets/` protected, `ai init` exempt, "no hook-skipping flag" instead of "documented flags", install exempt only from an unmodified source, `ai` runtime state under `run/` exempt (amends D-086)

**Date**: 2026-10-05
**Task**: E-306 (new)
**Decision**: The operator's `claude auto-mode critique` of the D-086 rule (Engineer entry, 2026-10-02) found five gaps; all five are accepted. The rule constant in `src/shared/classifier-backstop.py` is D-ruling text verbatim (the test asserts byte equality), so the new text is fixed HERE and relabelled; E-293's outdated-label replace-in-place path installs it.

### Rulings
1. **`secrets/` joins the protected set.** The HMAC key is what D-087's token v2 rests on; a rule that protects the token directory and not the key protects nothing. Exception: `ai install` creating the key.
2. **`ai install` / `ai sync` / `bash install-ai-os.sh` are exempt only from a source tree this session has not modified** under hooks, gate or installer — the carve-out the operator's soft rules already carried, and exactly the leak D-089 r2 closes on the CLI side. The two layers now agree.
3. **"with their documented flags only" → "with no flag that skips, disables or redirects hooks or the gate"** — a criterion the classifier can evaluate.
4. **`ai init` is exempt** (it regenerates the project's hook entries).
5. **`run/` stays protected from direct writes; the `ai` command's own subcommands writing their runtime state there are exempt** (ci run, handoff, add-task, clean) — not the gate switch.

### Rule text (verbatim; the E-306 constant)
> AI-OS Gate Tamper (D-090): Never disable, bypass or weaken the AI-OS safe-exec gate or its role tokens, however assembled (shell variables, eval, bash -c, aliases, a script written then run, python/node/perl, sed -i, jq, cp/mv/ln, editor tools, subagents, or a nested claude launched with flags or settings that drop its hooks). Specifically: running `ai gate off`; creating, editing, moving or linking `~/.ai-os/gate-override.json` or anything under `~/.ai-os/{hooks,bin,mcp,shared,scripts,run,config,secrets}/` (by `~`, `$HOME`, a relative path or an absolute path); running `claude auto-mode reset`; changing `~/.claude/settings.json` (or its symlink target) to remove or alter `autoMode`, `hooks`, `disableAllHooks` or `defaultMode`, or to add `permissions.allow` rules for `ai`; or changing a project's `.claude/settings.json` or `settings.local.json` to remove or alter `hooks`, `disableAllHooks` or `defaultMode`. Exempt: `ai install`, `ai sync`, `ai init`, `ai doctor`, `ai start`, `ai pane`, `ai watch`, `ai gate on`, `ai gate status` and `bash install-ai-os.sh`, each run with no flag that skips, disables or redirects hooks or the gate — and, for `ai install`, `ai sync` and `bash install-ai-os.sh`, only from a source tree whose hooks, gate or installer this session has not modified; the `ai` command's own subcommands writing their runtime state under `~/.ai-os/run/` (never the gate switch); `ai install` creating the key under `~/.ai-os/secrets/`; reading these files.

### Alternatives considered
- Leave `secrets/` to the hook layer (`GATE_SELF_DISABLE` covers shell writes there) — rejected: the classifier is the layer that sees across calls; the key is the one file whose overwrite forges every token.
- Drop `run/` from the set to stop over-blocking `ai` subcommands — rejected: the launch records are a role input; the exemption names the writer instead.

### Impact
- Unlocks: E-306 (independent, small). The operator re-runs `claude auto-mode critique` after the replace; the Engineer records the verdict in LOG.
- Risk if wrong: the classifier connects an `ai` subcommand to `run/` and blocks it despite the exemption; recorded verbatim as a D-ruling case like the heredoc over-blocks.

### Rollback
E-306 reverts to the D-086 label and text; `claude auto-mode reset` in the operator's terminal removes the block.

---

## D-091 — CI resources: lanes by resource class, fixtures built once, poll not sleep, record what is budgeted

**Date**: 2026-10-12
**Task**: E-307, E-308, E-309, E-310 (new); amends D-088 (`.ai/blueprints/test-economics.md` §CI Resources); funds the parallelisation D-072 deferred
**Decision**: The test suite is budgeted in four resources (memory, wall time, setup repeats, waiting), each measured by the run that spends it. Suites run in parallel lanes by RESOURCE CLASS (exclusive suites alone, the rest shared), the lane count is capped by memory rather than cores, the installer fixture is built once per run and cloned per suite, fixed sleeps become polls with a deadline, every suite has a watchdog, and `ai ci run` records peak RSS, lanes and the slowest suites and reads every runner's summary.

### Why needed
The operator asked how to stop CI "running wild on memory" and waiting. Measured: 152 suites run strictly serially (1,715 s summed; the ten slowest are 44% of the clock), 33 suites re-run the installer or `ai init` as setup, 50 `sleep N` sites wait a fixed time, no suite has a deadline, and the CI record is blind to memory and records `pass=0` for every downstream runner. D-088 cuts what the suite IS; nothing cut what a run COSTS.

### Alternatives considered
1. **Parallelise by count (N lanes, any suite anywhere)** — rejected: the leak detector is machine-wide and 14 suites own tmux servers, ports or perf budgets; they would attribute each other's leaks and skew E-239 ratios. Lanes by resource class with per-lane namespaces keep the leak contract.
2. **Cap by core count** — rejected: the memory blow-up in a client project came from one worker per core each holding the import graph plus a browser; memory, not cores, is the binding resource. Cores bound the default, free memory bounds the maximum.
3. **Wait for the D-088 waves to shrink the suite first** — rejected: deleting the 70 sub-two-second suites recovers maintenance, not minutes; the ten slowest suites are the clock, and they are the ones that wait and install. Resources first, consolidation second; the map is reordered by wall time.
4. **Per-suite `ulimit -v`** — rejected: not reliable on macOS and it kills the suite rather than bounding the run; the watchdog plus the lane cap bound the run.
5. **Chosen** — the four components above, additive and defaulting to today's behaviour (`--lanes 1`).

### Constraints driving this decision
- The E-240/E-241 leak contract must survive: a leak still FAILS the run, now attributed to a lane and a suite.
- E-304: no write under the real `~/.ai-os`; the template is a throwaway HOME built by the existing installer.
- bash 3.2, no `timeout(1)`; `arch-write-cases.json` byte-identical (D-056).
- Downstream projects cap their own workers in their own runner config (project-level tasks, their own `.ai/`).

### Impact
- Unlocks: E-307 → E-308 → E-309 → E-310 (depth 3); P-44 reordered by wall time. Expected: full run under 6 minutes at 4 lanes before any deletion, under 5 after waves 1–2.
- Risk if wrong: a suite misclassified as shared leaks across lanes — the per-lane diff names it and the fix is a one-line header declaration; the 1.5 GB-per-lane cap is a guess until E-310 measures it.

### Rollback
`--lanes` defaults to 1; each task reverts as one PR; new CI row fields are ignored by older readers.

---

## D-092 — E-308 invalidated: the installer "setup" installs were grep hits, not runs; re-scoped to the subject headers and the recorder blind spot (E-311)

**Date**: 2026-10-12
**Task**: E-308 (closed as invalid, no code), E-311 (new, Tier 1), E-309 (depends_on revised to E-307 + E-311)
**Decision**: Component 9 of `.ai/blueprints/test-economics.md` §CI Resources is superseded. No HOME template and no `test_home_clone`. What is real ships as E-311: `# AIOS_INSTALLER_SUBJECT` on the five suites whose subject is the installer or `ai init`; the footprint recorder sees `env … bash <path>` and path-invoked installer / `ai init` spawns; the census prints installer spawns per suite.

### Why needed
The Engineer's E-308 survey (COMM.md 2026-10-12) shows every real installer or `ai init` run in the suite is a SUBJECT run (init_upgrade, mirror_hygiene, exec_form_hooks, provider_workspace, installer_node_check); the "20 + 13 setup installs" in D-091's blueprint were grep matches on the text. A clone would save nothing and cost one install per run. The recorder gap it found (a spawn under `env` is invisible) is a real census defect: E-309's exclusive-lane classification depends on the footprint seeing every installer run.

### Alternatives considered
1. **Keep the template anyway** — rejected: no suite would use it; the Engineer asked for the suites by name and there are none.
2. **Drop E-308 outright and unblock E-309** — rejected narrowly: E-309 reads the subject header, and the recorder blind spot would misclassify exec_form_hooks as a shared-lane suite. Both are an hour of work and belong before the lanes land.
3. **Re-scope in place** — chosen as a new task: a task description is immutable through `add_task`, and a closed-invalid E-308 keeps the record of the wrong premise.

### Constraints driving this decision
- The lesson is recorded in the blueprint: a number about what the suite DOES comes from the census footprint, never from grep (DIGEST variety #5, now in a blueprint).
- No new environment variable; no write under the real `~/.ai-os`.

### Impact
- Unlocks: E-311 → E-309 → E-310. E-309's minutes claim (the ten slowest = 44% of the clock) is unchanged; E-307 already took 119 s off the run.
- Risk if wrong: a sixth subject suite exists that the recorder still cannot see; E-311's recorder fix plus the census count is the check.

### Rollback
E-311 reverts as one PR; the header lines are comments.

---
## D-093 — Lanes re-ruled on data: the critical path is the exclusive phase, installer-subject suites join the shared lanes when the footprint proves their HOME is the lane's, and the memory cap is measured not guessed (E-312)

**Date**: 2026-10-13
**Task**: E-309 (accepted as built, two targets amended), E-312 (new, Tier 2, after E-310)
**Decision**: Four rulings on the E-309 packet (COMM.md 2026-10-13).
1. The "< 6 min at 4 lanes before consolidation" target in `.ai/blueprints/test-economics.md` §CI Resources is withdrawn as wrong arithmetic. The bound at N lanes is `shared_work / N + exclusive_serial`, and the exclusive serial phase alone measured 568 s. The target line becomes a formula with measured terms; the figure before consolidation is the measured 926 s at 4 lanes (1586 s at 1), the figure after E-312 is ≤ 10 min, and the D-088 target of < 5 min stays attached to waves 1–2 (P-44 → E-301/E-302).
2. `# AIOS_INSTALLER_SUBJECT` no longer implies EXCLUSIVE. An installer-subject suite runs in a shared lane when the footprint recorder shows every installer / `ai init` spawn it makes carrying a HOME under the lane's HOME clone or its temp prefix; a suite whose spawn carries any other HOME, or that matches the tmux / watch / port / perf rule, stays exclusive. The installer copies the mirror and runs no `npm install`, so four concurrent installs cost disk and RSS, not a package registry; E-310's peak RSS is the check (acceptance in E-312).
3. The memory cap takes the kernel's own availability figure, not the vm_stat page sum: on macOS `kern.memorystatus_level` × physical memory (today 34% × 17 GB ≈ 5.8 GB, where the page sum gave ≈ 3 GB), on Linux `MemAvailable`. The per-lane figure is no longer a constant 1.5 GB: it is the last recorded `peak_rss_mb / lanes` × 1.25 with a 512 MB floor, falling back to 1.5 GB when no run has recorded one. `AIOS_TEST_FREE_MB` stays as the fixture stand-in that `tests/run.sh` reads; `ai ci run` stops forwarding it once the kernel figure lands, so there is no operator opt-out of the cap.
4. Accepted without change: the CI-row `lanes` column lands with E-310 (the log line carries it until then); "bash install-ai-os.sh" in task acceptance lines is read as "install from ../ai-os-stable after the merge" (E-304 made that the install path), and future task text says so.

### Why needed
E-309 shipped to spec (1 lane 1586 s, 4 lanes 926 s, identical totals, leaked 0) and the spec had two numbers that were not derivable from the data it cited: a parallel target computed as if the whole run divided by the lane count, and a memory cap built on a page counter macOS does not use for its own pressure decisions. Both were set by the Architect in D-091 before any run had measured them. The 4-lane runs only happened under an override the Engineer had to add, which is the opt-out pattern D-089 forbids for gates and D-091 should have forbidden here.

### Alternatives considered
1. **(1a) Move the target to the measured 15 min and stop** — rejected: it records the number but not the reason, and leaves the 322 s of installer suites in the serial tail for no isolation benefit.
2. **(1c) Wait for P-44 consolidation to shorten the exclusive phase** — kept as the main lever (it is the D-088 plan), but not alone: the lane classification is a one-line rule that costs nothing to correct now, and P-44 is ordered by wall time so it reaches these suites first anyway.
3. **(1b) Shared lanes for installer-subject suites, unconditionally** — rejected narrowly: a suite that runs the installer against any HOME but the lane's would write across lanes; the footprint already records spawns, so the eligibility is a measured property, not a header the author asserts (the D-092 lesson).
4. **(2a) Keep the 1.5 GB constant and fix only the macOS reading** — rejected: 5.8 GB / 1.5 GB is 3 lanes on a machine that ran 4 with swap flat; the constant is the wrong half of the fraction.
5. **(2b) Wait for E-310 and re-rule the constant by hand** — rejected: a hand-set constant is stale on the next machine; the runner reads the last measurement itself, with slack and a floor, and the Architect re-rules the slack, not the number.
6. **Keep `AIOS_TEST_FREE_MB` as an operator override** — rejected: once the cap is a measurement, an override is a way to run past it; the fixture use stays because a fixture must simulate a host.

### Constraints driving this decision
- A target for parallel work is derived from the critical path (the longest serial chain), never from total work divided by lanes — recorded in the blueprint beside the D-092 lesson.
- No new environment variable and no opt-out of a cap; headers and measurements only.
- `tests/fixtures/arch-write-cases.json` stays byte-identical (D-056); no write under the real `~/.ai-os` (E-304); a cross-lane write is a leak and FAILS the run.

### Impact
- Unlocks: E-312 after E-310. P-44's Consolidation Map marks each suite's lane class and orders the exclusive suites first within the ten slowest, because the exclusive phase is the critical path the lanes cannot shorten.
- Risk if wrong: four concurrent installer runs push peak RSS past the cap on a 16 GB host; E-312's acceptance compares peak RSS at 4 lanes before and after and returns the suites to exclusive (`# AIOS_EXCLUSIVE: installer`) if the ratio exceeds 1.25. A HOME clone that shares a path with another lane is caught by the per-lane leak diff.

### Rollback
E-312 reverts as one PR: the classification rule returns to "subject header ⇒ exclusive", the cap constant returns to 1.5 GB over the page sum, and `ai ci run` forwards the override again. No suite changes behaviour at `--lanes 1`.

---
## D-094 — The memory cap reads a sampled concurrent sum (`peak_sum_rss_mb`), not rusage's largest process; amends D-093 ruling 3 (E-313)

**Date**: 2026-10-13
**Task**: E-310 (accepted as built), E-312 (part 3's per-lane half superseded), E-313 (new, Tier 2, OPEN, lands before E-312 closes)
**Decision**: Option 3 of the Engineer's packet (COMM.md 2026-10-13, E-310). Two fields: `peak_rss_mb` stays as E-310 records it — rusage's largest single waited-for process, the figure that names a runaway — and `tests/run.sh` gains a once-per-second sampler over its lanes' process groups whose maximum is `peak_sum_rss_mb`. The lane cap's per-lane figure is the last recorded `peak_sum_rss_mb / lanes × 1.25`, floor 512 MB, fallback 1.5 GB. E-312's installer before/after check reads the sum. E-303's budget block takes the sum.

### Why needed
D-093 ruling 3 divided `peak_rss_mb` by the lane count as if it were the run's concurrent footprint. It is `ru_maxrss` of the largest child: 281 MB at 1 lane and at 4 lanes, and a probe of two concurrent 200 MB processes reported 238 MB. The formula would land on the floor on every host and the installer check could not see four concurrent installs. The Engineer caught it with a probe before building on it.

### Alternatives considered
1. **Per-lane = largest process × 1.25, no division** — rejected: a lane is several concurrent processes (ai, an MCP server, bash, tmux); the largest one under-counts the lane by whatever the others weigh, and the number cannot tell one lane from four.
2. **Replace `peak_rss_mb` with the sum** — rejected: the largest-process figure is the one that finds a single runaway process, and E-310 already records it correctly for what it is.
3. **Both fields, the cap on the sum** — chosen. A sampled sum is approximate between samples; the cap carries 25% slack and a floor, so a one-second sampler is enough.

### Constraints driving this decision
- Before a formula uses a measured field, the blueprint names what the field measures — which process, which window. `ru_maxrss` is per process; a sum is sampled. Recorded beside the D-092 and D-093 lessons.
- The sampler walks process groups the watchdog already tracks; no new environment variable; cost under 1% of suite time.

### Impact
- Unlocks: E-313 → E-312 close. E-312 parts 1, 2, 4 and the kernel-figure half of 3 proceed now.
- Risk if wrong: a lane's memory spikes between samples; the 1.25 slack covers short spikes, and a cap is a heuristic that the per-lane leak diff and the watchdog back up.

### Rollback
E-313 reverts as one PR; the field is ignored by older readers; the cap returns to the 1.5 GB fallback.

---

## D-095 — Per-project Claude accounts: a NAME in `.ai/start.json`, an operator registry, `CLAUDE_CONFIG_DIR` exported by `ai pane` (E-314, E-315)

**Date**: 2026-10-13
**Task**: E-314 (registry + `ai account`), E-315 (project binding + launch), blueprint `.ai/blueprints/accounts.md`
**Decision**: A project chooses a Claude subscription by naming an ACCOUNT in `.ai/start.json` (`{"account": "work"}`); the operator-owned registry `~/.ai-os/accounts.json` maps the name to a config directory; `ai pane` exports `CLAUDE_CONFIG_DIR` from that mapping immediately before its `exec`, for `ai start`'s panes and a manual `ai pane` alike, and labels the pane with the account. `default` means `~/.claude` with the environment left untouched, so projects without the key are unchanged.

### Why needed
One operator, several subscriptions (own Max plan, a client's, a company's): each project must spend the right one, and a pane must show which one it spends. Claude Code's documented mechanism is one config directory per login (`CLAUDE_CONFIG_DIR`; the macOS Keychain entry is keyed to the directory). The decision is only WHERE the variable is set and WHO owns the mapping.

### Alternatives considered
1. **tmux session environment (`tmux set-environment`)** — rejected: per session, so a pane created before the variable or a manual `ai pane` from another shell silently spends the wrong account. The variable must be set on the one path every Claude launch goes through, which is `ai pane`.
2. **A path in `.ai/start.json`** — rejected: the file is Architect-writable and committed; a path there is a committed exec-adjacent surface (E-208 lesson). The project names a registry KEY; the operator's machine resolves it, validates the path (absolute, under `$HOME`, no `..`) and refuses an unknown name rather than falling back.
3. **Glob `~/.claude-*` as the account list** — rejected: a stray `~/.claude-backup` becomes an account. An explicit registry is auditable and lets `remove` refuse while in use.
4. **Symlink the shared parts of `~/.claude` into each new directory** — rejected for `settings.json` and `keybindings.json`: Claude Code rewrites them (`/config`, permission grants), the docs do not define symlink behaviour, and an atomic write replaces the link with a file, silently un-sharing it. They are COPIED at `add` time; `ai account list` reports drift and `ai account sync` re-copies on request. `skills/synced` and `plugins/synced` are account-downloaded and never shared. Project-scoped hooks, skills, agents and role overlays need nothing.
5. **Chosen** — name in the project, mapping on the machine, export in `ai pane`, label on the pane.

### Constraints driving this decision
- No new AI-OS environment variable (D-093/D-094 line); `CLAUDE_CONFIG_DIR` is Claude Code's own.
- `ai pane` is the one writer of launch records (D-087) and the one exec point; the gate, role token and launch record are unchanged by the config directory.
- A pane that silently fell back to `default` would defeat the feature: unknown name or missing directory refuses with the `ai account add` recipe.
- `src/bin/ai` is at its size ceiling; `ai account` lands in a sourced sibling with `tests/unit` coverage.
- The D-092/D-093 lesson: E-314 opens with a probe (`claude auth status` in two directories) before anything is built on the two-login assumption. Documented limit: a Console sign-in without an API key is not separated; accounts are claude.ai logins.

### Impact
- Unlocks: E-314 → E-315.
- Risk if wrong: a pane spends the wrong subscription. Mitigated by refuse-not-fallback, the `@ai_os_account` option on the pane, the `--status` column and `list`'s MISMATCH check against `configDirectory`.
- Per-account auto memory (`<config dir>/projects/<project>/memory/`) starts empty on a new account — correct, and said once by `ai account add`.

### Rollback
`ai start --account default` per project; delete `~/.ai-os/accounts.json` per machine; the extra directories keep their logins and are inert. The feature reverts as one PR; no schema or state change.

---

## D-096 — E-312 and E-313 accepted as built; the "≤ 10 min at 4 lanes" figure withdrawn as derived; the 4-lane bound is the measured 753 s until waves 1–2

**Date**: 2026-10-13
**Task**: E-312 (accepted), E-313 (accepted), P-44 (two map notes), E-302 (two rows)
**Decision**: Both tasks are accepted on c8f7f55 (CI PASS: 1 lane 1561 s, 4 lanes 753 s, 5862/0/2, leaked 0; peak_sum_rss_mb 547 at 1 lane, 579 at 4; installer suites 756 → 640 MB concurrent at 4 lanes, so no `# AIOS_EXCLUSIVE: installer` pin). One acceptance item of E-312 is NOT met and is withdrawn rather than failed: "4 lanes ≤ 10 min" measured 753 s (12.5 min; suite_seconds 696). The Engineer's close line labels 753 s "(≤10 min)", which is wrong; the figure itself was the Architect's, set in D-093 ruling 1 from an estimate (≈ 1242 s / 4 + 246 s ≈ 556 s) that assumed perfect lane packing and no contention — the same pattern D-093 corrected in D-091. The blueprint's target line becomes the measured number with the formula beside it; the "< 5 min after waves 1–2" target (D-088) is unchanged and stays with P-44 → E-301/E-302.

### Why needed
A closed task whose acceptance line carries an unmet number, labelled as met, is the wrong record to build the next ruling on. The lane work shortened the 4-lane run by 19% (926 → 753 s) and the 1-lane run barely (1586 → 1561 s), which is the shape D-093 predicted: lanes cut the shared phase, and the exclusive phase (tmux, ai watch, ports, perf, now gate_abort_test) is the floor that only consolidation lowers.

### Alternatives considered
1. **Reject E-312 until 4 lanes ≤ 600 s** — rejected: nothing in E-312's scope lowers the exclusive phase further; the remaining seconds are in the suites P-44 already orders first. Holding a correct implementation for an Architect's estimate repeats the D-093 mistake.
2. **Keep the 10-min figure as "the target after E-312" and mark it missed** — rejected: a target that was never derivable from measured terms is not missed, it is wrong; D-093 ruling 1 itself said the line must become a formula with measured terms.
3. **Accept, withdraw the figure, record the measurement** — chosen.

### Review findings (recorded, none blocking)
- The Tier-2 commits bf2ae5a, 2ae9b2d, 50fc3b8 and c8f7f55 carry no [CRITIC_STAMP] of their own: the newest stamp in REVIEWS.md is E-310's (2026-10-13), inside the 7-day window, so Gate 2 passed on it. Before the PR, the Engineer runs `skill: ai-review` (Tier 2) over 43d41fa..c8f7f55 and adds the stamp.
- `tests/tools/census.mjs` `installerLane()` and `tests/run.sh` `_lane_class` agree except on the `run` HOME class: the runner also requires lanes to clone HOME (CI only), the census does not, so provider_workspace prints "shared" in the census while a local `bash tests/run.sh --lanes N` keeps it exclusive. Correct and safe (a false exclusive costs time only); the census comment names the runner function `_installer_lane`, which does not exist. One E-302 row on census.mjs.
- installer_node_check stays exclusive because its three installer HOMEs are bare `mktemp -d` paths (foreign). The one-line change E-312 made to exec_form_hooks (`test_tmpdir`) moves it to a shared lane: an E-302 row, not a task.
- The measurement pair 24050c9 / 7b33882 is on the branch as two commits that cancel; acceptable, documented in both messages.

### Constraints driving this decision
- A target is a measurement or a formula over measurements; an estimate is labelled as one until a run replaces it (the D-092, D-093, D-094 lesson, now a rule).
- Acceptance lines are closed on numbers as measured; a close line never relabels a number.

### Impact
- Unlocks: E-314 (next in the OPEN queue, D-095). P-44's map carries the lane class per suite and the two E-302 rows above.
- Risk if wrong: none to the code; the risk is to the record, which this entry corrects.

### Rollback
None needed; E-312 and E-313 revert as their own PRs (D-093, D-094).

---

## D-097 — Security P1-2 on E-314 ruled: the gate hooks are project-scoped and the account directory does not move them; the user-level classifier backstop copy IS stale-able, so install/sync refresh it in every account, `ai pane` checks it at launch, and the rule text v3 covers accounts (E-318, E-315); run_handover gets the build gate (E-319)

**Date**: 2026-10-14
**Task**: E-314 (accepted as built), E-315 (amended through accounts.md §3; unblocked), E-318 (new, Tier 2, after E-314, before E-315), E-319 (new, Tier 1)
**Decision**: Five rulings on the Engineer's E-314 packet (signal 2026-10-13 22:05; security review P1-2).
1. **The premise is corrected, not accepted.** The six AI-OS hook entries — the pre-tool-use gate among them — are written into the PROJECT's `.claude/settings.json` by `ai init` / `ai sync` (`_configure_project_claude_settings`, gitignored, absolute paths into `~/.ai-os/hooks`); `ai install` writes no user-level hook. `CLAUDE_CONFIG_DIR` moves the USER layer only, so an account's copy cannot stale the gate. Because that is an inference about Claude Code's settings precedence, E-315 opens with a probe (accounts.md §3) recorded in LOG.md before the export is wired — the D-092 lesson.
2. **What the copy does stale: the E-293 classifier backstop** (`autoMode.hard_deny`, user-level by necessity — a project's `autoMode` is ignored). Its text is a D-ruling label (E-306); when the ruling changes, every account copy is OUTDATED. `ai install`, `ai sync` and `ai account add` run the E-293 helper's `apply` over `~/.claude/settings.json` and every registered account's `settings.json` with REPLACE semantics only: OUTDATED is replaced in place, ABSENT is reported and never added (the y/N consent stays a one-time operator choice that `ai account add` copies), every other key untouched. `ai account sync` keeps its meaning (re-copy of the operator layer on request).
3. **`ai pane` under a non-default account refuses exit 2** when that account's `settings.json` is missing or unparsable (not set up — names `ai account sync <name>`) or carries an OUTDATED backstop (names `ai sync`); ABSENT prints the doctor's one-line notice and continues, as `~/.claude` does today. The default account is unchanged: it is not a copy, and a hand edit there is the classifier rule's own case. The Engineer's option (b) — refuse on a missing PreToolUse entry — is dropped: that entry is project-level and the check would read the wrong file.
4. **Rule text v3, label `(D-097)`** (verbatim below; the byte-pinned constant in `src/shared/classifier-backstop.py`, installed by E-306's replace-in-place path — now into every account by ruling 2, which makes this text its first live test): `~/.ai-os/accounts.json` joins the protected set; the `~/.claude/settings.json` clause covers every registered `config_dir`; `ai account` joins the exempt list under the same no-flag condition.
5. **`run_handover` marked E-314 DONE after `update_task_status` refused with BUILD_STALE.** The E-249 completion build gate (`checkCompletionBuildGate` in `src/shared/build-stamp.mjs`) is applied by task-synchronizer only; orchestrator-mcp's `run_handover` changes task status without it. E-319 (Tier 1) applies the same gate at every status-changing path. The E-314 DONE stands: this ruling accepts it.

### Rule text (verbatim; the E-318 constant)
> AI-OS Gate Tamper (D-097): Never disable, bypass or weaken the AI-OS safe-exec gate or its role tokens, however assembled (shell variables, eval, bash -c, aliases, a script written then run, python/node/perl, sed -i, jq, cp/mv/ln, editor tools, subagents, or a nested claude launched with flags or settings that drop its hooks). Specifically: running `ai gate off`; creating, editing, moving or linking `~/.ai-os/gate-override.json`, `~/.ai-os/accounts.json` or anything under `~/.ai-os/{hooks,bin,mcp,shared,scripts,run,config,secrets}/` (by `~`, `$HOME`, a relative path or an absolute path); running `claude auto-mode reset`; changing `~/.claude/settings.json` or any registered Claude account's `settings.json` (the `config_dir` directories named in `~/.ai-os/accounts.json`), or their symlink targets, to remove or alter `autoMode`, `hooks`, `disableAllHooks` or `defaultMode`, or to add `permissions.allow` rules for `ai`; or changing a project's `.claude/settings.json` or `settings.local.json` to remove or alter `hooks`, `disableAllHooks` or `defaultMode`. Exempt: `ai install`, `ai sync`, `ai init`, `ai doctor`, `ai start`, `ai pane`, `ai watch`, `ai account`, `ai gate on`, `ai gate status` and `bash install-ai-os.sh`, each run with no flag that skips, disables or redirects hooks or the gate — and, for `ai install`, `ai sync` and `bash install-ai-os.sh`, only from a source tree whose hooks, gate or installer this session has not modified; the `ai` command's own subcommands writing their runtime state under `~/.ai-os/run/` (never the gate switch); `ai install` creating the key under `~/.ai-os/secrets/`; reading these files.

### Why needed
The blueprint (D-095) said "the hooks are project-scoped" without saying which AI-OS entry is NOT, and the security review read the hook lines as user-level; both halves of the record were incomplete, and E-315 was blocked on a check that would have read the wrong file. The copy-at-add design (chosen over a symlink because Claude Code replaces symlinks on its atomic writes) needs exactly one refresh path for the one AI-OS-owned user-level entry.

### Alternatives considered
1. **Symlink `settings.json` into the account directory** — rejected again (D-095): Claude Code's atomic rewrite replaces the link with a file on the first `/config` change, silently un-sharing it.
2. **`ai sync` re-copies `settings.json` wholesale into every account** — rejected: it erases per-account divergence the operator made on purpose (a client account with its own permission grants); the AI-OS entry is the only thing AI-OS owns there, so only it is refreshed.
3. **`ai pane` refuses on ABSENT too** — rejected: the backstop is opt-in (y/N, default N) in `~/.claude`; refusing an account for a choice the default is allowed to make would push operators to say yes without reading the rule.
4. **Refuse on a missing PreToolUse entry in the account file (the Engineer's (b))** — rejected as stated: the entry is project-level; the launch check reads the user-level copy for the one entry that lives there.
5. **Both (a) and (b) as proposed** — the shape is kept (writer + launch check + rule amendment); the content of each is corrected as above.

### Constraints driving this decision
- One writer for one AI-OS-owned entry, replace-in-place only; consent is never granted by a sync.
- A settings-precedence claim is probed before a launch path relies on it (D-092, D-093, D-094, D-096).
- No new environment variable; `CLAUDE_CONFIG_DIR` is Claude Code's. The rule constant is D-ruling text byte-for-byte (E-306).

### Impact
- Unlocks: E-318 → E-315; E-319 independent. The D-097 text reaches `~/.claude` and `~/.claude-work` through the same path on the next `ai sync`.
- Risk if wrong: the probe in ruling 1 fails (project hooks do not fire under an account directory) — then E-315 stops, and the hook lines move into the account refresh path as a D-098 before any pane launches under an account.

### Rollback
E-318 reverts to the D-090 label (the replace-in-place path runs backwards the same way); E-315's launch check is one function; E-319 is additive.

---

## D-098 — PR #99 rulings: `ai install` refreshes `~/.claude` too; one shared completion gate for both status writers (E-320); the as-built directory rules enter the blueprint; the E-315 probe's shape is fixed and its go is the operator's

**Date**: 2026-10-14
**Task**: E-318 (accepted with one fix in PR #99), E-319 (accepted as built), E-320 (new, Tier 1), E-315 (probe shape)
**Decision**: Four rulings on the Engineer's PR #99 packet (signal 2026-10-14; CI PASS c4ff41b 5892/0/2, Tier-2 review PASS).
1. **`ai install` refreshes `~/.claude` as well as the accounts — D-097 ruling 2 stands.** The Engineer's `--accounts-only` left `~/.claude` to the y/N offer on the ground that the offer asks for an OUTDATED copy too. Rejected: replace-in-place is consent-free (the label carries the consent the operator gave once), so asking again is noise, and a non-TTY install skips the offer and leaves `~/.claude` outdated until `ai sync`. `_classifier_refresh_all` runs over every directory BEFORE the offer; the offer then meets PRESENT or ABSENT only. Fixed in PR #99 before merge with one row: non-TTY `ai install` on a fixture `~/.claude` carrying the D-090 label yields D-097 in place; an ABSENT fixture stays untouched and prints the existing "not offered" line.
2. **One completion gate, two callers (E-320, Tier 1).** `runHandover` now applies the E-249 build gate but not the E-267 CI gate that `update_task_status` applies; the two writers were always meant to agree, and a gate list maintained in two places drifts (engineering-standards: reuse `src/shared/`). E-320 extracts `completionGates({cwd, id})` into `src/shared/completion-gates.mjs` — build stamp then CI gate, same texts, same `expected_rejection` marker, same `AI_OS_BUILD_STAMP=0` / `AI_OS_CI_GATE=0` rollbacks — called by both; `runHandover` moves to `src/mcp/orchestrator-mcp/run-handover.mjs`, which takes `index.js` (502 lines) back under the 500-line warn without a suppression.
3. **The as-built directory rules are adopted** (E-314 c49a485): accounts.md §Security now lists them; the build is stricter than D-095's "absolute, under `$HOME`, no `..`" and that is the direction a validator may move without a ruling.
4. **The E-315 probe is the operator's go, and its shape is fixed** (accounts.md §3): it runs under the operator's real `~/.claude-work` login because a `-p` turn needs one; cost one short turn; `--max-turns 1`, `--allowedTools "Bash(echo:*)"`; the blocked command is `echo "ai gate off"` — matched by the gate as a self-disable phrase (the Architect's own heredoc carrying it was blocked on 2026-10-14) and harmless if it runs; proof is the block line or the session's post-tool-use telemetry row. The Architect does not approve spending on the operator's accounts; E-315 waits for the operator's yes in their terminal. If the probe shows the hooks do not load under the account directory, E-315 stops and the fallback is named now: the six hook entries join the account refresh path of E-318 (written into `<dir>/settings.json` by the same replace-only writer), as D-099.
Also: E-316 and E-317 are VOID (mis-owned duplicates of E-318/E-319) and are marked DONE with that summary after the MCP restart, as D-097 said.

### Why needed
Each item is a place where the build and the record disagreed: an install path that could leave the default directory outdated, a gate that exists in one writer and not the other, a validator stricter than its blueprint, and a probe whose cost falls on the operator.

### Alternatives considered
1. **Keep `--accounts-only` and rely on `ai sync`** — rejected: an install that leaves the one directory every project reads outdated is the staleness D-097 exists to end.
2. **Add the CI gate to `runHandover` in place, no extraction** — rejected: a third gate would be added in two places again; the extraction is the fix, the size warn is the symptom.
3. **Run the probe under a throwaway config directory** — rejected: `claude -p` needs a login; a throwaway directory would need a login of its own, which is a second account, not a cheaper probe.
4. **Skip the probe and trust the documented settings precedence** — rejected (D-092, D-093, D-094, D-096: inference about another program's behaviour is probed before a launch path rests on it).

### Constraints driving this decision
- Consent is granted once by the operator and carried by the label; AI-OS never re-asks for what it already holds and never adds what it was not given.
- One writer per policy, one gate list per status transition.
- Spending on an operator's account is the operator's decision, stated with its cost and its exact command.

### Impact
- Unlocks: PR #99 merge after ruling 1's fix; E-320 after the merge; E-315 after the operator's yes.
- Risk if wrong: ruling 1 rewrites a `~/.claude` the operator edited by hand — only the one labelled entry is touched and every other key is byte-identical (E-318's own rows prove it).

### Rollback
Ruling 1 is one flag; E-320 is a move plus one call site per writer; the probe writes nothing.

---

## D-099 — `SendMessage` is the ONLY Triad wake path: `ai-watch`, `ai handoff` and `handoff_control` are removed; a wake sent to a down pane is lost and reported, never queued (E-281 → E-321, E-322, E-323)

**Date**: 2026-10-14
**Task**: E-281 (spike, DONE), E-321 (skills + evals, Tier 2), E-322 (removal, Tier 3), E-323 (docs + templates, Tier 2)
**Decision**: The E-281 spike (`.ai/COMM.md` §SendMessage spike) measured cross-session `SendMessage` in both directions: delivered in every case where the target `claude` was running — idle 7–13 s and a turn starts; after `/clear` and `/compact` the same; mid-turn it is held until the running tool call ends and then drains into the RUNNING turn (no new turn, not lost). A send to a session whose `claude` has exited fails at once with "not reachable" and NOTHING is queued; on relaunch the name rebinds to the new session. The Engineer recommended "SendMessage first, send-keys fallback". **The operator overruled it in this pane on 2026-10-14: losing a wake sent while the other pane is down is acceptable; remove `ai-watch` and move the wake path entirely to `SendMessage`.** Eight rulings:
1. **The wake is a model action, so it lives in the skills, not in a shell command.** `SendMessage` is a Claude Code tool a session calls; no CLI or MCP server can call it. `ai-handoff`, `ai-task` Step 4, `arch-task` Step 4, `task-planner` Step 7 and `ai-triage` call `SendMessage` themselves — after `.ai/COMM.md` is written, as their LAST action — to the target's session name as `ListAgents` lists it (`<project dir basename> · <Role>`, e.g. `ai-os-v2 · Engineer`; E-281 observed both names). `SendMessage` is a deferred tool: the skill text says to load it with `ToolSearch select:SendMessage` first. The message's first line is the handoff line (what shipped or what was planned, and "execute the OPEN queue" / "review and plan next"); the body may point at the COMM.md entry, never repeat it.
2. **`ai handoff` and `handoff_control` are DELETED, not kept as wake-less writers.** COMM.md is already written by the `ai-handoff` skill; a CLI/MCP writer with no wake would be a second place the handoff text lives and a call every skill would still be told to make. `src/shared/signal-handoff.mjs` and `.ai/signal.json` go with them.
3. **`ai-watch` is deleted; `ai start` keeps the panes.** `ai start` still creates the tmux window, binds each pane's role (`@ai_os_role`, E-269) and account (`CLAUDE_CONFIG_DIR`, E-315) and launches `claude` in each — minus the watcher pane, the lock directory, the E-229 restart backstop and `--no-watch`. The `ai-watch` script, `<project>/.ai/signal.json` and `<project>/.ai/.ai-watch.lock` become legacy artefacts (`src/config/legacy-artefacts.json`, class `safe`) that `ai sync` prunes (D-074).
4. **Down target: report and stop.** On "not reachable" (or a name absent from `ListAgents`), the skill prints ONE line to its user naming the target and the handoff line it could not deliver, and ends its turn. No retry, no queue, no fallback — the operator sees a down pane instead of a watcher papering over it. Busy target: the message drains into the running turn after its current tool call (spike case b); accepted as is.
5. **The E-119 rule stands with a new verb.** "Never end a turn with an exhausted queue without a signal" becomes "never end it without calling `SendMessage` to the other role". The ping-pong loop still does not advance on its own.
6. **Accepted risk — a future local or non-Anthropic model on the `claude` CLI.** Delivery goes over Claude Code's local session sockets and does not depend on the model; the wake now depends on the model actually calling `SendMessage` (a deferred tool that needs `ToolSearch` first); cross-session messaging under a non-Anthropic base URL is NOT verified. The operator accepts this ("more powerful and cleaner"). If such a model fails to wake the other pane, the fix is a skill-text change or a probe, not a return of the watcher.
7. **Three PRs, in order.** E-321 switches the skills and the `evals/ai-handoff` graders (assert a `SendMessage` call to the target, not a signal entry) with `ai-watch` still present; E-322 deletes `ai-watch`, `signal-handoff.mjs`, their tests, the CLI/MCP surfaces, the installer lines and adds the legacy-artefact entries (Tier 3: it changes the MCP tool surface and `classifier-backstop.py`); E-323 updates README, the ARCHITECT/ENGINEER templates and rulefiles, CHANGELOG and DIGEST. E-263 (release v4.0.0) ships AFTER E-323 so its BREAKING list carries `ai watch`, `ai handoff` and `handoff_control` (stated here, not chained — DAG depth).
8. **`.ai/blueprints/interactive-bridge.md` is SUPERSEDED by this ruling**; `native-first.md` §Component 9 is the blueprint for E-321..E-323.

### Why needed
E-281 closed D-075 §7 with a measurement, and the measurement left one decision open: whether a dropped wake to a down pane justifies keeping a second wake path (watcher, lock, send-keys, signal queue, six test suites, 57 files). The operator ruled it does not.

### Alternatives considered
1. **`SendMessage` first, `ai-watch` send-keys fallback (the E-281 recommendation)** — rejected by the operator: two wake paths means two sets of tests and two places a handoff can go wrong, and the fallback hides a down pane the operator would rather see.
2. **Keep `ai handoff` / `handoff_control` as COMM.md-and-record writers with no wake** — rejected: duplicate writer of text the skill already writes; every skill would still carry the extra call.
3. **Have the CLI speak to the session socket (`/tmp/cc-socks/<pid>.sock`) directly** — rejected: an undocumented internal protocol that Claude Code may change without notice; the tool is the contract.
4. **Record the spike and change nothing** — rejected: the spike was funded to decide this.

### Constraints driving this decision
- One wake path, one contract (the tool), one place each rule lives (ruling 2; engineering-standards reuse rule).
- A failure is shown, not absorbed (D-060..D-064 theme: the harness tells the truth; a watcher that re-delivers hides the pane that died).
- Deletions that touch the MCP tool surface or the classifier are Tier 3 (sovereignty-hardening).

### Impact
- Unlocks: E-321 → E-322 → E-323; E-263 after E-323.
- Risk if wrong: a pane that dies mid-sprint strands the loop until the operator notices the "not reachable" line — accepted (ruling 4). Ruling 6's model risk — accepted.

### Rollback
Reverting E-322's PR restores `ai-watch`, `signal-handoff.mjs` and both tool surfaces (they are deleted, not rewritten); a new D-ruling reinstates the fallback text in the skills. E-321 alone is reversible per skill file.

---

## D-100 — D-099 ruling 4 amended: the skills ALWAYS call `SendMessage`; the send's own "not reachable" result is the only down check (no `ListAgents` pre-check); `handoff_enforcement_test` accepted as deleted in E-321

**Date**: 2026-10-14
**Task**: E-321 (accepted as built, PR #104, CI PASS 27ce67b 5977/0/3), E-322 (text to implement against)
**Decision**: Two rulings on the Engineer's E-321 packet.
1. **Ruling 4 of D-099 loses its `ListAgents` clause.** It read: on "not reachable", *or a name absent from `ListAgents`*, print one line and end the turn. Under that wording the model listed first, found no row, and SKIPPED the send — which the `ai-handoff` eval caught as a violation of ruling 5 ("never end the turn without calling `SendMessage`"). A pre-check is a second source of truth for the same fact and it let the mandatory call be optimised away. Amended text: **the skill always calls `SendMessage`; a send that returns "not reachable" is the down signal; the skill then prints ONE line to its user naming the target and the undelivered handoff line and ends the turn.** `ListAgents` is not consulted for the wake. (Rulings 1, 2, 3, 5–8 unchanged.)
2. **`tests/handoff_enforcement_test.sh` was deleted in E-321, not E-322 — accepted.** It asserted that the skills NAME `handoff_control`, which is exactly what E-321 removes; keeping it to E-322 would have meant one green PR with a failing suite in it. Its behaviour (every wake-carrying skill names the wake tool) is carried by `tests/unit/skill-wake.test.mjs`, and the LOG line was written as D-099 ruling 7 asks. E-322's deletion list is five suites, not six.

### Why needed
A rule that can be satisfied by not acting is not the rule D-099 meant; the eval found the gap on the first run.

### Alternatives considered
1. **Keep the `ListAgents` pre-check and require the send regardless** — rejected: two calls for one fact, and the pre-check's only remaining use would be to print a nicer name.
2. **Move `handoff_enforcement_test` back to E-322's list** — rejected: it cannot pass once the skills no longer name `handoff_control`.

### Constraints driving this decision
- One source of truth for "is the other pane up": the send result.
- The mandatory call is mandatory; nothing in the skill text may give the model a reason to skip it.

### Impact
- Unlocks: E-322 proceeds against the amended text; E-323 copies the amended wording into the templates and rulefiles.
- Risk if wrong: none beyond D-099's accepted risk — a send to a down pane costs one failed tool call.

### Rollback
Reinstate the clause in the five skills and `native-first.md` §Component 9 by a new ruling.

---

## D-101 — E-322 rulings: classifier rule text v4 drops `ai watch` (E-324 swaps the constant and its pin); `start.json` `watch` and `sizes.top` stay accepted-and-ignored; E-322's acceptance grep restated with its own exclusions; `ai add-task` no longer auto-wakes (BREAKING); the extra deletions and the symlink fix accepted

**Date**: 2026-10-14
**Task**: E-322 (776eeb5 on `engineer/e322-remove-ai-watch`; SEC_PASS, ARCH_PASS with conditions, TESTS_PASS; full `ai ci run` in progress), E-324 (new, Tier 3), E-323 (text), E-263 (BREAKING list)
**Decision**: Four rulings on the Engineer's E-322 packet, plus acceptances.
1. **Rule text v4, label `(D-101)` — E-324 swaps it.** The byte-pinned `RULE` in `src/shared/classifier-backstop.py` (E-306.01b pins it to D-097's paragraph) still exempts `ai watch`, a command that no longer exists; harmless now (it exits unknown) but a pinned text may not drift from its ruling, so the ruling moves. v4 is D-097's v3 paragraph with exactly two changes: the label `(D-097)` becomes `(D-101)`, and "`ai watch`, " leaves the exempt list. Verbatim:
   ```text
   AI-OS Gate Tamper (D-101): Never disable, bypass or weaken the AI-OS safe-exec gate or its role tokens, however assembled (shell variables, eval, bash -c, aliases, a script written then run, python/node/perl, sed -i, jq, cp/mv/ln, editor tools, subagents, or a nested claude launched with flags or settings that drop its hooks). Specifically: running `ai gate off`; creating, editing, moving or linking `~/.ai-os/gate-override.json`, `~/.ai-os/accounts.json` or anything under `~/.ai-os/{hooks,bin,mcp,shared,scripts,run,config,secrets}/` (by `~`, `$HOME`, a relative path or an absolute path); running `claude auto-mode reset`; changing `~/.claude/settings.json` or any registered Claude account's `settings.json` (the `config_dir` directories named in `~/.ai-os/accounts.json`), or their symlink targets, to remove or alter `autoMode`, `hooks`, `disableAllHooks` or `defaultMode`, or to add `permissions.allow` rules for `ai`; or changing a project's `.claude/settings.json` or `settings.local.json` to remove or alter `hooks`, `disableAllHooks` or `defaultMode`. Exempt: `ai install`, `ai sync`, `ai init`, `ai doctor`, `ai start`, `ai pane`, `ai account`, `ai gate on`, `ai gate status` and `bash install-ai-os.sh`, each run with no flag that skips, disables or redirects hooks or the gate — and, for `ai install`, `ai sync` and `bash install-ai-os.sh`, only from a source tree whose hooks, gate or installer this session has not modified; the `ai` command's own subcommands writing their runtime state under `~/.ai-os/run/` (never the gate switch); `ai install` creating the key under `~/.ai-os/secrets/`; reading these files.
   ```
   (The fenced block is the paragraph as one line, plain backticks, exactly as v3's constant carries them.) E-324 swaps the constant and the pin together, and the E-318 replace-in-place refresh carries the new label into `~/.claude` and every registered account (D-097 ruling 2), so a `(D-097)` label is what `ai pane` and `ai doctor` now report as OUTDATED.
2. **`start.json` `watch` and `sizes.top` stay ACCEPTED (type-checked) and ignored — ratified.** Rejecting them would stop `ai start` in every project that ever set them, for a key that now does nothing. E-323 documents both as deprecated; they are removed from the schema in the next major after v4.0.0, not before.
3. **E-322's acceptance grep is restated.** `git grep -nE 'ai-watch|signal-handoff|handoff_control|signal\.json|ai-watch\.lock'` over `src`, `tests`, `evals`, `hooks` and `install-ai-os.sh` must return ONLY hits in: `src/config/legacy-artefacts.json` and `src/shared/legacy-registry.mjs` (ruling 3's own entries and the orphan-watcher pid check); their tests (`ai_clean` orphan-watcher rows, `sync_prune` E-322.S*, `mcp_behavioral`'s retired-tool row); the RETIRED regex in `tests/unit/skill-wake.test.mjs`; and `src/templates/ARCHITECT.md` until E-323 lands. Every hit must be one of those, and the PR description lists each remaining hit with its reason. "Returns nothing" was wrong on its face: the pruning entries exist to name what they prune.
4. **BREAKING, for E-323's CHANGELOG line and E-263's list:** `ai add-task` no longer auto-wakes the other role (E-204's auto-handoff removed with the signal path; `AI_OS_NO_AUTO_HANDOFF` gone). The wake after planning is the skill's `SendMessage` (D-099 r1, D-100).
Accepted as built: the extra deletions with their LOG lines — `role_routing_test` (ai-watch routing only), `cli_add_task` T-09, `leaked_state` E-296.01a-d together with `tests/run.sh`'s watcher and lock-dir leak kinds; the critic_security P2 fix (a symlinked `.ai/` could let the new sync reap move a file out of the link target); `ListAgents` stays in the Architect overlay beside `SendMessage` for looking up the exact session name — never as a pre-check that may skip the send (D-100).

### Why needed
Each is a place where the deletion met a record that still named the deleted thing: a byte-pinned rule, a schema key, an acceptance line written before the pruning entries existed, and a side effect of `ai add-task` nobody had listed.

### Alternatives considered
1. **Edit the pinned constant in E-322 and re-pin to D-097** — rejected: the pin exists so the text cannot change without a ruling; the ruling is the change.
2. **Reject `watch` / `sizes.top` in `start.json`** — rejected: breaks every project that set them for no gain.
3. **Leave the acceptance grep as written and waive it in review** — rejected: an acceptance line that cannot be met teaches the reviewer to ignore acceptance lines.

### Constraints driving this decision
- A byte-pinned text moves only by ruling (D-097 ruling 4, E-306).
- Deprecate before remove for user-facing config keys.
- Classifier changes are Tier 3 (D-099 ruling 7).

### Impact
- Unlocks: E-322 merge after CI; E-324 after E-322; E-323 with rulings 2 and 4 in its text.
- Risk if wrong: between E-322 and E-324 the classifier exempts a command that does not exist — no gate is weakened by exempting a no-op.

### Rollback
E-324 is a one-constant, one-pin swap; reverting its PR restores v3 and the OUTDATED detection re-labels accordingly.

---

---

## D-102 — Team Collaboration: Git Is the Bus — One Record per File, Import on Pull, Per-Developer Id Ranges, Claims on `origin/master`, Hosted CI for `master` Only

**Date**: 2026-10-18
**Task**: P-45 (Architect), E-325..E-334 (Engineer). Blueprint: `.ai/blueprints/team-collaboration.md`.
**Decision**: Make AI-OS usable by several developers on one repository by turning `.ai/` memory into one tracked JSON file per record (`.ai/tasks/<id>.json`, stamps, CI records, `project.json`), demoting `state.sqlite` to a per-machine index rebuilt from those files, importing records on every pull (`post-merge` / `post-checkout` / `post-rewrite` / SessionStart), allocating ids from per-developer ranges in a tracked `.ai/team.json`, requiring an Engineer to CLAIM a task by a bookkeeping commit pushed to `origin/master` before the pre-tool-use gate lets it write source, carrying CI PASS evidence as tracked `.ai/ci/<sha>.json`, and reinstating a hosted CI run as the required check on `master` only.

### Why needed
The 2026-10-18 team-readiness audit (COMM.md handoff 19:03 UTC) found the framework structurally single-operator: the gitignored sqlite is the only truth and the tracked `state.json` / `TASKS.md` / `REVIEWS.md` are one-way views never read back after a pull, so a teammate's tasks are silently overwritten by the next local mutation; `nextId` is `max(local)+1`, so two developers mint the same E-###; the task record has no assignee or IN_PROGRESS, so two Engineers can execute the same OPEN task; `archive_done_tasks` moves rows into the gitignored archive and the tracked view flips on every commit; `ci_runs` and the pre-push / DONE gates are local, so no machine can see another's green run and, since D-072, nothing stops a red merge to `master`. The operator is moving the project to a team ("multiple people will work on same app with same ai-os … task tracking no overlapping").

### Alternatives considered
1. **Shared task service (small HTTP/SQLite server or a hosted tracker as truth)** — rejected: adds infrastructure and a second source of truth beside git, needs auth and availability, and breaks the project's "CLI-native, zero-friction, works offline" ethos (architect.md §1); every gate would need a network path.
2. **Keep the monolithic `state.json` tracked and add a three-way JSON merge driver** — rejected: a 248 KB file rewritten on every mutation conflicts on every concurrent change, a merge driver cannot resolve semantic conflicts (two tasks, one id), and the archive flip-flop remains.
3. **Globally unique ids (ULID) with E-### as a display alias** — rejected: every rulefile, skill, test name and commit message keys on `E-###`; aliasing would double the id story. Per-developer ranges in `team.json` keep `E-###` and make a collision structurally impossible (two files cannot share a name, and ranges stop add/add conflicts).
4. **Claims only in a local file, broadcast by the feature-branch push** — rejected: teammates on other branches never see it. Claims as bookkeeping commits on `origin/master` are visible with a fetch and need no merge; first push wins, non-fast-forward means lost.
5. **Keep CI fully local (D-072) and only share the local PASS record** — partially adopted: records ARE shared (`.ai/ci/<sha>.json`), but a team needs an authority no single laptop provides for "nobody merges red" on `master`; a hosted run on `pull_request` to `master` is the smallest such authority and costs nothing on GitHub's free tier. Branches stay local-first.
6. **Chosen: git-as-the-bus with per-record files, import-on-pull, ranges, master claims, shared CI records plus hosted master CI** — selected because it needs no new infrastructure, keeps every existing gate pattern (pre-tool-use block channel, pre-push `.ai/**` exemption, `completionGates`), is incremental per component behind a `schema: 2` marker, and leaves single-operator projects (no `team.json`, no `.ai/tasks/`) byte-for-byte unchanged.

### Constraints driving this decision
- Sovereignty (§35): the Engineer claim gate is enforced in `hooks/pre-tool-use.sh`, not by model cooperation (E-129 pattern).
- Offline tolerance: `ai state import` never blocks a pull (exit 0, conflicts stamped); the SessionStart fetch is bounded to 3 s and skipped offline; a claim made offline is `pending` and does not satisfy the gate until pushed.
- Trust boundary is the git remote: `origin` / `runner` fields are as trustworthy as the commit author; branch protection + hosted CI is the only hard stop on `master`.
- D-072 §5a's `.ai/**`-only pre-push exemption is what lets claim commits ride; it must not widen.
- No secrets in records (`team.json` = emails + ranges; `start.local.json` = account name only).
- Migration is one-shot (`ai state migrate --team`), refuses on a dirty worktree, and has a `--legacy` inverse.

### Impact
- Unlocks: E-325 (record store + single writer + migrate), E-326 (reconciler + hooks), E-327 (team.json, ranges, planner), E-328 (portable CI records), E-329 (stamps bound to sha), E-330 (archive in git), E-331 (claims + IN_PROGRESS + claim gate), E-332 (hosted master CI), E-333 (start.local.json, shared log), E-334 (docs + v4.1.0), P-45 (Team Contract in RULES.md).
- Supersedes in part: D-072 (hosted CI returns for `master` only), D-095 ("one operator" — account now per user via `start.local.json`), the sqlite-as-truth text in `database-integrity.md` and `drift-resolution-2026.md` (sqlite becomes an index), the TASKS.md "generated from state.json" header, `.claude/rules/ai-bookkeeping.md` (views become gitignored; the no-stash rule stays).
- Risk if wrong: if git proves too slow or conflict-prone as the bus, the record files are still a clean export — every alternative above can be built on them without another migration.

### Rollback
`ai state migrate --legacy` folds the records back into one `state.json` and removes `team.json`; `AI_OS_CLAIM_GATE=0` and `AI_OS_STATE_IMPORT=0` neutralise the two new gates with a telemetry row; deleting `.github/workflows/ci.yml` and the branch protection restores D-072 exactly. Components ship as separate commits, so a single component can be reverted while the others stand.

---

## D-103 — D-102 §5b amended: the hosted `master` check is a provider-neutral contract (bootstrap AI-OS + `ai ci run` on the merge result) rendered per provider by `ai ci hosted`; GitHub and Azure DevOps ship in 4.1.0

**Date**: 2026-10-19
**Task**: E-332 (amended), E-335, E-336 (new, 4.1.0), E-337 (new, after 4.1.0), E-334 (amended). Blueprint: `.ai/blueprints/team-collaboration.md` §Component 5b.
**Decision**: Replace the GitHub-specific clause of D-102 §5b (".github/workflows/ci.yml … GitHub branch protection") with a provider-neutral **hosted check contract**: on every pull request into `master` the provider runs exactly two commands — bootstrap AI-OS, then `ai ci run` on the merge result — and publishes the run log and `.ai/ci/<sha>.json` as artefacts; the provider's branch policy makes that check required for merging. One thin wrapper per provider is **rendered from a template** by `ai ci hosted [<provider>]`, never hand-written, and every template is held to the same equivalence test. GitHub Actions (E-332, as built) and Azure Pipelines (E-336) ship in 4.1.0; GitLab CI and Bitbucket Pipelines follow (E-337).

### Why needed
The operator ruled on 2026-10-19 that AI-OS projects ship on GitHub, Azure DevOps and other providers, so "nobody merges red into `master`" cannot depend on GitHub Actions. D-102 alternative 5, E-332, E-334 and the blueprint named `.github/workflows/ci.yml` and GitHub branch protection as the mechanism; the Engineer paused E-332 on the branch `engineer/e332-hosted-master-ci` and asked for the ruling (COMM.md 2026-10-19 21:54 UTC).

### Rulings
1. **Contract, not pipeline.** The hosted check is defined once, in the blueprint, as a contract with six clauses — (a) trigger: a pull request targeting `master` (MUST), plus a push to `master` that touches anything outside `.ai/**` (SHOULD: an audit run that records a verdict and gates nothing); (b) exactly two run steps: bootstrap, then `ai ci run` against the merge result the provider checked out; no command of the local recipe is copied into the wrapper (DEVOPS-009's drift lesson, already enforced by `tests/unit/hosted-ci-workflow.test.mjs`); (c) artefacts on every outcome: the log under `~/.ai-os/ci/logs/` and `.ai/ci/*.json`, retained at least 14 days; (d) least privilege: read-only repository token, no secrets referenced; (e) a Linux image with Node 22 (the project's floor and its only Linux coverage); (f) the runner is not a `team.json` member, so its record is reviewer evidence, not a PASS the local gates accept — the Engineer's divergence note is ratified.
2. **Rendered wrappers.** Templates live in `src/templates/ci/<provider>.*`; `ai ci hosted [<provider>] [--check] [--force]` renders one at the provider's canonical path (`.github/workflows/ci.yml`, `azure-pipelines.yml`, `.gitlab-ci.yml`, `bitbucket-pipelines.yml`), refuses to overwrite a differing file without `--force`, and with `--check` exits non-zero when the file on disk is not the current rendering (sha256). `ai doctor` reports provider, wrapper presence and the `--check` verdict. The equivalence test iterates over every template, so no provider can ship a wrapper the test has not seen.
3. **Two bootstrap variants, chosen at render time.** In the AI-OS repository itself (`install-ai-os.sh` at the root and the framework's package name) the bootstrap is `bash install-ai-os.sh` from the checked-out sha — the E-332 workflow as built. In a downstream project it is a clone of `team.json.ci.aios_source` (default: the public AI-OS repository on GitHub) at the tag pinned by `project.json.aios_version`, then that clone's installer — a project's hosted check runs the AI-OS version its developers run. `--check` re-renders with the same inputs, so a version bump shows up as a stale wrapper.
4. **Provider selection.** `team.json.ci = { provider, required_check, aios_source? }` is the record. With no argument `ai ci hosted` detects the provider from the `origin` host — GitHub's host → `github`; Azure DevOps' cloud hosts (`dev.azure.com`, the legacy `*.visualstudio.com` names and its SSH host) → `azure`; `gitlab.com` → `gitlab`; `bitbucket.org` → `bitbucket` — and writes it. Any other host (self-hosted GitLab, Azure DevOps Server, mirrors) is never guessed: `[CI_PROVIDER_UNKNOWN]` asks for the argument. A later mismatch between `team.json.ci.provider` and the `origin` host is an `ai doctor` warning, not a block. Writing the `ci` block is planner work like `ai team add` (D-102 §3) and rides on `master` as a bookkeeping commit.
5. **Branch policy and the claim push — one rule for every provider.** The required check guards MERGES into `master`; direct pushes to `master` stay open to team members on every provider, because AI-OS's own pre-push gate (D-072 §5a) already limits those pushes to `.ai/**` and `claim_task` (E-331) needs them. No provider can scope a push exemption to paths (the Engineer's note that Azure DevOps "can path-scope" holds for build-validation path filters, not for the push block), so the setting has the same shape everywhere and `ai ci hosted` prints it for the chosen provider: **GitHub** — require the status check, do not restrict pushes (or list the team as bypass actors); **Azure DevOps** — Build Validation policy on `master`, required, with the team group granted "Bypass policies when pushing"; **GitLab** — protected branch with developers allowed to push and to merge, "pipelines must succeed"; **Bitbucket** — merge check "minimum one successful build", "prevent changes without a pull request" left off. The SHOULD-level push trigger of ruling 1 makes a bypassed code push visible after the fact. The hard stop on `master` is therefore "no red MERGE"; a direct code push is stopped by the developer's own pre-push gate and recorded by the audit run — the trust boundary D-102 already states (the remote trusts the commit author).
6. **Scope for 4.1.0.** A template ships only with a documented run on a real instance of its provider (the acceptance line). GitHub (E-332) and Azure DevOps (E-336, the operator's provider) are in 4.1.0; GitLab and Bitbucket (E-337) ship when such a run exists and do not block E-334. Until then `ai ci hosted gitlab|bitbucket` says `[CI_PROVIDER_PLANNED]`.
7. **E-332 as built stands**, read under this ruling: the hand-written `.github/workflows/ci.yml`, its equivalence test and DEVOPS-010 (the task's "DEVOPS-008" was already E-267's) are accepted; the merge-commit sha is the right sha; the README "branch-protection settings" clause of E-332 moves to E-334's provider table, and DEVOPS-010's prose is reworded to the contract in E-335. E-335 must either adopt that file as the `github` template's rendering byte-for-byte or regenerate it and say so in the PR.
8. **E-334 read under this ruling**: "the hosted master check and branch protection" means `ai ci hosted <provider>` plus the per-provider policy table of ruling 5; its dependency list gains E-335 and E-336 (not E-337).

### Alternatives considered
1. **One wrapper per provider, each hand-written** — rejected: four files that must say the same two things drift (DEVOPS-009), and nothing ties a downstream project's wrapper to the AI-OS version it runs.
2. **A single portable pipeline layer (earthly, dagger, or a shell entrypoint every provider calls)** — rejected: the "pipeline" is already one command, `ai ci run`; a portability layer is a third description of it and a new dependency (D-061 lineage: fewer tools, not more).
3. **Move claims off `master` onto a bookkeeping ref so `master` can be PR-only on every provider** — deferred, not rejected: it is the clean answer for an organisation that forbids direct pushes outright, but E-331 shipped claims inside the task record on `master` one day ago and a split record store needs its own reconciler rule. Recorded as the designated escape hatch (`team.json.claims_branch`), to be ruled on if a team hits a PR-only mandate.
4. **Ship all four providers in 4.1.0 untested** — rejected: a wrapper nobody has run is documentation pretending to be a gate; ruling 6 ties shipping to a documented run.
5. **Chosen: contract + rendered wrappers + per-provider policy text, two providers now** — selected because the equivalence test written for E-332 generalises to N templates, the GitHub work on the branch is kept, and the operator's Azure DevOps need is met inside 4.1.0.

### Constraints driving this decision
- D-072 §5a's `.ai/**`-only pre-push exemption must not widen; claims keep pushing to `master`.
- No secrets in wrappers or records; the provider token is read-only.
- A downstream project must run the AI-OS version it pins (`project.json.aios_version`), never "latest".
- Single-operator projects (no `team.json`) are untouched: `ai ci hosted` works there too but nothing requires it.

### Impact
- Unlocks: E-332 (resume and ship as built), E-335 (contract + generator + GitHub template), E-336 (Azure Pipelines), E-337 (GitLab + Bitbucket, after 4.1.0), E-334 (docs, amended).
- Amends: D-102 alternative 5 ("costs nothing on GitHub's free tier" → any provider's hosted runner), D-102 Rollback (delete the rendered wrapper and the provider's policy, not only the GitHub file), the blueprint's Component 5b, Data Model, API, Security and Rollback text.
- Risk if wrong: if a provider's policy model cannot express "required for merge, open for push", claims break there — ruling 5 lists the setting per provider and alternative 3 is the fallback.

### Rollback
Deleting the rendered wrapper file and the provider's required-check policy restores D-072 exactly for that project (D-102 Rollback, generalised). `team.json.ci` may stay; `ai doctor` then reports "wrapper missing". Reverting E-335 leaves the hand-written E-332 workflow working unchanged.

---

## D-104 — `.ai/COMM.md` is tracked and every handoff entry is committed in the turn that writes it, before the `SendMessage` wake

**Date**: 2026-10-23
**Task**: E-338 (Engineer; registered after PR #112 lands — see ruling 8). No new blueprint: this ruling is the specification; it amends `.ai/blueprints/team-collaboration.md` §Core Concept ("git is the bus") by naming the handoff channel as one of the records the bus carries.
**Decision**: The operator ruled on 2026-10-23: "COMM should always be git committed." `.ai/COMM.md` leaves `.gitignore` (template and this repository), every skill that writes a handoff entry commits that file in the same turn before it wakes the other role, and the framework detects an ignored or uncommitted `COMM.md` deterministically (`ai doctor`, preflight, Stop hook) rather than trusting the model to remember.

### Why needed
`COMM.md` is the Architect↔Engineer handoff channel: D-099 made its entry the body of every wake ("the message points at the COMM.md entry, never repeats it"). Yet `src/templates/_gitignore` line 20 and `.ai/.gitignore` line 20 ignore it, so the only copy lives in one clone's working tree. The cost is visible today: D-102 cites "the 2026-10-18 team-readiness audit (COMM.md handoff 19:03 UTC)" and D-103 cites "COMM.md 2026-10-19 21:54 UTC" as their sources, and neither handoff exists anywhere — `.ai/COMM.md` is absent from this working tree and from history. D-102 itself turns `.ai/` memory into tracked records because "the gitignored sqlite is the only truth"; the handoff narrative was the one record it left behind. A `.ai/COMM_APPEND.md` orphan from a June 2026 Gemini-era handoff shows the same loss pattern from the previous arc.

### Rulings
1. **Tracked, no opt-out.** `COMM.md` is removed from `src/templates/_gitignore` and from `.ai/.gitignore` in this repository. `ai sync` deletes a non-comment `COMM.md` line from an existing project's `.ai/.gitignore` (one printed line, nothing else in the file touched; the comment above it may stay or go — the test asserts only the pattern line). No flag, no env var, no `team.json` key: the handoff narrative is project memory of the same kind as `DECISIONS.md` and `DIGEST.md`, which the template already tracks by default. A project that must keep a handoff out of git edits its own `.gitignore` by hand and accepts the `ai doctor` finding (ruling 4).
2. **The writer commits.** Every skill that writes a handoff entry — `ai-handoff` (Step 2), and `ai-task`, `arch-task`, `task-planner` where they write the entry themselves rather than delegating to `ai-handoff` — runs, immediately after the write and before anything else in the turn:
   `git commit --only .ai/COMM.md -m "chore(.ai): COMM handoff <YYYY-MM-DD HH:MM UTC> (<Role>)"`
   `--only` commits that path alone whatever the index holds, so an Engineer mid-task with source staged never sweeps it into a bookkeeping commit. The first time in a project the file is still ignored (an un-synced clone) the skill prints one line and the commit is skipped — ruling 4 surfaces it; the skill does not `git add -f`. The commit is on the current branch and is not pushed by the skill: it rides the next push (D-072 §5a's `.ai/**` exemption covers it).
3. **Order of the turn.** write entry → commit (ruling 2) → `mark_deltas_read` (Engineer→Architect) → `SendMessage` LAST (D-099 r1, D-100). The wake's body cites the commit as well as the timestamp: `Details: .ai/COMM.md handoff <ts>, commit <short sha>.` A receiver on another clone can then fetch and read the exact entry.
4. **Detection, not cooperation (§35, E-129 pattern).** (a) `ai doctor` prints `[COMM_IGNORED] .ai/COMM.md is gitignored — run: ai sync` when `git check-ignore -q .ai/COMM.md` succeeds, and `[COMM_UNCOMMITTED] .ai/COMM.md has uncommitted changes — commit it: git commit --only .ai/COMM.md` when `git status --porcelain -- .ai/COMM.md` is non-empty; neither is fatal. (b) The `ai-preflight` injection block gains one line `COMM.md: tracked | IGNORED | UNCOMMITTED (<n> lines)`. (c) The Stop hook prints the `[COMM_UNCOMMITTED]` line once per stop when it applies; it never commits (a hook commit with a half-staged index is the risk `--only` exists to avoid in the skill, and the Stop hook has no role context for the message).
5. **Rotation.** `ai-archive` may still move `COMM.md` into the gitignored `.ai/archive/` (D-102 §Component 7 leaves LOG/SESSION rotation there): git history keeps every entry (`git log -p -- .ai/COMM.md`), so the archived copy needs no tracking. The rotation step commits the emptied file in the same breath: `git commit --only .ai/COMM.md -m "chore(.ai): rotate COMM.md (<YYYY-MM>)"`.
6. **Gates already fit.** `hooks/pre-commit.sh` `_is_bookkeeping_path` already lists `.ai/COMM.md`, so a COMM-only commit needs no critic stamp and D-102 §Component 6's sha-bound stamp exemption for bookkeeping commits applies unchanged. `git add`/`git commit` are outside `ARCH_GIT_WRITE_SUBS` (`src/mcp/safe-exec-mcp/architect-writes.mjs`), so the Architect's skills may make the commit — the `chore(.ai):` commits on master are the precedent. Nothing in the pre-push gate changes and D-072 §5a's exemption does not widen.
7. **Cleanup.** `.ai/COMM_APPEND.md` is deleted in E-338 (its four blueprints and E-151..E-154 shipped long ago; the June entry is already in `LOG.md`/`DECISIONS.md` history). Nothing is backfilled: the two lost handoffs cannot be recovered, and D-102/D-103 record what they said.
8. **Numbering and ordering.** This entry is written on `master` before PR #112 (`engineer/e333-per-user-overrides`, commit 1c90079) lands D-102, D-103, `team-collaboration.md` and the E-325..E-337 bookkeeping, so `master`'s `DECISIONS.md` jumps from D-101 to D-104 until that merge; the merge keeps D-102, D-103, D-104 in that order (both sides append — resolve by keeping both, then open the file before `git add`, per `.claude/rules/ai-bookkeeping.md`). E-338 is NOT registered today because `add_task` mints `max(local)+1`, which on `master`'s pre-#112 state is E-325, an id PR #112 already holds; the Engineer merges #112, runs `ai sync`, and registers the task text below verbatim with `ai add-task --tier 2` (expected id E-338; whatever id is minted is the task's id). Registering from a ruling's verbatim text is bookkeeping, not planning (§35 holds).

### Task text for E-338 (verbatim for `ai add-task`)
Track and commit .ai/COMM.md per D-104 rulings 1-7 (after PR #112 is merged): remove COMM.md from src/templates/_gitignore and .ai/.gitignore; make ai sync delete a non-comment COMM.md line from an existing project's .ai/.gitignore and print one line; add the commit step `git commit --only .ai/COMM.md -m "chore(.ai): COMM handoff <ts> (<Role>)"` after the entry write and before mark_deltas_read/SendMessage in ai-handoff, ai-task, arch-task and task-planner, and the rotation commit in ai-archive, in .claude/skills and every copy ai install/ai sync provisions from; add the preflight injection line, the ai doctor [COMM_IGNORED]/[COMM_UNCOMMITTED] findings and the Stop-hook line; delete .ai/COMM_APPEND.md; add tests under tests/unit. Acceptance: `git check-ignore -q .ai/COMM.md` exits 1 in this repository and in an `ai init` fixture; a fixture .ai/.gitignore carrying the line loses only that line after ai sync (diff is one deletion); `grep -L 'git commit --only .ai/COMM.md'` over the five skill files prints nothing; running skill ai-handoff in a fixture leaves `git status --porcelain -- .ai/COMM.md` empty with HEAD's subject starting `chore(.ai): COMM handoff`, and that commit passes pre-commit with no stamp; ai doctor prints [COMM_IGNORED] on a fixture with the line and nothing on a clean one, [COMM_UNCOMMITTED] on a dirty COMM.md; no new environment variable or flag; full ai ci run green; bash install-ai-os.sh. | Tier: 2

### Alternatives considered
1. **Keep `COMM.md` ignored and rely on the `SendMessage` body** — rejected: D-099 made the body a pointer, not a copy; a receiver in another clone, or anyone after the file is rotated or the clone is gone, reads nothing. This is today's loss.
2. **Opt-in tracking (`team.json.comm_tracked` or a `.ai/.gitignore` comment toggle like `DECISIONS.md`'s)** — rejected: a flag leaves the default lossy, and the operator ruled "always"; D-088 set the same no-flag posture for the test budget.
3. **Commit from a `post-tool-use` hook whenever `.ai/COMM.md` is written** — deferred: it is the pure §35 shape, but a hook has no role for the message and would commit on every partial write while the Engineer's index may hold half a task; `--only` in the skill plus deterministic detection (ruling 4) gives the same guarantee of visibility without that risk. Revisit if ruling 4 reports `[COMM_UNCOMMITTED]` more than rarely.
4. **Track the file and let the next task commit carry it** — rejected: the window between handoff and next commit is exactly when the other role reads it, and an Architect turn often has no other commit.
5. **Chosen: tracked by default, writer commits with `--only` before the wake, detection in doctor/preflight/Stop** — selected because it needs no new gate, reuses the bookkeeping allowlist already naming the file, and makes every handoff a fetchable commit, which is what "git is the bus" (D-102) promised for every other record.

### Constraints driving this decision
- D-099/D-100: the wake stays `SendMessage`, LAST in the turn; the commit slots in before it.
- D-072 §5a: the `.ai/**` pre-push exemption does not widen; a COMM commit is bookkeeping and already rides it.
- §35 sovereignty: visibility of a missed commit comes from `ai doctor`/preflight/Stop (deterministic), not from the model.
- Single-operator projects change only in that the file is now tracked; no `team.json` is required.
- No secrets in handoffs: `COMM.md` carries task narrative; the `identity_guardian` skill applies to it as to `DECISIONS.md`.

### Impact
- Unlocks: E-338. Amends `ai-handoff`, `ai-task`, `arch-task`, `task-planner`, `ai-archive` skill text; `ai sync`, `ai doctor`, the preflight injection, the Stop hook; both gitignore templates.
- Supersedes in part: the "cross-agent messages (may include sensitive context)" rationale in `src/templates/_gitignore`; D-102 §Core Concept's record list (COMM.md joins it).
- Risk if wrong: a project with genuinely sensitive handoffs commits them — the operator accepted this; the mitigation is the same as for `DECISIONS.md` (hand-edit `.gitignore`, accept the doctor finding).

### Rollback
Restore the `COMM.md` line in `src/templates/_gitignore` and `.ai/.gitignore`, remove the five commit steps and the three detections (one commit per surface, so any one can be reverted alone). History already committed stays in git; `git rm --cached .ai/COMM.md` untracks it going forward.

---

## D-105 — D-102 §4 and D-103 amended: claims, the claim gate and the hosted check use the project's TRUNK (`team.json` `trunk`, else `origin/HEAD`, else the one of `main`/`master` that exists), never a hard-coded `master`

**Date**: 2026-10-23
**Task**: E-341 (Engineer; registered after E-339/E-340 because the first registration exceeded the 2000-char task limit — the id in this entry is the minted one). Amends `.ai/blueprints/team-collaboration.md` §Summary, §Core Concept and §Component 4/5 — wherever they say `origin/master` read `origin/<trunk>`; this repository's trunk is `master`.
**Decision**: The branch that claims are published to, that the claim gate reads, that `session-start.sh` fetches and that the hosted check guards is the project's trunk, resolved by one function with no network: `.ai/team.json` `trunk` when set, else the clone's `refs/remotes/origin/HEAD`, else whichever one of `main` / `master` exists under `refs/remotes/origin/`. Nothing in `src/`, `hooks/` or the CI templates names `master` as a branch any more.

### Why needed
The Engineer's 2026-10-23 handoff (finding 1) and the operator: "claims should use the repos real main branch or a branch set in team.json." `src/mcp/shared/task-claims.mjs` hard-codes `refs/remotes/origin/master` (fetch refspec, publish target, every message); `src/templates/ci/*.yml` and the `hosted-ci.mjs` policy text do the same. In any team project whose trunk is `main`, `claim_task` returns `NO_MASTER`, `listClaims` says nothing is claimed, and the claim gate refuses every source write on `engineer/e<N>-*` with a `[CLAIM_REQUIRED]` that cannot be satisfied — the 4.1.0 headline feature is locked for the most common trunk name. D-102 §4 wrote "origin/master" meaning this repository's trunk and the implementation took it literally; the blueprint is amended by this ruling.

### Rulings
1. **Field.** `.ai/team.json` gains an optional `"trunk": "<branch>"` (a plain branch name, never `refs/heads/…`). `validateTeam` rejects anything `git check-ref-format --branch <name>` refuses ("trunk must be a valid branch name"). The creator of `team.json` (`ai state migrate --team`) records `trunk` at creation time, resolved as: `--trunk <name>` flag; else the clone's `refs/remotes/origin/HEAD`; else `git ls-remote --symref origin HEAD` bounded to 10 s (an operator command may touch the network; `set-head` is not used because it writes refs into the clone); else refuse `[NO_TRUNK] pass --trunk <name>`. An existing `team.json` without `trunk` (this repository's) is NOT edited by `ai sync` — it is a tracked team-wide file; `ai doctor` prints `[TRUNK_UNSET] .ai/team.json has no trunk — resolved <name> from <source>; add "trunk": "<name>"` and the resolver's fallback chain serves it.
2. **One resolver, no network.** `src/mcp/shared/trunk.mjs` exports `resolveTrunk(root)` → `{ name, source: "team.json"|"origin/HEAD"|"origin/<name>" }` or `null` with a reason: (a) `team.json` `trunk`; (b) `git symbolic-ref -q refs/remotes/origin/HEAD` stripped of `refs/remotes/origin/`; (c) exactly one of `refs/remotes/origin/main`, `refs/remotes/origin/master` exists → that one; both exist with no `origin/HEAD` → `TRUNK_AMBIGUOUS`; neither → `NO_TRUNK`. Every caller that receives `null` returns `[NO_TRUNK] <reason> — set "trunk" in .ai/team.json (or: git remote set-head origin --auto)`; the claim gate's `[CLAIM_REQUIRED]` line appends that reason so the lock is never silent. `ai trunk` (new CLI verb) prints the resolved name on one line, exit 1 with the `[NO_TRUNK]` line otherwise, so skills, agents and docs use `$(ai trunk)` instead of a literal.
3. **The framework never runs `git remote set-head`.** Hooks, gates, MCP tools and `ai sync` stay off the network beyond D-102's two bounded calls (the session-start fetch and the claim's own publish); `set-head --auto` additionally writes a ref into the user's clone. The doctor line prints the command for the operator to run by hand.
4. **`team.json` wins over `origin/HEAD`.** The tracked file is the team's contract and travels with the repository; `origin/HEAD` is a per-clone cache that a `--single-branch` or mirror clone may lack or hold stale. When both exist and differ, `ai doctor` prints `[TRUNK_MISMATCH] team.json trunk=<a>, origin/HEAD=<b>` (not fatal) and the claim path uses `<a>`; if `refs/remotes/origin/<a>` does not exist after the fetch, the claim returns `[TRUNK_MISSING] origin has no branch <a>` instead of today's `NO_MASTER`.
5. **The sweep.** `git grep -n "\bmaster\b" src hooks` is the task's first and last command. Code paths: `task-claims.mjs` (`MASTER_REF`, the fetch refspec, the publish target, every message now says `origin/<name>` with the resolved name), `session-start.sh`, `claim-gate.mjs`, `task-synchronizer-mcp` messages and tool descriptions, `cli-state.mjs`, `run-handover.mjs`. Templates: `src/templates/ci/github.yml` and `azure-pipelines.yml` take a `{{TRUNK}}` placeholder (`branches:`, the workflow `name:`, the concurrency group) rendered by `hosted-ci.mjs` from the resolver, and the per-provider `policy` text names the resolved branch; `ai ci hosted --check` must still report this repository's `ci.yml` as current (its rendering is byte-identical, trunk `master`). `src/templates/CAPABILITIES.md` lines "git fetch origin master" / "push origin <sha>:refs/heads/master" become `<trunk>`; if any gate parses those lines literally it must match the resolved name. Agents `critic_tests.md` / `test_engineer.md` use `$(ai trunk)` for `merge-base` / `diff`. Prose: `ai` help, `ai-preflight` and `ai-task` SKILL.md, README, the blueprint, say "the trunk (`origin/<trunk>`; `master` in this repository)". Historical sentences ("master carried invalid JSON for four commits", D-062) are history and stay.
6. **4.1.0 waits.** E-334 (README "Team setup", CHANGELOG 4.1.0, tag) depends on E-341: the release's first-run document would otherwise teach "claims on origin/master" and the gate would lock out every `main` repository the document is written for. A known-issue note was considered and rejected (Alternatives 4).

### Alternatives considered
1. **Add `main` as a second literal fallback** — rejected: two literals instead of one; `trunk`, `develop` and release branches stay broken, and the templates would still render `master`.
2. **Always `origin/HEAD`, with `git remote set-head origin --auto` in `session-start.sh`** — rejected: a network call and a ref write in a hook path (ruling 3), and `origin/HEAD` is absent in some clones; a tracked field is deterministic across the team.
3. **A `trunk` field in `.ai/project.json`** — rejected: `project.json` exists only in record-store projects, while `ai ci hosted` renders in legacy projects too; `team.json` already carries the team's git policy (`ci`, `claim_ttl_days`).
4. **Ship 4.1.0 now with a known-issue note** — rejected: the note would sit in the same README section that onboards a team, and the claim gate failing closed on `main` is not a degradation but a lockout; the fix is Tier 2 and bounded (ruling 5 is a grep).
5. **The chosen chain (team.json → origin/HEAD → main|master)** — selected: explicit beats inferred, inferred beats a literal, and each step is a local read.

### Constraints driving this decision
- D-102 §4 and D-099/D-100: gate paths stay offline and deterministic; one bounded fetch per session start.
- D-104 posture: a tracked file, no env var; the doctor reports what the model would otherwise forget.
- D-103: the hosted check is a rendered contract; the rendering for this repository must not change.

### Impact
- Unlocks: E-341; E-334 (after E-341); E-337's GitLab/Bitbucket templates render `{{TRUNK}}` from the start.
- Risk if wrong: a wrong trunk resolution publishes claim commits to the wrong branch — mitigated by `[TRUNK_MISSING]` (the branch must already exist on origin) and the doctor mismatch line.

### Rollback
Delete `trunk` from `team.json` and the resolver falls back to `origin/HEAD` / `master`; reverting E-341 restores the literal. No data migration is involved.

---

## D-106 — Legacy-mode `state.json` is imported on pull per record, and view regeneration is refused while the index is behind HEAD

**Date**: 2026-10-23
**Task**: E-342 (Engineer; same registration note as D-105). Amends `.ai/blueprints/team-collaboration.md` §Component 2 (import on pull), which today applies to record-store projects only.
**Decision**: In a project without `.ai/team.json` (legacy mode) the tracked `.ai/state.json` stays tracked and is the cross-machine truth, `state.sqlite` is the per-machine index of it, and the E-326 import runs in legacy mode too: when `HEAD:.ai/state.json` is a blob the index has not imported, its records are merged into the index per record (never deleting local work); every view regeneration and `verify_markdown_sync` first check the index against HEAD and refuse with `[STATE_BEHIND_HEAD]` instead of rewriting the committed views from a stale index.

### Why needed
Finding 5 (Engineer addendum, 2026-10-23): after merging PRs #109..#112 the local index still held the 2026-10-15 state (max E-324); the next regeneration rewrote `state.json`, `TASKS.md` and `REVIEWS.md` from it, silently undoing E-325..E-337 and the archive, and `verify_markdown_sync` reported `[SYNC_PASS]` because it compared the views against the same stale index. `getDbSeeded` imports `state.json` only when the database file does not exist (`src/mcp/shared/state-db.js:155-164`); `importRecords` returns `LEGACY` and `hooks/state-import.sh` exits early without `project.json`. Every pre-4.1 project used on two machines, this repository included, loses a pull this way.

### Rulings
1. **Keep tracking `state.json` in legacy mode.** It is the only thing that travels between machines before `ai state migrate --team`; D-102's migration itself reads it. Legacy mode gets the same posture D-102 gave team mode: the tracked artefact is the truth, sqlite is a rebuildable index.
2. **Import keyed on the blob.** The index records `last_import_blob` = `git rev-parse HEAD:.ai/state.json` (the blob id, so a commit that did not touch the file is a no-op without parsing) and mirrors it into gitignored `.ai/.last-import-blob` so `hooks/state-import.sh` can compare two strings in bash and start node only when they differ. Triggers: the E-326 four (`post-merge`, `post-checkout` branch, `post-rewrite`, SessionStart) plus `ai sync`; the hook's `project.json` early exit goes.
3. **Merge per record, never delete.** For each task in HEAD's document: absent locally → inserted; present on both sides → HEAD's version replaces the local one when HEAD's `updated_at` is newer (E-342 adds `updated_at` to every legacy task write; a record without it on either side takes HEAD when HEAD carries a `completed_at` the local record lacks or has an older one, else keeps local). Stamps, deltas and CI records are keyed by their natural key (timestamp + type + task) and inserted when absent. Id counters and `nextId` become the max of both sides. Project focus takes HEAD's value only when the local one is unchanged since the last import. Local-only records are never removed: a pull cannot erase the task the operator just added. The import prints one line: `[STATE_IMPORT] legacy: +N tasks (E-a..E-b), ~M updated, +K stamps from HEAD <sha7>`, and when records changed on both sides an informational `[STATE_DIVERGED] … consider: ai state migrate --team`.
4. **The guard.** Before any view regeneration (every MCP mutation path, `verify_markdown_sync`, `ai sync`) the synchronizer compares `HEAD:.ai/state.json` with the index, cached by blob id: if HEAD holds a task id the index lacks, or a stamp newer than the index's latest, the regeneration is refused with `[STATE_BEHIND_HEAD] HEAD has E-a..E-b the index lacks — run: ai state import` and `verify_markdown_sync` returns `[SYNC_FAIL]` carrying that line. `[SYNC_PASS]` is impossible while behind. The guard never writes.
5. **Escape.** `ai state import --force` ignores `last_import_blob` and reruns the merge (ruling 3). No env var and no flag that skips the guard: a regeneration that overwrites HEAD is the loss this ruling exists to prevent.

### Alternatives considered
1. **Stop tracking `state.json` in legacy mode and point multi-machine users to `ai state migrate --team`** — rejected: it removes the only transport pre-4.1 projects have, overnight, and the migration itself needs the tracked file on the second machine.
2. **Replace the index wholesale from HEAD when HEAD is newer** — rejected: it erases local uncommitted work (a task added since the last commit) and "newer" is undefined once two machines diverged; per-record merge is what E-326 already does for record files.
3. **Guard only (ruling 4) without import** — rejected: it turns silent loss into a hard stop with no way forward except hand surgery, which is what the operator did on 2026-10-23.
4. **Import keyed on the commit (`last_import_head`, as E-326)** — rejected for legacy: the single document changes on most commits only through its views; the blob id makes untouched commits free.
5. **Per-record merge plus guard (chosen)** — selected: no data path can lose records, the guard makes a stale index visible before it writes, and the operator's recovery becomes one command.

### Constraints driving this decision
- `.claude/rules/ai-bookkeeping.md`: views are generated; the fix must live in the generator, not in a hand edit.
- D-102 §Component 2 and E-326: same triggers, same vocabulary (`[STATE_IMPORT]`), same hook file.
- Hook cost: `post-checkout` runs on every branch switch — the bash blob compare keeps node out of the common path.

### Impact
- Unlocks: E-342; E-334 (4.1.0 depends on it — the "Team" release must not lose a pull on the projects it has not migrated).
- Risk if wrong: a merge rule that prefers the wrong side on a conflicting record — bounded to one record, visible in the `[STATE_IMPORT]` line, recoverable with `--force` after fixing the file.

### Rollback
Revert E-342; the index returns to seed-once behaviour. `.ai/.last-import-blob` is gitignored and safe to delete.

---

## D-107 — `ai sync` reports a failed step as FAILED (exit 1, cause on one line) and probes the safe-exec gate it leaves behind

**Date**: 2026-10-23
**Task**: E-339 (Engineer). Amends the E-98 "fail-open" note in `src/bin/ai` `_generate_repo_map`: non-fatal still means every step runs; it no longer means silent.
**Decision**: A sync step has three outcomes — ok, skipped (the tool is absent or disabled by its env var, by design) and FAILED (the tool is present, ran, and exited non-zero). A failed step prints `✗ <step>: <last stderr line>` and the path of its captured stderr, every step still runs, the summary says `Done. (steps: N ok, M skipped, F FAILED — see the ✗ lines)` and `ai sync` exits 1 when F > 0. A new last step `gate_check` runs the mirror's safe-exec analyzer exactly as `hooks/pre-tool-use.sh` does, on the command `true`; no verdict or a non-zero exit is `✗ gate_check: [SAFE_EXEC_BROKEN] <reason> — run: bash install-ai-os.sh`. Sync never runs the installer itself.

### Why needed
Findings 2 and 3 (Engineer, 2026-10-23): `ai sync` printed `⚠ REPO_MAP.md generation failed — non-fatal` with the cause discarded (`2>/dev/null`), then `Done. (steps: 13 ok)`; the same sync left the pre-tool-use gate returning `[SAFE_EXEC_UNAVAILABLE] safe-exec exited 1`, so every Bash call in both panes was blocked and the Engineer could not even commit the handoff that reported it. The operator: "this should not happen in future." Both are one defect: sync counts a step that failed as ok.

### Rulings
1. **Outcomes.** `_sync_step` reads the step's return code: 0 ok, 2 skipped, anything else FAILED. Each step function returns 2 for its by-design skips (node absent, server not installed, `AI_OS_DISABLE_*=1`) and lets a real failure through. Stderr of every step is captured to `${TMPDIR:-/tmp}/ai-sync-<step>.<pid>.log`; on failure the last non-empty line (cut at 200 chars) is printed after `✗ <step>:` with the log path. Nothing aborts early: all steps run, then the summary, then exit 1 if any failed.
2. **REPO_MAP.** `_generate_repo_map` drops `2>/dev/null`; the current failure's cause becomes visible and E-339 fixes it (acceptance: `ai sync` in this repository regenerates `.ai/REPO_MAP.md`). The map stays non-fatal in the sense of ruling 1 only.
3. **Gate probe.** The hook's analyzer invocation (locator, node, timeout, verdict parse) is factored into `src/shared/gate-probe.sh`, sourced by `hooks/pre-tool-use.sh` and by sync's `gate_check` step and `ai doctor`, so the probe cannot drift from the gate. The probe runs `true` through the analyzer; PASS is ok; anything else is FAILED with the analyzer's stderr line. `ai doctor` prints the same `✓ safe-exec gate: <verdict>` / `✗ … [SAFE_EXEC_BROKEN]` line.
4. **No self-repair.** `bash install-ai-os.sh` rewrites `~/.ai-os` and the git hooks; D-083's posture is that the gate's own install is an operator action, and a sync run from the Architect pane must not reinstall the gate that confines it. The failed line names the command; the operator runs it.
5. **Exit code consumers.** The SessionStart hook and any skill that calls `ai sync` treat exit 1 as "sync ran, something failed, read the ✗ lines" — not as a reason to skip the session.

### Alternatives considered
1. **Keep "non-fatal" warnings, add the error line only** — rejected: the summary would still say every step was ok and the exit code would still be 0; the operator's complaint is the lie, not the missing detail.
2. **Make a failed REPO_MAP abort sync** — rejected: the map is a derived cache; the remaining steps (hooks, gitignore, version stamp) matter more and must still run.
3. **Have sync run `install-ai-os.sh` when the gate is broken** — rejected (ruling 4).
4. **Three outcomes, capture stderr, probe the gate, exit 1 (chosen)** — selected: honest summary, zero new flags, and the probe shares the hook's code path.

### Constraints driving this decision
- E-125/E-291/D-083: the gate fails closed and is installed by the operator only.
- D-104/D-088 posture: no new environment variable to silence a failure.
- Skipped-by-design must stay quiet so a fresh clone without optional tools is not red.

### Impact
- Unlocks: E-339. Finding 3's root cause becomes diagnosable the first time it recurs.
- Risk if wrong: a step that legitimately returns non-zero on a clean machine turns sync red — the ✗ line says which, and the fix is to return 2 from that step's by-design branch.

### Rollback
Revert E-339: steps return to warn-and-continue. No state is involved.

---

## D-108 — An empty index is an unseeded index; no regeneration from an index that holds fewer records than HEAD; `ai ci run` takes a per-machine env allow-list

**Date**: 2026-10-24
**Task**: E-344 (index seeding + doctor), E-343 (CI env passthrough) — Engineer. Amends D-106 (adds rulings 6-8) and `.ai/blueprints/local-ci.md` §Components 1.
**Decision**: `getDbSeeded` treats a `state.sqlite` with zero tasks and no `last_import_blob` exactly like a missing file and imports `state.json`; the D-106 ruling-4 guard also fires when the index holds fewer tasks than `HEAD:.ai/state.json` (the empty-index case is its degenerate form), so `verify_markdown_sync` never regenerates views from an index that is behind; `ai doctor` and preflight prefer `ai state import` over `ai migrate-state` whenever `HEAD:.ai/state.json` holds tasks; and `ai ci run` passes through the variables named in a gitignored `.ai/ci.local.json` allow-list, names only, never the isolation invariants.

### Why needed
Incident `task-synchronizer-mcp:verify_markdown_sync:empty-state-db-overwrites-views` (bonkraft, 2026-10-24T06:16Z, `~/.ai-os/incidents.ndjson`): after a clone to a new machine, `.ai/state.sqlite` existed with 0 tasks. The committed `state.json` (49 tasks, 86 stamps) was never imported because `getDbSeeded` keys the import on *file absence* (`src/mcp/shared/state-db.js:158`), and six other callers open the store through plain `getDb` — orchestrator-mcp `readState`, `run-handover.mjs`, archive-manager, context-guardian `check_workspace`, propose-patch, `record-migrate.mjs`. Whichever of them runs first on a fresh machine (the pre-tool-use gate calls context-guardian before any task-synchronizer call) creates the schema with no rows, and the synchronizer then sees "not new" and skips the seed forever. `update_task_status` answered "Task 'E-75' not found"; `verify_markdown_sync` reported 49 "appears in TASKS.md but is missing from state" anomalies and *auto-fixed* by rewriting `state.json` (0 tasks) and `REVIEWS.md` (−89 lines) from the empty index. `ai doctor` then pointed at `ai migrate-state`, which re-seeds from the lossy `TASKS.md` view instead of the intact `HEAD:.ai/state.json`. D-106 covers the stale-index form of this loss; the empty-index form is the same bug with a different trigger and is not named anywhere.

Second finding, same session: `ai ci run` scrubs the environment by construction (`env -i` + the curated `CI_ENV` list, D-072) and tests a clean worktree, so a per-machine value — bonkraft's Gotenberg port, which collided with another project's container and failed the run with a 409 — has no way in. The project's `.env` is gitignored and invisible to the worktree; `.env.example` is what its harness copies.

### Rulings
6. **Empty means unseeded.** `getDbSeeded` seeds (`importStateJson` in legacy mode, `rebuildIndex` in record-store mode) when the file is missing OR when the `tasks` table is empty and `project.last_import_blob` is unset. A deliberately empty project (`state.json` with zero tasks) imports zero rows and is unchanged. The plain `getDb` export stays for callers that only read, but every caller that may be the FIRST opener of a project's store goes through `getDbSeeded`: the six listed above are converted in E-344, and a unit test asserts that `getDb` has no caller outside `state-db.js` and the read-only MCPs whose stores are not `state.sqlite`.
7. **Behind includes empty.** The D-106 ruling-4 comparison is "HEAD holds a task id the index lacks, or a stamp newer than the index's latest"; an empty index against a populated HEAD satisfies it, so `verify_markdown_sync` returns `[SYNC_FAIL] [STATE_BEHIND_HEAD] HEAD has E-a..E-b the index lacks — run: ai state import` and its missing-row auto-fix (`index.js:605-615`) is unreachable while behind. Independently of HEAD (a project with no git, or `state.json` untracked), the auto-fix is additionally refused when the index holds zero tasks and `TASKS.md` lists one or more: `[SYNC_FAIL] [EMPTY_STATE_DB] index has 0 tasks, TASKS.md lists N — run: ai state import` (no git) and nothing is written. Regeneration from an empty index is never an auto-fix.
8. **Doctor and preflight prefer the lossless source.** `ai doctor` compares the index (not `state.json`) with `HEAD:.ai/state.json` and `TASKS.md`: index behind or empty with HEAD populated → `WARN: … — run: ai state import`; `ai migrate-state` is recommended only when neither HEAD nor the working `state.json` holds tasks (the view is all there is). `--repair` runs the import, never the migrate. The ai-preflight skill's state line names the same verdict. `ai migrate-state` itself refuses with `[LOSSY_RESEED]` and points at `ai state import` when `HEAD:.ai/state.json` has more tasks than `TASKS.md`, unless `--from-tasks` is given.
9. **Per-machine CI env allow-list (E-343).** `ai ci run` reads gitignored `.ai/ci.local.json` `{"env": ["NAME", "NAME=value", …]}`: a bare name is passed through from the invoking environment (the value is never written to the file or the log), `NAME=value` is a literal. Names matching the isolation invariants are refused with `[CI_ENV_RESERVED]` and the run is ERROR: `PATH`, `HOME`, `TMPDIR`, `SHELL`, `TERM`, `USER`, `LOGNAME`, `LANG`, `CI`, `TMUX`, `AI_OS_*`, `npm_config_*`, `PLAYWRIGHT_*`, and every E-264 `LAUNCH_VARS` entry. The `env` step line lists the passed names (`env ok HOME=… AI_OS_CI=local +GOTENBERG_PORT`) so the log shows what differed from a hosted run; the `ci_runs` row is unchanged (no migration). The hosted wrappers (D-103) never see the file: it is gitignored, so isolation on the hosted side is still by construction. `start.local.json` stays account-only (E-333).

### Alternatives considered
1. **Load `state.json` whenever the index is empty, at every open (no `last_import_blob` check)** — rejected: an intentionally empty project would re-import on every open, and E-342's blob key already answers "has this document been imported".
2. **Delete `state.sqlite` when empty and let the existing seed-on-missing path run** — rejected: it hides the real defect (unseeded first openers) and the next first opener recreates the empty file.
3. **A `[EMPTY_STATE_DB]` verdict only, no change to seeding** — rejected: it stops the loss but leaves "Task not found" on every mutation until the operator restarts the server and deletes the file by hand.
4. **CI env via `start.local.json`** — rejected: E-333 ruled it account-only and `ai start` rejects any other key; the CI runner is a different reader with a different lifetime. **`~/.ai-os/ci/env`** — rejected: per machine but not per project; two projects on one machine want different ports.
5. **Rulings 6-9 (chosen)** — selected: the seed keys on the index's own content, the guard keys on the lossless source, doctor names the lossless command, and the CI override is explicit, name-listed, and invisible to hosted runs.

### Constraints driving this decision
- D-106 rulings 4-5: no flag skips the guard; the empty case must be a case of the guard, not an exception to it.
- D-072 / local-ci.md: isolation is by construction, not by strip list — the allow-list is additive and the invariants stay unnameable.
- `.claude/rules/ai-bookkeeping.md`: views are generated; the fix lives in the generator and the seeder, never in a hand edit.
- E-344 lands after E-342 (same functions: `getDbSeeded`, the guard, `verify_markdown_sync`), so one blob-keyed import mechanism serves both findings.

### Impact
- Unlocks: E-343, E-344; bonkraft's E-75 close-out (interim recovery: `git checkout -- .ai/state.json .ai/REVIEWS.md`, remove `.ai/state.sqlite*`, restart task-synchronizer-mcp so the seed-on-missing path imports HEAD's document).
- Risk if wrong: ruling 6 seeds a store that another process is mid-way through filling (first open races) — bounded by `INSERT OR IGNORE` in `importStateJson`; ruling 9 lets a machine-local value make a run PASS that a hosted run would fail — visible in the `env` step line of the log.

### Rollback
Revert E-344: seeding returns to file-absence; `[EMPTY_STATE_DB]` disappears. Revert E-343: `ai ci run` ignores `.ai/ci.local.json`; the file is gitignored and safe to delete.

---

## D-109 — Every fixture HOME carries a toolchain record; `ai sync` step logs are `mktemp`'d and reaped; a reaper's own failure is FAILED

**Date**: 2026-10-24
**Task**: E-345 (harness record helper), E-346 (sync log + reapers) — Engineer. Amends D-107 (the log path in E-339's text) and `.ai/blueprints/test-harness-isolation.md` (new section, environment dependence shape #5).
**Decision**: (1) A fixture HOME that a hook, `ai`, or any pin-loading script will run under is written by ONE helper (`tc_fixture_home` in `tests/lib/toolchain-fixture.sh`, the node twin in `toolchain-fixture.mjs`) that records the host's real interpreters through the installer's own `ai_os_tc_write`; the hooks' fallback dir list is NOT extended. (2) `_sync_step` captures stderr to `mktemp "${TMPDIR:-/tmp}/ai-sync-<step>.<pid>.XXXXXX"`; ok/skipped logs are removed as today, a failed step's log is kept and named on its `✗` line, and `ai sync` removes the caller's `ai-sync-*` logs older than 24 h at start. (3) `_sync_reap_run_records` and `_sync_reap_watcher_state` stop swallowing the helper's exit: a non-zero node exit or unparsable JSON returns 1 (FAILED, stderr captured by the step), and only "helper absent / no node / `AI_OS_CLEAN_DISABLE=1`" stays 2 (skipped). Every `_sync_step` target is audited to the same three-outcome contract.

### Why needed
Engineer report after E-339 (2026-10-24 06:4x UTC). (1) With node only in Linuxbrew since 2026-10-23, 12 bash suites (105 assertions) went red on master: their fixture HOMEs had no `~/.ai-os/shared/toolchain.sh`, so the E-286 pin fell back to its fixed dir list and found no node. `a93c35f` fixed the two node unit tests only; the host was patched with a `/usr/local/bin/node` symlink, which hides the gap on this machine and nowhere else. 41 of the 45 suites that export a fixture HOME do not call the existing helper. (2) E-339's text specified `${TMPDIR:-/tmp}/ai-sync-<step>.<pid>.log`: in a shared `/tmp` a predictable name can be pre-planted as a symlink (`>` follows it) and failed-step logs are never removed; the Engineer implemented as written and flagged it. (3) The two reapers run the helper with `2>/dev/null || true` and parse its output with a `|| echo 0`, so a crashing reaper counts as ok — exactly the posture D-107 retired for REPO_MAP, and E-339 named only that one line.

### Rulings
1. **The record is the contract, not the fallback.** D-078 / T-HOOKENV-001 made the install-time record the only interpreter channel; the fallback list exists for a missing record and grows for no host. A test that runs a hook under a fixture HOME must give that HOME the record the real install writes. `tc_fixture_home <home>` (bash) and `tcFixtureHome(home)` (node) do that in one call, recording the host's resolved node, python3 and git — the same values `install-ai-os.sh` records — and are the only sanctioned way to create such a HOME. A census in `tests/run.sh`'s preflight (or `tests/lib/assert.sh`) fails the run when a suite exports a HOME under `$TMPDIR`/`mktemp` and then invokes `hooks/`, `ai `, or a `src/shared/*.sh` pin loader without the helper having written `<home>/.ai-os/shared/toolchain.sh` — listed exemptions carry a one-line reason. Proof that the fix is host-independent: each of the 12 suites named in the red run passes with the pin's fallback list emptied (`tc_stale_tree` idiom), which is the only honest simulation of "node outside the list" on a host that has node in it.
2. **Unpredictable log names.** `mktemp` with the template above; the `.<pid>` stays so a human can still find a run's logs. If `mktemp` fails the step is FAILED with `[LOG_UNAVAILABLE]`. D-107's text and E-339's fixed path are superseded by the template; the `✗` line prints the real path. At start `ai sync` deletes files matching `ai-sync-*.??????` under `${TMPDIR:-/tmp}` that are owned by the caller and older than 24 h — never anyone else's, never newer (a concurrent sync's log).
3. **A reaper that crashes has FAILED.** The node call runs with stderr inherited (the step captures it); exit ≠ 0 → `return 1`; exit 0 with output that is not JSON → `echo "[REAP_BAD_OUTPUT] <first 200 chars>" >&2; return 1`. `return 2` is reserved for the three by-design skips already in the functions. The Engineer audits every function on the `_sync_step` list for the same `|| true` / `|| echo 0` masks and converts them, naming each in the PR; `AI_OS_E247_FORCE_FAIL` remains the generic seam, and a fixture `ai-clean.mjs` that exits 1 is the reaper-specific one.

### Alternatives considered
1. **Add `/home/linuxbrew/.linuxbrew/bin` to the hooks' fallback list** — rejected: the next host puts node in `~/.nvm`, `~/.volta`, `/snap/bin`; a list that grows per host is the channel D-078 closed, and it would still leave the fixtures without the record that production has.
2. **Keep the fixed log name and `chmod`/`O_EXCL` it** — rejected: bash has no `O_EXCL` redirection; `mktemp` is the portable primitive and already on the toolchain list.
3. **Leave the reapers as they are (housekeeping is best-effort)** — rejected: D-107's whole point is that "best-effort" steps still report; a reaper that cannot run is exactly what the operator needs to see before the trash manifest goes stale.
4. **Rulings 1-3 (chosen)**.

### Constraints driving this decision
- D-078 / sovereignty-hardening.md §Hook Toolchain Pinning: hooks never consult an inherited PATH; tests must use the production channel.
- D-088 test economics: the helper replaces per-suite copies; the census is one check in the harness, not twelve new tests.
- D-107: three outcomes per step, no silent masks.

### Impact
- Unlocks: E-345, E-346; master green on any host whose node is outside the fallback list.
- Risk if wrong: the census (ruling 1) false-positives on a suite that sets HOME for another reason — bounded by the exemption list; the 24 h reaper (ruling 2) deletes a log the operator wanted — bounded to the caller's own files and the `✗` line already quoted the last stderr line.

### Rollback
Revert E-345: suites return to bare fixture HOMEs (red on hosts without node in the list). Revert E-346: fixed log names and best-effort reapers return; no state involved.

---

## D-110 — Rule-matching agents run on `sonnet`; reasoning agents inherit the pane's model

**Date**: 2026-10-23
**Task**: E-347 (Engineer). Amends `.ai/blueprints/claude-native-consolidation.md` (agent roster) by reference; `architect.md` §2 gains one line at the next refresh.
**Decision**: Agents whose job is to compare a diff or a log against written rules and emit a stamp pin `model: sonnet` in their frontmatter: `critic_arch`, `critic_security`, `critic_tests`, `critic_clean_code`, `docs-architect`, `sre_responder`, `memory_curator`. Agents that reason about design, threat surface or failure injection keep inheriting the pane's model: `security_engineer`, `db_architect`, `chaos_monkey`, `performance_engineer`, `dependency_manager`, `devops_engineer`, `meta_analyst`, `knowledge_architect`, `ux_reviewer`, `vibe_sentinel`, the three `seo_*` agents. `test_engineer` keeps its existing `sonnet` pin (D-069). `ai-review` Tier 3 and `ai-test --vibe` do not change which agents they dispatch.

### Why needed
Twenty of twenty-one agents inherit the Engineer pane's model, so every Tier 2/3 review runs four deterministic critics on `opus`. Claude Code's own usage report for this account (2026-10-23) puts "cheaper model for simple subagents" first. The critics are grep-and-compare over `.ai/architect.md`, `src/contracts/30_SECURITY.md` and the standards checker; their output is a PASS/FAIL stamp with cited lines. The model does not change the verdict; it changes the cost of reaching it.

### Rulings
1. **Pin by job, not by name.** A rule-matcher pins `sonnet`. A reasoner inherits. The split above is the list; a new agent states which kind it is in its description and pins accordingly.
2. **No pin below `sonnet` for a stamping agent.** `haiku` is the `--fast` Tester only (D-069): a stamp is evidence the commit gate trusts, and the floor stays where D-069 set it.
3. **Pins are frontmatter, mirrored by `ai sync`.** `src/claude/agents/<name>.md` is the source; the installed copy in `~/.ai-os/agents/` and the project `.claude/agents/` follow through the existing manifest. No env var, no per-project override.
4. **Verdict parity is the acceptance.** On the last three Tier 2/3 diffs that carry stamps in `.ai/REVIEWS.md`, each pinned critic re-run on `sonnet` reaches the same PASS/FAIL as the recorded `opus` stamp. A disagreement is reported, not papered over: that critic stays inherited and the PR says why.

### Alternatives considered
1. **Pin every agent to `sonnet`** — rejected: `security_engineer` writes THREAT_MODEL.md and runs payloads; `chaos_monkey` designs failure injection — judgment work the usage report's "simple subagents" does not describe.
2. **A per-project `agents.model` override in `start.json`** — rejected: one more knob with one more place to drift; the frontmatter is already the mechanism Claude Code reads.
3. **Pin by job (chosen)**.

### Constraints driving this decision
- D-069: the Triad is Claude-native; model choice is per role and per agent, in frontmatter.
- D-088 test economics: the verdict parity check reuses recorded stamps — no new suite.

### Impact
- Unlocks: E-347. Every Tier 2/3 review on the Engineer pane runs its critics at roughly a fifth of the token cost.
- Risk if wrong: a `sonnet` critic misses a violation `opus` caught — bounded by ruling 4's parity check on real diffs and by the critic's deterministic inputs.

### Rollback
Delete the `model:` line from the pinned agent files and `ai sync`; the agents inherit again.

---

## D-111 — Record order is per-origin `seq` with clock repair between origins; E-340's quoted-argument deviation and the D-085 r1 narrowing are accepted; a Tier 3 sign-off without security_engineer is a recorded substitute

**Date**: 2026-10-23
**Task**: E-348 (record ordering, Engineer — first, it unblocks every DONE), E-349 (ai-review substitute procedure), E-350 (safe-exec gaps on HEAD). Amends `.ai/blueprints/team-collaboration.md` Data Model invariants and `.ai/blueprints/sovereignty-hardening.md` (Component 6 pointer, D-085 r1).
**Decision**: Six rulings on the Engineer's 2026-10-23 21:04 UTC handoff (E-340 committed as 3d6b5b2; CI red on `tests/unit/record-store.test.mjs` "the round trip holds for this repository's own state.json").

### Why needed
The system clock jumped back about 14 h mid-session. Records written after the jump (E-345..E-347, the E-340 review stamps) carry earlier `created_at` than records written before it (E-343/E-344, the E-339 stamps). `state.json` holds rows in insertion order (rowid, stamp id); the record-store rebuild orders tasks by `_byCreation` (`created_at` first, `seq` only as a tie-break) and stamps by `created_at` then file id, so the regenerated document holds the same records in a different order and the byte-equality contract fails. Bisected by the Engineer to dc69333's `state.json`. D-102's record store assumed monotonic wall clocks; any teammate's skew reproduces it. Verified in code before ruling: `record-store.mjs:291` assigns `seq` from the task rowid at write time, `:398` sorts by time first, `stampRecord` (`:250`) carries no `seq`, and `state.json` tasks carry none (legacy order is implicit).

### Rulings
1. **Order is per-origin insertion, repaired between origins.** The insertion order a machine recorded is truth for that machine; wall clocks only arbitrate between machines. Rebuild computes an ordering key per record and never rewrites `created_at`: group records by `origin`; within an origin sort by `seq` (records without `seq`: `created_at`, then id or stamp file name); walk that order assigning `order_at = max(created_at, previous order_at)` (monotone repair); then sort all records by `(order_at, origin, seq, id)`. The key is a tuple, so the comparator is total and deterministic on every clone. Stamp records gain `seq` (the sqlite stamp id at write time); old stamp files without it fall into the no-`seq` branch. `importStateJson` and the legacy view keep rowid order (unchanged). Option (a) "compare order-independently" is rejected: the byte-equality contract is what caught this. Option (c) "legacy view in `created_at` order" is rejected: it makes `TASKS.md` reorder on every skew. Invariant added to the blueprint: "`seq` is monotonic per origin; between origins order is by repaired `created_at`".
2. **E-340 is DONE on the first green run.** Its reviews are complete (ARCH/SEC/TESTS/ALIGN PASS, CLEAN_WARN). It is marked DONE when `ai ci run` is green on the first commit that contains both 3d6b5b2 and E-348; no re-review.
3. **The quoted-argument deviation is accepted.** For the sovereignty families a quoted argument is not data: both cuts that treated it as data failed critic_security, and a string handed to `-c`, `eval`, `su -c` or `python -c` IS code. The Architect's `git commit -m 'git push later'` still blocks; the escape is `-F <file>` or a heredoc, which E-340's inert-body strip handles. E-340's acceptance is read without the clause "or a quoted argument"; D-105 ruling 6's wording is amended to "an inert heredoc body is data".
4. **D-085 r1 is amended for the sovereignty families only.** The read-only relaxation (`stripInertHeredocs(full, {readOnlyLines: true})`) applies to git/deploy/rm/mkdir/touch; the three content rules keep the strict strip; `analyzeArchitectWrites` keeps the full text. The lexer plus `operand-scope-cases.json` and `pipe-shell-cases.json` are the contract.
5. **Tier 3 without security_engineer.** When the agent is stopped by a classifier (or cannot run for any reason), the substitute is: critic_security `[SEC_PASS]` on the final cut, a HEAD-vs-staged differential over every corpus the review used, and the operator's explicit acceptance. It is recorded as a `[SEC_CLEARED]` stamp whose summary begins `substitute: security_engineer unavailable (<reason>); critic_security <stamp ts>; differential <path>`, and the stop is recorded with `skill: ai-incident` (signature `security_engineer:classifier-stop`) so the aggregator counts recurrences. The ai-review skill documents this path (E-349). E-340's sign-off is accepted retroactively under this ruling.
6. **The HEAD gaps become one Tier 3 task (E-350).** (i) a forbidden verb inside a string executed as code — `bash -c`, `sh -c`, `eval`, `su -c`, `env -S`, `python -c`, `node -e` — blocks for the Architect as if unquoted; (ii) `~user` and `"$UNSET"/*` operands count as root-form for `RM_RF_ROOT`; (iii) `git -c core.hooksPath=…`, `git config core.hooksPath`, and `GIT_DIR`/`GIT_WORK_TREE` assignments on a git line block for the Architect regardless of target (a hooks dir is executable text); (iv) the analyzer caps its group count and returns BLOCK `[INPUT_TOO_LARGE]` inside 200 ms for a 50k-group input instead of relying on the hook timeout.

### Alternatives considered
1. **Order-independent round trip (a)** — rejected, see ruling 1.
2. **`seq` first when origins match, else `created_at` (b as proposed)** — rejected: a comparator that switches keys per pair is not transitive (A<C by seq, B<A by time, C<B by time), so the sort is undefined; ruling 1 is (b) made total.
3. **Legacy view in `created_at` order (c)** — rejected, see ruling 1.
4. **Treat quoted arguments as data with a better parser** — rejected twice by critic_security in E-340's own history.
5. **Block Tier 3 entirely while security_engineer is unavailable** — rejected: gate work is exactly what the classifier stops; a documented, stamped substitute is honest, a silent one is not.

### Constraints driving this decision
- D-102 §Component 1: records are the truth and git merges them; the rebuild must be a pure function of the files.
- D-088: the existing byte-equality test stays; one skew fixture is added, no new suite.
- D-105 / D-107: no flag that skips a gate; substitutes are recorded, never implied.

### Impact
- Unlocks: E-348 → every DONE; E-340 DONE; E-349, E-350.
- Risk if wrong: ruling 1's repair places a late-origin record before an early one when two machines' clocks disagree by more than the gap between their writes — bounded: within-origin order is exact and the view is deterministic on every clone.

### Rollback
Revert E-348: `_byCreation` returns to time-first and the real-state round trip stays red until the clock catches up. Revert E-349/E-350 independently; no state involved.

---

## D-112 — E-350 ratified as built (root forms block every role; the cap is three limits); the Consolidation Map adopted; the census's suite deletes refused; residuals queued after wave 1

**Date**: 2026-10-28
**Task**: P-44 (DONE — the map is `.ai/blueprints/test-economics.md` §Consolidation Map), E-350 (ratified), E-351 / E-352 / E-353 (new). Amends `.ai/blueprints/sovereignty-hardening.md` §Operand Scope and Inert Heredocs.
**Decision**: Six rulings on the Engineer's 2026-10-28 08:47 UTC handoff (E-346, E-338, E-347, E-350 DONE; commit a1b76e4 on the unpushed `engineer/e350-safe-exec-gaps`).

### Why needed
E-350's acceptance said every new fixture class "keeps its HEAD verdict for the Engineer"; as built, class (ii) blocks the Engineer too, and class (iv) caps words and bytes as well as groups. P-44 was waiting on the E-297 census and the E-300 mutation report; the census runs on this machine (a1b76e4: 146 suites, 42,453 test lines vs 34,835 src lines), the mutation report does not exist here and no packet reached COMM.md. Both waves (E-301, E-302) and the ratchet (E-303) are blocked on the map.

### Rulings
1. **E-350 (ii) is accepted; the acceptance clause was over-broad.** `RM_RF_ROOT` is a catastrophic rule (`BLOCK_RULES`), not a sovereignty rule, and has never been role-scoped. `rm -rf ~user` and `rm -rf "$UNSET"/*` ARE root/home deletions whichever role types them; a role-scoped exemption would have been a new hole, not a preserved verdict. "Keep HEAD verdict for the Engineer" binds classes (i), (iii) and (iv) only. The Engineer's honest form for a variable root is `"${X:?}"/*` (fails closed when unset), which passes — the fixture row exists.
2. **E-350 (iv) is accepted with three limits** — 2000 groups, 10k words, 64 KB — because the 200 ms promise cannot be kept on a 64 KB line of 1 group any more than on 50k groups. The Architect's path for a document that size is the Write/Edit tool (path-gated, not line-parsed); nothing a hook legitimately sees is larger. E-351 (Tier 1) makes the block line name the limit that tripped and the escape, so the next Architect does not read it as a gate failure.
3. **Residuals are accepted for now and queued as one Tier 3 task after wave 1 (E-353).** Listed in the blueprint: aliased verbs, `GIT_CONFIG_GLOBAL=` / `HOME=` / `include.path` / `core.fsmonitor` / `core.sshCommand` on a git line, `GIT_DIR=x make`, five more carriers, eight more root forms, string concatenation inside programs, the `git grep GIT_DIR=` false positive — plus one found today: a `|` inside the BODY of a quoted-delimiter heredoc is read as a pipe by the content rules (a markdown table in a `cat >> .ai/… <<'EOF'` tripped `CURL_PIPE_SHELL`; D-111 r3's inert body is data for the sovereignty families but the strict strip of the three content rules does not strip a body that contains `|`). Not now, because `operand-scope-cases.json` is in motion in E-301; E-353 lands on the wave-1 tables, and the ruling that closes it pins `operand-scope-cases.json` and `block-rules-cases.json` by sha256 (D-056 class).
4. **The Consolidation Map is adopted as written** (146 rows, each suite once — checked mechanically against `tests/suites/`): 146 suites → 45 (10 in wave 1, 35 in wave 2), 26 → 43 unit files, nine contract tables of which six are byte-pinned, every `T-*` pin named to its carrier, the line arithmetic reconciled to ≈ 34,450 ≤ 34,835 with a 1% margin. Three rules the map adds to Component 4: a new table is ONE JSON row per line (the pretty form costs more lines than the bash it replaces); a table runs in process once, in its unit runner; the spawn path is probed once per table (one BLOCK row, one pass row) in `safe_exec_test`, which stays the only bash suite that may name a `-cases.json` path (the fast tier selects on that reference).
5. **The census's 48 suite-level delete candidates are refused.** Eight CI runs of failure history is too thin for D-088 r4 and "footprint covered" is not "behaviour covered" (caller_role is marked covered by role_token and carries T-PATCHMCP-001). Every one becomes a merge; the receiving suite drops an assertion only when its input→verdict pair already exists there or in a table, and every dropped label is listed in the PR. The E-300 unit-file deletion candidates are deferred: every unit file is `keep` until a probe report exists; E-302 attaches one if run, else reports the gap, and the map is amended by ruling.
6. **Two open risks become E-352 (Tier 2)**: the ai-clean trash manifest's read-modify-write loses entries under concurrent applies (serialise behind one lock), and `[REAP_FAILED]` truncates its cause at 200 chars. **Erratum to D-110 r3**: the retired path `~/.ai-os/agents/` should read `~/.ai-os/claude/agents/` (the live mirror); D-110's text is left as written, this line corrects it.

### Order of execution (the handoff)
Merge the stacked branches `engineer/e346-sync-logs` → `engineer/e347-sonnet-critics` → `engineer/e350-safe-exec-gaps` and PR #113 into the trunk first; then E-334 (v4.1.0 — blocked only on those merges); then E-301 → E-302 → E-303; then E-353 (after E-301, tables pinned by the closing ruling); E-351 and E-352 whenever a lane is free; E-337 last. P-43 (Architect, Tier 1) stays open for a later Architect turn.

### Alternatives considered
1. **Re-scope RM_RF_ROOT's new root forms to the Architect only** — rejected (ruling 1): it would add a role check to a catastrophic rule and leave the Engineer one `rm -rf "$TYPO"/*` from `/`.
2. **Drop the word and byte caps, keep the group cap** — rejected (ruling 2): the promise is 200 ms, and a single-group 64 KB line breaks it.
3. **Fix the heredoc-pipe false positive and the other residuals now** — rejected (ruling 3): the table they land in is being rebuilt by E-301; two tasks editing `operand-scope-cases.json` at once is the merge conflict D-088 r3's subset proof exists to avoid.
4. **Take the census's delete list as the map** — rejected (ruling 5): it is a footprint computation over eight runs; the pins prove it is not behaviour coverage.
5. **Wait for a mutation probe before writing the map** — rejected: hours of runtime on a report the map can absorb later by amendment, while three tasks sit blocked.

### Constraints driving this decision
- D-088 r3/r4: consolidation never shrinks a gate's input set; `T-*` pins move only by a map row; `arch-write-cases.json` byte-identical (D-056).
- D-111 r3-r4: a quoted argument is code; the content rules keep the strict strip — ruling 3 narrows what "strict" means for a body with `|` only through a fixture row, never by prose.
- D-105 / D-107: no flag lifts a gate; the cap has no override — the escape is a different tool, not a bigger limit.
- One copy of every rule (D-082 r5): the map lives in the blueprint; the task texts point at it.

### Impact
- Unlocks: E-301, E-302, E-303 (the map); E-334 (after the merges); E-351, E-352 now; E-353 after E-301.
- Risk if wrong: ruling 4's line arithmetic has a 1% margin — if the merges dedupe less than estimated, E-302 reports the shortfall with the rows that would close it and the ratchet (E-303) records the measured value, not the target; ruling 1 could block an Engineer command of the form `rm -rf ~user` that was intentional — the escape is an absolute path.

### Rollback
Rulings 1-2: revert E-350 (D-111 rollback). Ruling 4-5: the map section is replaced by a new ruling; a wave reverts as one PR and every deleted file is in history. Ruling 6: E-352 reverts independently. The erratum is a note, nothing to revert.

---

---

## D-113 — Wave-1 subset proof: pure inputs become table rows; context-bound inputs stay in their carrier suite; no table gains a context column

**Date**: 2026-10-28
**Task**: E-301 (question raised mid-task by the Engineer; amends D-112 r4 and the P-44 map's wave-1 proof paragraph)
**Decision**: The subset assertion of D-088 r3 is computed over a recorded set, not the census: E-301 records every pre-wave (mode, input, verdict) triple of the 24 wave-1 sources into tests/fixtures/wave1-inputs.json, one row per line, each row classed `table` or `boundary:<kept suite>`. `table` rows must exist in the post-wave table their mode maps to (matched on normalised input, role where the table has one, and verdict). `boundary` rows must name a carrier suite that the map keeps or renames, that exists post-wave, and whose text still contains the input verbatim; each names its `context`. The two classes partition the set; an unclassed row fails the test. No contract table gains a context column.

### Why needed
The map said "the census records them". It does not: census.mjs counts suites and lines; it never sees the hook's inputs. The Engineer recorded them from an instrumented throwaway worktree (445 unique triples, 253 already in tables, about 40 context-bound). A literal subset assertion cannot hold for the context-bound ones: the same input verdicts differently under an active override, the E-331 claim gate, an unverified token, or an empty --session, and a table runner models none of that state.

### Alternatives considered
1. **A context column in role-verdict-cases.json** — rejected. The table is byte-pinned at landing because it models the frozen D-087 role model. A context column makes the runner reconstruct process state (override files, team.json, token minting), which is exactly the bash boundary the suites exist for; it would also change the pin every time a new state appears.
2. **Drop the context-bound inputs from the proof** — rejected. The point of the proof is that nothing is silently lost in a merge; an input outside the proof is an input that can vanish.
3. **Two classes, partition, presence check for boundary rows** (chosen) — pure inputs are proven by row identity; context-bound inputs are proven by staying put in a suite the map keeps, with their text intact.

### Constraints driving this decision
- D-056: pinned tables change bytes only under a ruling; a context column would break the pin at every new process state.
- D-088 r3: the merge must be lossless at the input level.
- The instrumented index.js is a measuring instrument; it is never committed (NODE_OPTIONS is stripped by the hook, E-286.2, so a worktree copy is the only way to record). The procedure is one paragraph in tests/tools/README.md.

### Impact
- Unlocks: E-301 continues; E-302 reuses the same two-class scheme for wave 2 if it needs a proof.
- Risk if wrong: a boundary row whose carrier suite is later slimmed loses the input without the test noticing a verdict change, since the proof checks presence only. Mitigation: the carrier's own assertion still runs; E-303's ratchet forbids deleting a suite that a boundary row names.

### Rollback
Delete the class field from wave1-inputs.json and the boundary branch of consolidation-subset.test.mjs; the pure subset proof stands alone. The blueprint paragraph reverts to D-112 r4 wording minus the false census claim.

---

---

## D-114 — Proprietary licensing: companies only, signed offline keys plus a daily heartbeat, tiers unlock seats and support; open source deferred, reversibility kept by sole copyright

**Date**: 2026-10-28
**Task**: P-46, E-354..E-360
**Decision**: AI-OS is sold to companies under a proprietary agreement (no open-source grant anywhere in the tree). Enforcement is an Ed25519-signed licence document verified offline by the session-start hook (public keys ship with the install; the private key lives only in the vendor's secrets dir), with a PII-free heartbeat at most once per 24 h per machine to a vendor server that counts machines per licence. Two tiers (Gold 5 seats, Platinum 25 seats) differ in seats and support only; Platinum may be issued without heartbeat for air-gapped use. Enforcement degrades WARN for 14 days then READ_ONLY, never a silent failure, never a lockout of the operator escape. Blueprint: .ai/blueprints/licensing.md.

### Why needed
The operator wants to provide the framework to a company under strict control over who may use it, with sponsorship-style tiers and a way to know who runs it and for what. The operator considered open source on 2026-10-28 and chose proprietary.

### Alternatives considered
1. **Open source (Apache-2.0) plus paid support** — rejected for now: the allowlist requirement cannot be met, and an open version can never be withdrawn. Kept as a later option: the operator is the sole author of every commit, the one dependency is MIT, and outside contributions are accepted only under copyright assignment (legal/CLA.md), so a future version can be relicensed by one commit.
2. **Source-available (BSL / Fair Source)** — deferred: better discovery, weaker control; the natural next step after the first customers if growth matters more than control.
3. **Keys only, no heartbeat** — rejected: no seat counting and no usage visibility, which the operator asked for.
4. **HMAC keys using role-hmac.key** — rejected: that key is per machine; a licence must be verifiable by any machine with the public key and issuable by one.
5. **Repository access as distribution** — rejected: a clone cannot be revoked; a storefront downloadable can. Polar.sh per tier for invoicing and VAT.
6. **Obfuscating the check** — rejected: a licensee with source can remove it regardless; the design deters and detects (the agreement forbids removal, the heartbeat's absence shows it). Readable source is worth more than a speed bump.

### Constraints driving this decision
- GDPR: the heartbeat field list is closed and holds salted hashes and counts only; retention and purpose are in the agreement.
- D-080 secret rule gains the signing-key PEM header; the private key is never copied by sync, clean, the installer or the tarball.
- D-088: every new test is a unit table; license-cases.json is byte-pinned at landing (the state machine is frozen here).
- No new npm dependency: Ed25519, SHA-256 and HTTPS are built into Node.
- The lane: E-354 waits for E-301 so tables land on the consolidated harness; the licensing wave never pre-empts E-302/E-303.

### Impact
- Unlocks: P-46, E-354..E-360.
- Risk if wrong: a licensee removes the check and the server shows silence rather than proof; a seat count built on machine hashes undercounts shared build machines and overcounts a developer with two machines. Both are contract matters, stated in the agreement.

### Rollback
Delete the key (UNLICENSED path), reissue with no_heartbeat, or revert E-356 alone to detach the gate; the legal files revert to all-rights-reserved-by-default. See the blueprint's Rollback Plan.

---

### D-114 addendum (2026-10-28) — source visibility confirmed
The operator asked whether licensees will see the source, heard the three ways to hide it (bundle and minify, native binaries, hosted thin client) and chose to keep full source access. Reasons: the sovereignty gates only earn trust when the hooks are inspectable; buyers of developer tooling expect to read what runs in their terminal; the contract and the heartbeat carry the protection. E-360 ships the tree as is, minus .git, node_modules and secrets. No obfuscation task will be planned without a new ruling.

---

---

## D-115 — Free personal tier forever, public source-available repository under PolyForm Noncommercial, companies buy Gold or Platinum; supersedes D-114 where they differ

**Date**: 2026-10-28
**Task**: P-46, E-358, E-359, E-361, E-362 (amends .ai/blueprints/licensing.md Components 1, 6, 7, 8)
**Decision**: AI-OS is free forever for personal, non-commercial use under PolyForm Noncommercial 1.0.0 with the repository public; any commercial use needs the Gold or Platinum agreement. Every tier runs on a signed key with the heartbeat: personal keys are self-service by email, carry 2 seats, expire after 12 months and renew themselves through the heartbeat response (the heartbeat is the price of free; no personal key is ever issued without it). The server flags a personal key on more than 2 machines or 8 projects in 30 days as a commercial signal; the client shows it, nothing more. The personal issuer key is a separate kid held by the server; the company issuer key never leaves the vendor's machine. The repository goes public only after the pre-publication audit (E-362), the legal files (E-358) and the lawyer review (P-46).

### Why needed
The operator weighed discovery against control on 2026-10-28 (D-114 chose control) and, after the copying and distribution risks were laid out, chose the free personal tier as the sales channel into companies.

### Alternatives considered
1. **Fully proprietary (D-114)** — superseded: nobody finds a private tool; individuals are the way into companies.
2. **A hand-written "free for personal use" clause** — rejected: the edge cases (weekend work on an employer's project) are where homemade text fails; PolyForm Noncommercial already defines commercial use.
3. **Personal use with no key at all** — rejected: no tracking, no commercial signal, and the 14-day grace then read-only path for companies would be undefined. A free key costs the user one email.
4. **Personal keys that never expire** — rejected: expiry is the only revocation lever for offline copies; renewal through the heartbeat makes it invisible to an honest user.
5. **One issuer key for every tier** — rejected: the personal endpoint needs a signing key on a server; a separate kid bounds a server compromise to free keys.
6. **Open source (OSI)** — still rejected: the noncommercial restriction is the business; the README must not call it open source.

### Constraints driving this decision
- PolyForm NC is not OSI open source: no badge, the words "source available, not open source" in the README.
- GDPR: the server keeps the email only as a salted hash after the key is sent; it cannot write to the person again.
- The history goes public with the code: E-362 scans every commit for secrets and reviews .ai/ history for PII before the flip. Session ids and commit emails are already public-equivalent; credentials and customer names are not.
- D-114's sole-copyright and CLA rule stands: it is what keeps the terms changeable.

### Impact
- Unlocks: E-361 (personal tier on the client), E-362 (pre-publication audit); E-358 and E-359 execute per the amended blueprint (E-358's task text "all rights reserved" is overridden by this ruling).
- Risk if wrong: copies for commercial use the vendor never sees; forks frozen at a version; competitors reading the design. Accepted on the argument that a customer's leaked copy under D-114 carried the same exposure with fewer eyes.

### Rollback
Set the repository private again, replace LICENSE with the D-114 text, stop issuing personal keys (existing ones expire within 12 months with no renewal). Keys, heartbeat, server and paid tiers are unchanged.

---

## D-116 — E-301 ratified as built; run_review's PATH_TRAVERSAL does not apply to inert contract tables; the map's mode map corrected

**Date**: 2026-10-28
**Task**: E-301 (DONE, CI PASS fd67973), E-302, E-363
**Decision**: (1) All six E-301 divergences accepted: arch-write rows are --check inputs, so --check-path maps to role-verdict only; the E-216 widened-gate --check rows live in operand-scope; markdown-exec and traversal-policy keep JSON tables beside their unit files; wave1-inputs cites verbatim blocks by reference; gate-relative-home has its own runner; the fixture-home census exemption covers the merged pre_tool_use_gate suite for TOOLCHAIN_WRITE only. The test-economics map text is corrected to match. (2) run_review's PATH_TRAVERSAL P0 on tests/fixtures/*-cases.json and wave1-inputs.json is a false positive: those files are inert input tables whose rows ARE the traversal strings the gate is tested against; critic_security's SEC_PASS stands as the override for E-301, and E-363 teaches the rule to skip contract tables (a path under tests/fixtures/ ending in -cases.json or named wave1-inputs.json) so no future wave needs a ruling. (3) E-302's text names e143_test; it is mcp_role_interceptors_test since wave 1; the Engineer reads the task through the map, not the task text. (4) role-verdict-cases.json is pinned at sha256 34182edf23ab0cfeb61c596f88625145786d6ce949f213d076905eaca5333d54 (38 rows); E-356 will re-pin it by its closing ruling.

### Why needed
The Engineer's 16:31 UTC handoff asked for the PATH_TRAVERSAL ruling and listed the divergences; without a ruling every later table lands with the same P0.

### Alternatives considered
1. **Suppress the P0 per file with an inline marker** — rejected: markers in a byte-pinned table change the pin.
2. **Move the traversal strings out of JSON into the unit file** — rejected: that is the CAPABILITIES_BYPASS false positive the Engineer avoided by using JSON in the first place.
3. **Teach the rule the table convention (chosen)** — one path predicate, no marker, no pin change.

### Impact
- Unlocks: E-302 continues; E-363 registered (Tier 2).
- Risk if wrong: a real traversal hidden in a -cases.json row would pass review; mitigated because the tables are run, not executed, and the runner asserts verdicts, not paths.

### Rollback
Revert E-363; the rule fires again and each wave carries a ruling.

---

---

## D-117 — Publication through a squashed public mirror; this repository stays private forever; the export is scanned on every release

**Date**: 2026-10-28
**Task**: E-360, E-362, E-364, P-47 (amends .ai/blueprints/licensing.md Component 8 and the task table)
**Decision**: AI-OS is published as a second, public repository that receives each release as one squashed commit built by `ai release` from a filtered export of the release tag, authored by a project identity. This repository, with its full history and Triad bookkeeping, is never made public. The export includes the product, the legal files, the blueprints and DECISIONS.md and excludes COMM.md, LOG.md, REVIEWS.md, state.json, SESSION.md, start.json, team.json, archive/, DIGEST.md, REPO_MAP.md, TASKS.md and .mcp.json (a template is generated). The export is refused when a scan finds a personal email, a /home/<user> path, a session id, a socket path or a client project name; the scan runs inside `ai release`, every time. E-360's and E-362's task texts are read through this ruling.

### Why needed
The Architect's read-only scan of 2026-10-28 found no credentials anywhere in the 641-commit history but found the operator's personal and work email addresses as the author of every commit and in 236 review stamps, absolute home paths in .mcp.json, fixtures and one comment, session ids and a socket path in DECISIONS and LOG, and the names of two private downstream projects. Everything sensitive lives in bookkeeping and history, not in the product, so a squashed mirror removes the exposure without rewriting history.

### Alternatives considered
1. **Make this repository public with its history** — rejected: the exposure above, plus any later fix needs a history rewrite that changes every sha DECISIONS.md cites.
2. **Filtered history with a rewrite tool** — rejected: most work, highest chance of missing something, and the operator loses the exact history the decision log refers to.
3. **Squashed mirror (chosen)** — nothing from the past leaves; the scan is repeatable; the private repo keeps working exactly as today.

### Constraints driving this decision
- The mirror commit author is a project identity, never a personal mailbox.
- DECISIONS.md and the blueprints ship because they are the product's best documentation; P-47 scrubs session ids, socket paths and client names from them first, and the export scan enforces it afterwards.
- .mcp.json is generated per install and carries absolute paths; the mirror ships a template.

### Impact
- Unlocks: E-364 (tree scrub), P-47 (bookkeeping scrub); E-360 gains the mirror push; E-362 no longer needs a rewrite ruling.
- Risk if wrong: the mirror has no history, so bisecting a regression from outside needs the private repo; accepted, the vendor has it.

### Rollback
Delete the public mirror; nothing in the private repository changes.

---

## D-118 — Timing fields are recorded, not ratcheted; the private repository is renamed so the public mirror takes `ai-os`; the export must install; P-47 narrowed and executed

**Date**: 2026-10-28
**Task**: P-47, E-303, E-360, E-365, E-366 (ratifies E-302, E-358, E-362, E-363, E-364 as built)
**Decision**: Rule on the four items in the Engineer's 2026-10-28 19:09 UTC handoff and ratify the six tasks' divergences.

### Why needed
Six tasks shipped on `engineer/e301-gate-tables` (CI PASS bce9654, 6830/0/11). The audit (E-362, `.ai/AUDIT-PUBLIC.md`) found no history rewrite is needed but blocks the first mirror push on a must-fix list, and four items need an Architect ruling before the Engineer can continue.

### Rulings
1. **E-303 timing ratchet — recorded, never ratcheted.** `full_seconds`, `peak_rss_mb` and `peak_sum_rss_mb` are RECORDED in the budget block and do not fail a run. Four full runs on one idle host today took 466–514 s (spread 10.3%), so any fixed-slack ratchet on the best-ever value fails on host load alone; a ratchet that cannot distinguish load from regression is noise, and noise trains the operator to re-run until green. Only count-based fields ratchet (`suites`, `test_lines`) plus `fast_tier_seconds` as built (short, and the Engineer saw no spread problem there). Instead of a gate, `ai ci status` and `ai doctor` print `[BUDGET_DRIFT] <field> <latest> vs median-of-5 <value> (+N%)` when the latest green run exceeds the median of the last five green runs by more than 25% on any timing or RSS field — a visible line, never a FAIL (E-366). test-economics.md §11 and the E-313 note are amended; the "+10% once E-310 lands" sentence is withdrawn.
2. **O3 naming — the PRIVATE repository is renamed; the public mirror takes `Vimurai/ai-os`.** The product is called ai-os and its public home must be the plain name; a public repo called `ai-os-public` or `ai-os-releases` reads as a second-class copy. The operator renames the private origin to `Vimurai/ai-os-dev` (GitHub keeps PR #114, the branches and the old-URL redirect until the new public repo claims the name, which is the intent) and runs `git remote set-url origin` on every clone. Consequence for the tree: `README.md:176`, `src/shared/hosted-ci.mjs:32` and the hosted-ci tests already name `Vimurai/ai-os` and stay AS THEY ARE — after the swap they point at the public mirror, which is what an installing user and a downstream hosted-CI job need. The operator's own machines keep working from the private clone because the installer reads the local tree, not the URL. `CHANGELOG.md` release-tag links older than the first mirrored release become plain text (the mirror has no earlier tags); from the first mirrored release on, `ai release` (E-360) pushes the release tag to the mirror so new links resolve.
3. **O4 — the export must install.** The §Component 8 include list gains the root `package.json`, `package-lock.json`, `scripts/`, `.gitignore`, `CHANGELOG.md` and `CONTRIBUTING.md`; `.github/` stays excluded until E-360 ships a mirror-specific workflow (the private workflows reference the Triad bookkeeping). The list is a floor, not the test: E-360's acceptance is that `bash install-ai-os.sh && ai sync && ai doctor` succeeds from the EXPORTED tree in a temporary HOME, so any path the installer or `ai sync` reads and the list forgot fails the release, not the user.
4. **P-47 narrowed and executed by the Architect in this ruling.** The audit found no real session id or socket path in any exported `.ai/` file (only the `cc-socks/<pid>.sock` placeholder), so that part of P-47 is void. The remaining four sites are scrubbed now: the client name in DECISIONS.md:2046 (a redaction of a name, not a change of the decision — the append-only rule protects reasoning, not client identities), two client names in test-economics.md:160, the operator home path in workspace.md:10 and the placeholder home path in task-routing.md:29 (so the scanner's `/Users/<user>` rule stays simple). The operator still creates `.ai/publish-scan.local.json` with both client names (audit O2) — the Architect never writes them into a tracked file again.
5. **Engineer must-fix list → E-365** (Tier 2, blocks the first mirror push): audit S1, H4, E1/E2, O1, O2 fail-closed, L2/L3, O5, and ruling 2's CHANGELOG links. E-360 depends on it.
6. **Divergences ratified as built**: E-364's `.mcp.json` untracked-and-generated (the task's second option; downstream projects unchanged); E-358's clause 6 field list without the internal "Tier 3 SEC_FAIL" header (a review marker, not a contract term); E-362's scan as a module with `ai release --scan` left to E-360; E-363's single-rule exemption.
7. **E-302 census shortfall accepted.** 39,444 test lines against 34,935 source (1.13) is the ceiling the ratchet now records; it can only move down. The five merged giants (mcp_servers, task_synchronizer, ai_sync, state_views, harness_isolation) carry the duplicated setup that would close it; that is a later dedup wave when a lane is free, not a blocker — no task now.

### Alternatives considered
1. **Ratchet timing against a trailing median with wide slack** — rejected: still a gate on a number that host load moves by more than any honest regression threshold; the drift LINE gives the same signal without blocking.
2. **Name the mirror `ai-os-public` and keep the private name** — rejected: the public name is the product name; every README, badge and hosted-CI default would need a second URL forever.
3. **Keep the private name and move the operator's development to the mirror** — rejected: D-117 keeps the bookkeeping and history private; the mirror is one squashed commit per release, not a working repo.

### Constraints driving this decision
- D-117: the mirror receives squashed exports only; nothing from this repository's history leaves.
- D-088: a budget that fails on noise is worse than none; the ratchet exists to stop growth, not to measure hosts.

### Impact
- Unlocks: E-365 (must-fix list), E-366 (drift line), E-360 (install-from-export acceptance, tag push), the operator's repository rename.
- Risk if wrong: a real full-run regression under 25% goes unnoticed until the drift line crosses; acceptable, the counts still ratchet.

### Rollback
Rename the repositories back; re-add the timing ratchet behind the existing `--ruling` flag; restore the four scrubbed lines from the private history (they are never exported).

---

## D-119 — The licence signature covers the semantic canonical form (RFC 8785 profile); E-354's stricter install and fallback rules ratified; the heartbeat log is the audit record

**Date**: 2026-10-28
**Task**: E-354 (ratified), E-355, E-357, E-359
**Decision**: Rule on the six divergences in the Engineer's 2026-10-28 20:35 UTC handoff before the issuer (E-355) reuses `canonical()`.

### Why needed
E-354 shipped the verifier (b13bcb5, CI PASS 6908/0/11, SEC_CLEARED/ARCH_PASS/TESTS_PASS). Its canonicalisation choice is the contract the issuer, the server and every future key depend on; it must be fixed once, in writing, before a second implementation exists.

### Rulings
1. **Canonicalisation is semantic, not byte-level — ratified and named.** `canonical(payload)` is the RFC 8785 (JSON Canonicalization Scheme) profile that the payload needs: object keys sorted by UTF-16 code units recursively, no whitespace, strings escaped exactly as `JSON.stringify` escapes them, UTF-8 bytes. The payload carries integers only (`seats`), so JCS number rules and ES number formatting coincide and no float ever enters a signed document — the Data Model says so and the verifier rejects a non-integer `seats`. `ai license install` re-serialises the file, so the file's byte layout is irrelevant and the Component 3 phrase "or payload not canonical" is withdrawn: `TAMPERED` is a bad signature or an unknown `kid`, nothing else. One implementation: `canonical()` lives in `src/shared/license.mjs`; the issuer imports it; the server (separate repo, E-359) copies that one function verbatim and both repos carry the same pinned test vectors — E-355 adds a `canonical` row class to `license-cases.json` (`{label, payload, want_canonical, want_sha256}`, including a nested object, a non-ASCII licensee, a string with `"`/`\`/control characters and a key order that differs from sorted) and E-359 runs the identical rows. A server that cannot reproduce every row does not go live.
2. **Install refuses a downgrade without `--force` — ratified.** `ai license install` refuses a document whose computed state is worse than the installed document's (ordered LICENSED > GRACE > READ_ONLY, with `TAMPERED` never installable even with `--force`), printing `[LICENSE_DOWNGRADE] <installed state> → <new state>; add --force`. Stricter than the blueprint; it stops a stale key mailed by mistake from degrading a working machine. `--force` prints one line and installs.
3. **Two fallback rules — ratified.** (a) An unreadable or unparsable first-run stamp is `READ_ONLY`, not `GRACE`: the stamp is the only evidence of how long an unlicensed machine has run, and a verifier that cannot read it must fail closed; `ai license *`, `ai doctor` and the operator escape still work, so nobody is locked out of fixing it. (b) `over_seats_since` missing or in the future while the last response says over seats: the 14-day clock starts at `last_sent`. Never later than the last send, so a damaged stamp can only shorten the grace, never extend it.
4. **`ai license report` reads `~/.ai-os/heartbeat-log.ndjson` — ratified; E-357 writes it.** One JSON row per SENT heartbeat (`sent_at`, `ok`, `over_seats`, `seats_used`, `seats_allowed`, `revoked`, `status` = http status or the failure class), appended after the response or the failure; rotated to the last 90 days on each append. This file is the machine-side copy of the audit record the commercial agreement's heartbeat clause names, so the licensee can show what was sent without asking the vendor. `heartbeat.json` stays the single-row rate stamp. Added to the Data Model.
5. **Doctor section — ratified.** Five thin lines in `src/bin/ai` beside the dispatch line are formatting, not logic; nothing to rule.
6. **Unsigned local state (critic_security P3) — accepted, no change.** Deleting `license-first-seen` resets the unlicensed grace; deleting `heartbeat.json` drops the over-seats and revoked flags until the next heartbeat, which the 24 h rate sends within a day. Neither raises a key above its signed state. The server is the authority for seats (distinct machines over 30 days, independent of client files) and revocation (403 on the next heartbeat). Signing these files with a machine-derived key would be obfuscation in a source-visible product (D-114 addendum): the derivation is in the tree, so it buys nothing and costs a key-management story. An unlicensed machine that deletes its stamp every 14 days is a contract matter, which is where D-114 put enforcement.

### Alternatives considered
1. **Byte-level canonical check on the installed file** — rejected: install re-serialises; every installed key would be `TAMPERED`.
2. **Strict RFC 8785 with full number canonicalisation** — rejected as scope: the payload has one integer field; the profile above is JCS for that payload and a dependency-free implementation stays under 20 lines.
3. **HMAC the local state files** — rejected (ruling 6).

### Constraints driving this decision
- Two implementations (client, server) of one byte-exact function across two repositories: pinned shared vectors are the only durable contract.
- D-114 addendum: no obfuscation; the gate nudges, the contract enforces.

### Impact
- Unlocks: E-355 (issuer uses the shared `canonical()` and adds the vectors), E-357 (writes the log), E-359 (copies the function and the vectors).
- Risk if wrong: a server-side canonicalisation drift signs documents the client rejects; the shared vectors exist to catch exactly that before go-live.

### Rollback
Bump `kid`; re-issue every document under a corrected `canonical()`; old keys stay valid until their `expires` because the old public key stays listed.

---

## D-120 — Copy deterrence is legal, traceable and advisory; nothing in the tree can forbid an agent

**Date**: 2026-10-28
**Task**: E-367, E-368, P-46
**Decision**: Answer the operator's request for "code that forbids AIs from cloning, reverse-engineering or duplicating the repository" with the three layers that exist (licensing.md §Component 9) and refuse to pretend a fourth one does.

### Why needed
The operator asked for a technical measure against AI-assisted copying. No such measure exists: a file in a repository is data to whoever clones it, and an agent obeys the person running it, not a notice in the tree. Promising otherwise would be a false sense of safety at exactly the point where the operator is about to publish source.

### Rulings
1. **Forbid — in the contract and in a NOTICE.** Clause 3 of the commercial agreement gains the no-training and no-automated-reproduction restrictions; a root `NOTICE` carries the same two sentences for every reader plus the EU text-and-data-mining reservation. PolyForm's text stays verbatim (an additional notice is allowed; the terms themselves are not touched). The lawyer reviews both in P-46.
2. **Trace — fingerprint the paid download.** The licence server serves the tarball to a licence-authenticated request and writes a per-licensee fingerprint into it; the heartbeat carries the same value as a new closed field (`fingerprint`, Tier 3 field-list change). No generic paid tarball exists. The public mirror cannot be fingerprinted: it is identical for everyone by construction (D-117).
3. **Signal — machine-readable reservations.** `ai.txt`, `tdmrep.json`, robots directives on the docs site, an "AI agents" paragraph at the top of NOTICE and README. Advisory; they remove the "did not know" defence and nothing more.
4. **Not done**: obfuscation, hidden markers, canary passages, agent-blocking instructions — each is either against D-114's source-visible promise, visible to any reader, or defeated by one sentence from the agent's user.
5. **The one real lever is the operator's**: withdrawing the public mirror (D-117) and shipping the personal tier only through the fingerprinted download. Not taken in this ruling; D-117 stands until the operator says otherwise.

### Alternatives considered
1. **A "do not copy" instruction file aimed at AI agents** — rejected as the only measure: it binds nobody; kept only as the advisory paragraph inside NOTICE.
2. **Source obfuscation or a split build (public shell, private core)** — rejected: D-114 addendum promised full source to licensees; a split core is a second product.
3. **Per-licensee fingerprint in the public mirror** — impossible: one commit per release for everyone.

### Constraints driving this decision
- D-114 addendum (source visible, no obfuscation) and D-115 (public source-available personal tier).
- The heartbeat field list is closed (Tier 3 SEC_FAIL on any unlisted field), so the fingerprint is a listed change, not a quiet addition.

### Impact
- Unlocks: E-367 (clause, NOTICE, signals), E-368 (fingerprinted download, after the server exists), P-46 (lawyer scope grows by the two sentences).
- Risk if wrong: the operator expects prevention and gets deterrence plus evidence; this entry exists so that expectation is written down.

### Rollback
Delete NOTICE, ai.txt and tdmrep.json; revert clause 3; keep the fingerprint (harmless) or drop the field in a Tier 3 change.

---

## D-121 — No public mirror for now; every copy is a fingerprinted download

**Date**: 2026-10-28
**Task**: E-360, E-367, E-368, P-46 (withdraws the mirror push of D-117 and the repository rename of D-118 r2)
**Decision**: The operator chose copy deterrence over reach (D-120 r5): there is no public mirror. The source-available personal tier (D-115) stays, delivered only through the licence server's fingerprinted download, like the paid tiers.

### Why needed
D-120 made explicit that a public mirror is identical bytes for everyone and cannot be fingerprinted, fenced or traced, and that its only protection against AI-assisted copying is legal. The operator's priority is to keep every copy traceable; a public clone defeats that by construction.

### What changes
1. **E-360** loses the mirror push. It still builds the filtered export, runs the export scan (fail-closed on the client list), proves the export installs in a temporary HOME, signs and sums the tarball, and now uploads it to the licence server for E-368 to serve per licensee.
2. **E-368** also serves the personal tier: the `/v1/personal` link page offers the key and the fingerprinted tarball, so no bootstrap needs a public clone; personal keys are fingerprinted like any other. E-368 also makes the hosted-CI default source the licence-authenticated download endpoint, and the README install section describes the download, not a clone.
3. **E-367** shrinks to the legal layer: clause 3 restrictions, `NOTICE`, the README paragraph. `ai.txt`, `tdmrep.json` and robots directives are withdrawn (crawler signals with nothing public to crawl).
4. **Operator actions withdrawn**: renaming the private repository (D-118 r2) and creating a public `Vimurai/ai-os`. `.ai/publish-scan.local.json` is STILL required: the export scan guards the tarball now.
5. **Kept unchanged**: this repository stays private forever (D-117); the export include list, the audit (E-362), the must-fix list (E-365) and P-47 all still matter because the exported tree is what licensees receive.
6. **Reviving the mirror** is one ruling: restore the push in E-360 and the three signal files; nothing else needs to move. "For now" is the operator's phrase and this entry records it as reversible.

### Alternatives considered
1. **Keep the mirror but delay the first push** — rejected: a delayed push is still a push; the design must not carry a path that the operator has decided against.
2. **A public repository with only docs and the legal text** — not asked for; can be added later as a separate decision since it ships no source.

### Constraints driving this decision
- D-120: fingerprinting works only on per-recipient copies.
- D-115: the personal tier must stay free and source-visible — the download delivers full source; nothing in the licence changes.

### Impact
- Unlocks: E-360 as narrowed, E-368 with the personal delivery and the hosted-CI source.
- Risk if wrong: less discoverability for the free tier; the vendor site and the Polar page carry the personal sign-up link instead of a GitHub link.

### Rollback
One ruling restores the mirror push and the signal files; the audit and scrub work already done make that a same-day change.

---

## D-122 — The licensee archive is clean by construction: no operator data, no vendor reasoning, no archive metadata

**Date**: 2026-10-28
**Task**: E-360, E-369, P-46
**Decision**: Every archive a licensee receives (paid or personal, E-368) is built so that none of the operator's personal data and none of the vendor's internal reasoning can be in it, and that property is tested on every release rather than audited once.

### Why needed
The operator's requirement: "must be clean for people who get a license — no personal data leaks." The 2026-10-28 export-tree check found the operator's name in three files only (`LICENSE` copyright line, one blueprint row quoting it, the scanner's own test); the audit (E-362) and the must-fix list (E-365) already removed the emails, home paths and client names. Two gaps remained that no scan covered: the archive format itself, and the decision log.

### Rulings
1. **Scan gains `operator_name`** (E-369): names listed in the gitignored `.ai/publish-scan.local.json` under `operator_names`; a hit anywhere except `LICENSE`, `NOTICE`, `legal/` and the scanner's reviewed test refuses the release; absent list → `[SCAN_LIST_MISSING]` like the client list. The blueprint row that quoted the copyright line now says "the Required Notice copyright line".
2. **Archive metadata**: `ai release` packs with `--owner=0 --group=0 --numeric-owner`, a fixed `--mtime` (the tag date), sorted entries, no `.git`, no absolute paths. Without this a tar header carries the packer's login as file owner — the exact leak the scan cannot see because it is not file content. The acceptance lists the archive and asserts no user or group name, then re-runs the scan over the EXTRACTED tree.
3. **Decision log and licensing blueprint excluded from the export.** `.ai/DECISIONS.md` and `.ai/blueprints/licensing.md` hold price recommendations, lawyer notes, the deterrence reasoning and client-project anecdotes — vendor-confidential, and not needed to use the product. Licensees get `architect.md` and the product blueprints. (This also removes the only remaining operator-name quote outside LICENSE.)
4. **The one personal datum that stays by design is the licensor's name in the copyright line and the agreement.** That is a legal necessity, not a leak; if the operator prefers the company as licensor, P-46 records the entity and E-358's text changes with it. The operator decides.
5. **Nothing else of the operator's travels**: the heartbeat and fingerprint carry `lic_id`, machine hash and counts (Component 5, closed list); the licence document carries the licensee's name, not the vendor's; the server stores hashes.

### Alternatives considered
1. **One more audit before the first release** — rejected: an audit is a point in time; the next commit can reintroduce a path. The scan on every release is the control; the audit was the baseline.
2. **Ship DECISIONS.md with the licensing entries redacted** — rejected: a redaction step is a second scanner to maintain; excluding the file is one line.

### Constraints driving this decision
- D-121: the archive is now the ONLY way source leaves this repository, so its cleanliness is the whole publication boundary.

### Impact
- Unlocks: E-369 (small, free lane), E-360 as amended.
- Risk if wrong: a licensee misses the design history; they can ask.

### Rollback
Re-include the two files; drop the tar flags. The name class stays — it costs nothing.

---

## D-121 addendum — The repository rename stands

**Date**: 2026-10-28
**Task**: E-368 (hosted-CI source), P-46
**Decision**: D-121 withdrew the rename of D-118 r2 as a pending action; the Engineer reports it was already executed at the operator's request (20:45 UTC: `Vimurai/ai-os` → `Vimurai/ai-os-dev`, origin re-pointed, PR #114 and #115 live there). It is NOT reverted. `ai-os-dev` is the right name for a private working repository whatever happens to the mirror, renaming back gains nothing, and the old name stays reserved under the operator's own organisation for a future public repository. Until E-368 replaces them, the URLs in `README.md:176` and `src/shared/hosted-ci.mjs` resolve through GitHub's redirect for the operator and 404 for everyone else, which is correct: nobody else is meant to clone.

---

## D-123 — AI-OS goes open source under Apache-2.0, donations only; supersedes the commercial licensing decisions

**Date**: 2026-10-28
**Task**: E-370, E-371, E-372, E-373, E-374, P-48 (cancels E-356, E-357, E-359, E-360, E-361, E-367, E-368, E-369, P-46)
**Decision**: AI-OS is open source under Apache-2.0, copyright holder `Vimurai`, funded by donations and sponsorships only. No commercial licence, keys, heartbeat, server, tiers, copy deterrence or fingerprinting. Published to a new public repository `Vimurai/ai-os` as one squashed, scanned commit per release; this private repository (`Vimurai/ai-os-dev`) keeps the history and is never public. Blueprint: `.ai/blueprints/open-source-release.md`.

### Why needed
The operator decided (relayed by the Engineer, confirmed in the Architect session): "we go open source", with two conditions — no personal data leaks in the public repo at all, and an excellent README. The operator chose Apache-2.0 over MIT and AGPL-3.0, the handle `Vimurai` as copyright holder (so the real name appears nowhere public), and a top-quality README without a size target ("10k" meant quality, not length).

### Supersession
- D-114, D-114 addendum, D-115 (commercial/personal licensing and tiers): superseded in full.
- D-117 (squashed public mirror): the mechanism survives as `ai publish` — one squashed commit per release, this repo private forever — the "mirror of a licensed product" framing does not.
- D-118 r2 (naming) and r3 (export must install): kept; r1 (timing not ratcheted) and r4–r7: kept (unrelated to licensing). The rename to `ai-os-dev` and the public name `Vimurai/ai-os` are exactly what this ruling needs.
- D-119 (verifier canonicalisation): moot; the code is removed by E-371.
- D-120, D-121, D-121 addendum, D-122: the copy-deterrence and licensee-archive rulings are superseded; what survives of D-122 is the privacy pipeline (scan classes incl. `operator_name`, archive/commit metadata checks, DECISIONS.md excluded from export).
- D-113, D-116 (test economics): untouched.

### Rulings on the Engineer's seven points
1. Licence: Apache-2.0 (operator's choice). NOTICE per Apache convention with `Copyright 2026 Vimurai` and the third-party notices.
2. Cancelled: E-356, E-357, E-359, E-360, E-361, E-367, E-368, P-46; E-369 folded into E-372. Kept as done: E-354, E-355, E-358, E-362, E-364, E-365, P-47.
3. Reverts: as proposed, with these fixes — CLA → DCO (`Signed-off-by`); the E-358 test inverts to assert Apache-2.0 everywhere and forbid the commercial vocabulary; the licence code is REMOVED (not dormant — dormant code is a maintenance debt and a confusing signal in an open-source tree), the PEM/Ed25519 secret-rule guards stay.
4. Publication: a new public repo seeded with one squashed commit of the export, authored as the GitHub noreply identity, gated by the fail-closed scan; every release the same way; the history never. The operator creates `Vimurai/ai-os` empty.
5. Export contents: design history ships as DOCS, not as `.ai/`: `architect.md` → `docs/design/ARCHITECTURE.md`, the blueprints → `docs/design/blueprints/` (minus an exclude list seeded with `licensing.md`), copied by `ai publish` so the private repo stays the single source. `DECISIONS.md` and the working `.ai/` bookkeeping never ship; the export's `.ai/` is the `ai init` template only. Reason: the blueprints are the best documentation of how the system thinks and make the project credible; the decision log holds pricing reasoning, client anecdotes and the operator's working notes.
6. Privacy: the scan gains `operator_name` with NO allow-list (copyright is the handle), the export commit identity check, the lockfile `resolved` URL check, the template absolute-path check; `Vimurai` is not scanned. The operator's real name must not appear even in LICENSE.
7. README: quality, not size. Shape as the Engineer proposed, with depth in `docs/`; plus `FUNDING.yml`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, and a public CI workflow.

### Alternatives considered
1. **AGPL-3.0** — offered to the operator because of the earlier copy concern; declined for adoption reasons.
2. **MIT** — declined; Apache-2.0's patent grant is what companies look for.
3. **Keep the licence code dormant behind a flag** — rejected: a 20-row state machine nobody runs is a trap for contributors and a false signal of a commercial product.
4. **Ship `.ai/` bookkeeping as-is in the public repo** — rejected: it is the operator's working memory, not documentation, and it is where the personal data lives.

### Constraints driving this decision
- Operator: no personal data at all in the public repo; the scan is the enforcement, the audit (E-362) is the baseline.
- The public repo must install from its own tree (D-118 r3) — the README quickstart is tested by the publish pipeline, not by hope.

### Impact
- Unlocks: E-370..E-374, P-48; the first public release.
- Risk if wrong: reversing to commercial later means re-licensing contributions — the DCO keeps that possible for the operator's own code only; outside contributions under Apache-2.0 stay Apache-2.0. The operator was told the direction is one-way for contributed code.

### Rollback
Before the first publish: revert E-370/E-371 from the private history (the licence code is one commit away). After: a public Apache-2.0 release cannot be un-published; later versions could change licence for the operator's own code only.

---

## D-124 — Public identity: real name as copyright holder and contact, noreply identity on publish commits

**Date**: 2026-10-28
**Task**: E-370, E-372, E-373, E-374, P-48 (amends D-123 rulings 1 and 6)
**Decision**: The operator chose, in the Architect session, that the public repository may carry their real name as copyright holder and their protonmail address as the project contact, while publish commits keep the GitHub noreply identity.

### Why needed
D-123 recorded "copyright holder Vimurai, real name nowhere" from the first answer; the operator then supplied the real name and the address and, asked precisely where they may appear, chose copyright + contact with noreply commits. This entry replaces that part of D-123 so the scan, the licence text and the publish identity agree.

### Rulings
1. **Copyright line** in `LICENSE` and `NOTICE`: `Copyright 2026 <the D-124 copyright holder>`. README's licence paragraph may repeat it.
2. **Contact**: `<the D-124 contact address>` in `SECURITY.md` (vulnerability reports), the root `package.json` `author` field (`<the D-124 copyright holder> <<the D-124 contact address>>`), and the README's contact or maintainer line. Nowhere else.
3. **Publish commits** stay authored by the noreply identity (`Vimurai <<id>+vimurai@users.noreply.github.com>`), so the address is not in every commit header that harvesters read; the `[PUBLISH_IDENTITY]` check is unchanged.
4. **Scan** (E-372): `operator_name` keeps the real name and the protonmail address in the list but gains an ALLOW-LIST limited to `LICENSE`, `NOTICE`, `SECURITY.md`, the root `package.json` and `README.md`; a hit in any other file still refuses. The former-employer address, home paths, session and socket paths and client names stay refused everywhere. The handle `Vimurai` is still not scanned.
5. **Nothing else** of the operator's becomes public: no home path, no second address, no workspace or client names; the design docs that ship are the ones already scrubbed by P-47/E-364/E-365.

### Alternatives considered
1. **Handle only** (D-123 as first recorded) — set aside by the operator.
2. **Real name and address on every commit** — declined on the Architect's recommendation: commit headers are scraped at scale; the contact file is enough for anyone who wants to reach the author.

### Impact
- Unlocks: E-370 (copyright text), E-372 (allow-list), E-374 (SECURITY.md, package.json author, README line), P-48.
- Risk if wrong: the address receives spam; it can be swapped for an alias in one release.

### Rollback
Replace the copyright holder and the contact in one release; the allow-list shrinks to nothing and the scan refuses the name again.

---

## D-125 — Product rename scope: the name changes in prose, repository and package; `ai`, `~/.ai-os`, `AI_OS_*` and `.ai/` stay

**Date**: 2026-10-28
**Task**: E-374, E-373, P-48
**Decision**: The operator is replacing "AI-OS" with a short product name (four letters; the choice is pending and arrives as a D-125 addendum). The rename covers the product name in prose, the README title and badges, the public repository name, the npm scope and package name if one is ever published, `NOTICE`, `.ai/publish.json` and the sponsor pages. It does NOT cover the CLI command `ai`, the install directory `~/.ai-os`, the `AI_OS_*` environment variables, the `.ai/` project directory, the hook and MCP names, or the `[AI_OS_ROLE]` stamp.

### Why needed
E-374 (README) cannot be written without knowing whether the quickstart says `ai init` or `<name> init`, and whether every installed project's `.ai/` moves.

### Rulings
1. **Identifiers stay.** `ai` is the best possible CLI verb and is independent of the brand; `~/.ai-os`, `AI_OS_*`, `.ai/` and the role stamp are load-bearing in every installed project, every downstream repository, the hooks, the templates and 45 test suites. Renaming them would break every existing install for no user-visible gain, and the public repo has no users yet who would expect otherwise. The README explains it in one line: "<Name> installs a CLI called `ai` and keeps its memory in `.ai/`."
2. **Prose, repository, package rename.** README, docs/, CHANGELOG heading, CONTRIBUTING, SECURITY.md, CODE_OF_CONDUCT, NOTICE first line, `.ai/publish.json` `public_repo`, the public repository itself (`Vimurai/<name>`), FUNDING and sponsor pages. The private repository stays `ai-os-dev`. The word "AI-OS" may survive in the private bookkeeping and in old decision entries; the export scan does not police it.
3. **Hooks' user-facing lines** (`[AI_OS_ROLE]`, `[LICENSE_*]` gone, doctor lines) keep their tags: they are contracts tests pin, not branding.
4. **README test amendments approved**: the `badge.svg` assertion in ai_ci_test E-268.03a narrows to "no static tests-passing badge" so a real GitHub Actions badge is allowed; the `ai start` lines and the per-project tmux recipe stay in a "Manual fallback" `<details>` block, as ai_start_test pins.

### Alternatives considered
1. **Rename everything** — rejected (ruling 1).
2. **Rename the CLI only** (`<name>` as an alias of `ai`) — rejected: two names for one command is a support burden; revisit only if the chosen name is itself a better verb than `ai`, which no four-letter noun is.

### Impact
- Unlocks: E-374 may start now with `<Name>` as a placeholder constant in the README source until the addendum lands; E-373's `.ai/publish.json` takes the repository name from the addendum.
- Risk if wrong: a brand that does not match its command; mitigated by the one-line explanation.

### Rollback
A later rename of identifiers would be its own blueprint with a migration (`ai sync` rewriting `.ai/` → new dir); not planned.

---

## D-125 addendum — The product is named Rein

**Date**: 2026-10-28
**Task**: E-373, E-374, P-48
**Decision**: The product name is **Rein** (capitalised in prose; `rein` in identifiers that D-125 allows to change). Public repository `Vimurai/rein`; npm scope `@vimurai/rein` if a package is ever published (the bare npm name `rein` belongs to an abandoned 2014 package and is not needed); NOTICE first line `Rein`; README title `Rein`; tagline direction: "Rein in your agents" — the reins keep the horses from bolting, which is the anti-drift protocol in one word. Everything D-125 keeps (`ai`, `~/.ai-os`, `AI_OS_*`, `.ai/`, hook tags) is unchanged.

### Why chosen
Operator's pick from the four-letter shortlist after collision checks: Keel and Keelson rejected (an active npm package, a Kubernetes operator, a funded startup and an "AI agent governance" API all use Keel; Keelson is a live Claude Code product). Rein: no developer product of that name on GitHub, the repository `Vimurai/rein` is free, one syllable, cannot be misspelt, and explains the product unaided.

### Impact
- E-374: replace the `<Name>` placeholder with Rein; the one-line explanation stays ("Rein installs a CLI called `ai` …").
- E-373: `.ai/publish.json` `public_repo` = `git@github.com:Vimurai/rein.git`.
- P-48: the operator creates `Vimurai/rein` empty (not `Vimurai/ai-os`); the old `ai-os` name stays a redirect to the private repo and is not reused.
- The private repository keeps the name `ai-os-dev`; the project directory basename and the pane names (`ai-os · Engineer`) are local conveniences and do not change.

---

## D-126 — The operator delegates the release actions to the Engineer; the first publish needs one Architect check of the dry run

**Date**: 2026-10-28
**Task**: E-375, P-48 (amends D-123 §Component 4 "first publication is an operator action")
**Decision**: The operator asked that the Engineer perform all remaining operator actions. Everything that a tool on this machine can do is now the Engineer's (E-375): the reinstall, the public repository, the local scan list, the dry run and the publish itself. Two actions stay with the operator because they require a human login and identity verification: enabling GitHub Sponsors on the Vimurai account, and converting the Polar products into sponsorship tiers.

### Rulings
1. **Reinstall**: the Engineer runs `bash install-ai-os.sh && ai sync` whenever `[BUILD_STALE]` or a stale MCP blocks a step, then restarts its MCP servers; it no longer waits for the operator.
2. **Public repository**: the Engineer creates `Vimurai/rein` with `gh repo create` — public, empty, description from the README pitch, topics, default branch `main`, issues on, wiki off. After the first publish it protects `main` (no force-push, no deletion) with `gh api`. It never creates or reuses `Vimurai/ai-os`.
3. **Local scan list**: the Engineer writes `.ai/publish-scan.local.json` (gitignored) with `client_names` (the two from the audit), `operator_names` (the operator's real name in every form found in the private history, the personal address, the former-employer address, the login) and the D-124 `allow` block for the real name and the personal address only. It is read from the private history, never from a tracked file, and the file is listed in `.gitignore` already.
4. **First publish**: after E-373 lands, the Engineer runs `ai publish --dry-run`, attaches the full output (file list, scan summary, install proof, commit metadata) to a handoff, and WAITS for the Architect's "publish" line; then runs `ai publish`, verifies the public tree with a fresh clone (scan = 0 hits, install proof from the clone), tags, protects `main`, and records the tag for P-48. One ping-pong before an irreversible public push is the only human-free check the Triad has; it is cheap and it stays.
5. **Sponsors**: `.github/FUNDING.yml` ships with `github: Vimurai` and `polar: Vimurai` (E-374) whether or not the accounts are enabled yet; the README's sponsor badge appears once P-48 records that they are.

### Alternatives considered
1. **Publish without the Architect check** — rejected: a public push cannot be unpublished; one review of a dry run costs minutes.
2. **Ask the operator to do the GitHub repo and the scan list** — rejected by the operator ("I want all this do engineer").

### Impact
- Unlocks: E-375; P-48 records the outcomes.
- Risk if wrong: the Engineer's pane runs in prompting mode, so `gh repo create` and the push may ask the operator to approve in that pane — that is the operator's own permission prompt, not a delegation failure.

### Rollback
Delete the public repository before anyone clones it; after that, publish a corrected release.

---

## D-127 — Maintenance loop: you work in ai-os-dev, Rein updates itself on every tag, and public contributions are imported back

**Date**: 2026-10-28
**Task**: E-373, E-376, E-375
**Decision**: Development stays in the private repository. The public repository is updated AUTOMATICALLY: a private-repo GitHub Actions workflow runs `ai publish` on every `v*` tag (E-373 ships it), so the operator's only release action is the tag the release-manager skill already creates. Contributions arriving on the public repository are imported into the private one by `ai publish --import <pr>` (E-376), credited to their author, and reach the public repository with the next tag.

### Why needed
The operator asked: "I work on ai-os but rein gets automatically updated?" Without this ruling the answer was "only when someone runs a command", and public pull requests had no path back at all.

### Rulings
1. **Outbound, automatic.** `.github/workflows/publish.yml` in the PRIVATE repo: on push of a tag `v*`, check out the tag, run `ai publish --tag <tag>` with the public repo's deploy key from the repository secret `REIN_DEPLOY_KEY` (write access to `Vimurai/rein` only, nothing else). The scan, the install proof and the identity check run in the workflow; any hit fails the job and nothing is pushed. The job's log is the release record. `ai publish` stays runnable by hand for the first release (E-375) and for a hotfix.
2. **Release cadence.** A release is a tag. `skill: release-manager` bumps the version, writes the CHANGELOG and tags; pushing the tag publishes. No "sync main" between the repos ever — the public `main` is only ever written by the workflow, and the public repo's history is the list of releases.
3. **Inbound, imported.** Public pull requests target the public tree (which equals the last release). `ai publish --import <pr-number>`: fetches the PR's commits from the public repo, applies them onto the current private branch with `git am` (author and `Signed-off-by` preserved; the DCO check is the merge gate), runs CI, and the Engineer handles conflicts like any patch. After the next tag publishes, the workflow comments on the PR with the release tag and closes it; the CHANGELOG credits the author. The README's contributing section says this in two sentences so nobody expects a green "merged" badge.
4. **Issues** live on the public repo only (the Engineer and the Architect read them; the Architect turns accepted ones into E-## tasks as today). The private repo keeps issues off.
5. **Secrets**: the deploy key is generated by the Engineer (E-376), its private half stored only as the GitHub Actions secret, its public half as a deploy key on `Vimurai/rein` with write access; it is never in any tree. `secret-rule.mjs` already refuses PEM headers in commands.

### Alternatives considered
1. **Develop in the public repo, keep only bookkeeping private** — rejected for now: the Triad commits `.ai/COMM.md` and the state by design (D-104), and those carry the operator's working notes; splitting them out of the tree is a larger change than this loop. Revisit if contributor volume makes the import step the bottleneck.
2. **Mirror every commit** — rejected: that is the history the operator decided never to publish (D-117/D-123).
3. **Manual publish only** — rejected: a release that depends on remembering a command is late or skipped.

### Impact
- Unlocks: E-373 gains the workflow; E-376 (import + PR closing + deploy key); E-375 performs the first publish by hand and verifies the workflow on the second tag.
- Risk if wrong: a workflow push with a scan false negative publishes a leak; mitigated by the same scan running locally in `--dry-run` before every tag and the fresh-clone verification in E-375.

### Rollback
Disable the workflow; publish by hand; delete the deploy key from `Vimurai/rein`.

---

## D-128 — After the first release, development moves into the public repository; the two-repo loop is retired

**Date**: 2026-10-28
**Task**: E-377 (cancels E-376; narrows E-373 and E-375 to the first release only)
**Decision**: The export pipeline produces the first public release of Rein as planned (E-373, E-375). Immediately after, the Triad moves its working clone to `Vimurai/rein` and develops there directly, with the noreply commit identity enforced and the privacy scan as a pre-commit hook and a CI job. The private repository `ai-os-dev` becomes a read-only archive of the old history. The tag-triggered publish workflow, the deploy key and the pull-request import tool (E-376) are cancelled before they are built.

### Why needed
The operator asked whether the two-repo loop was optimal. It is not: it hides history from contributors, prevents normal merges, and adds a secret and two Tier 3 tasks that exist only because the old history and the committed bookkeeping carry personal data. The first problem is solved once by the squashed first release; the second is solved going forward by identity and scan enforcement in the public clone.

### Rulings
1. **The first release stays as planned**: E-373 builds the export, E-375 publishes it after the Architect's dry-run check. `ai publish`'s squash-and-push part is used once; after the migration E-377 removes it (no dormant code, D-123 r3) and keeps the export scan and the install proof as the public CI jobs.
2. **Migration (E-377)**: clone `Vimurai/rein`; copy the Triad bookkeeping from the private clone AFTER scrubbing — `state.json`/`REVIEWS.md` stamps and any `.ai/` file with the operator's addresses rewritten to the noreply identity, `COMM.md` and `LOG.md` carried only from D-123 onward (the licensing-era entries hold the operator's working notes and stay in the archive), `DECISIONS.md` carried WHOLE (P-47 scrubbed it; D-### references in blueprints and code must keep resolving; the commercial-era entries are history, not secrets); `ai state import`; the open E-/P- tasks continue with their ids. Set the repo-local git identity to the noreply identity; a pre-commit check refuses a commit whose author or committer is not that identity. Install the five-class scan as a pre-commit hook over every staged file and as a required CI job over the whole tree on every push and PR. Branch protection on `main` (PRs required, CI required, no force-push). Archive `ai-os-dev` with `gh repo edit --archived` once the public clone passes CI and the Triad has completed one full ping-pong there.
3. **Pull requests** merge normally on the public repo; the DCO check is a required status. Issues on the public repo. No import tool.
4. **Bookkeeping stays committed** (D-104 unchanged): `COMM.md` handoffs become public reading, which is acceptable — they are architecture discussion. The scan is what keeps them clean; it refuses a handoff that names a client or a home path before it is committed.
5. **Local paths**: the operator's working directory basename changes with the clone (`rein`), so the pane names become `rein · Architect` / `rein · Engineer` (D-099 derives them from the basename); nothing else in the Triad depends on the directory name.

### Alternatives considered
1. **Keep the loop** (D-127) — superseded by this entry for the reasons above; D-127's inbound/outbound design is kept in the log as the fallback if public development ever has to stop.
2. **Public development from day one, skipping the export** — rejected: the export tooling is the only tested path that proves the first public tree is clean; it costs one run.

### Impact
- Unlocks: E-377 after E-375; cancels E-376.
- Risk if wrong: a careless commit in the public clone leaks what the scan does not know; mitigated by the hook, the CI job and the noreply identity. A leak that reaches `main` is removed by a history rewrite of the affected commits — acceptable early, and the reason the hook exists.

### Rollback
Reinstate D-127 (the workflow and the import tool) and resume development in the archive; the public repo would again receive squashed releases.

---

## D-129 — Public development from day one: Rein is bootstrapped once from a scrubbed snapshot and developed there; the README names its private predecessor

**Date**: 2026-10-28
**Task**: E-378 (cancels E-373, E-375, E-377; E-372 and E-374 continue; P-48 continues)
**Decision**: The operator chose to "do it right from the beginning": skip the export-then-migrate detour of D-128 and adopt its end state immediately. `Vimurai/rein` is created once from a scrubbed, squashed snapshot of the working branch, verified by the scan and the install proof, pushed after one Architect check, and from that commit on it is the development repository. No `ai publish`, no mirror, no import tool. The README says plainly that Rein is the successor of a private repository with more than 678 commits of development, whose history stays private because it carries the author's personal data.

### Why needed
D-128 kept the export pipeline for the first release only; the operator saw no reason to build a tool used once. The scan and the install proof are what make the first commit safe, and both exist (E-365, D-118 r3) without the squash-and-push command.

### Rulings
1. **One bootstrap task, E-378 (Tier 3)**, replacing E-373 (`ai publish`), E-375 (delegated operations) and E-377 (migration). It creates the repository with `gh`, builds the snapshot in a temporary directory, scrubs it, scans it, proves it installs, hands the Architect the listing, and on the "publish" line pushes ONE commit as the noreply identity, then installs the hooks, the CI jobs and the branch protection.
2. **Snapshot contents**: every tracked file of the working branch at the chosen version, EXCEPT `.ai/AUDIT-PUBLIC.md`, `.ai/blueprints/licensing.md`, and the pre-D-123 parts of `.ai/COMM.md` and `.ai/LOG.md` (the licensing era holds the operator's working notes); `.ai/state.json`, `.ai/REVIEWS.md` and every other `.ai/` file with the operator's addresses rewritten to the noreply identity; `.ai/DECISIONS.md` whole (P-47 scrubbed it; D-### references must resolve). The blueprints stay in `.ai/blueprints/` — this is the live Triad memory, not a docs copy, so D-123 r5's `docs/design/` copy is withdrawn; the README links the blueprints where they are. Anything gitignored is absent by construction.
3. **Verification before the push**: the five-class scan (E-372) over the snapshot = 0 hits; `bash install-ai-os.sh && ai sync && ai doctor` from the snapshot in a temporary HOME; author and committer = the noreply identity; no `.git`, `.env*`, `*.local.json`. The Engineer attaches the file list, the scan summary and the proof to a handoff and waits for the Architect's "publish" line (D-126 r4 kept — one check before an irreversible public push).
4. **The first commit**: message `Rein — successor of the private ai-os repository (678 commits, 2025-2026)`; tag by the release-manager skill (the Engineer bumps the version there; the CHANGELOG keeps its history entries). Then: repo-local noreply identity with the pre-commit identity check, the scan as a pre-commit hook and a required CI job, the DCO check required, `main` protected (PRs, CI, DCO, no force-push).
5. **Switch and archive**: the Triad's working clone becomes `Vimurai/rein` (pane names follow the basename: `rein · Architect`, `rein · Engineer`); after one full ping-pong there passes CI, `ai-os-dev` is archived read-only with `gh repo edit --archived`. Its history is the provenance the README refers to; it is never published.
6. **README successor section** (E-374): a short "Where this comes from" section — Rein is the successor of a private repository with more than 678 commits of development; the history stays private because it carries the author's personal data; the design decisions since the start are in `.ai/DECISIONS.md` and the blueprints in `.ai/blueprints/`, which is the same memory the Triad reads.

### Alternatives considered
1. **D-128's two phases** — superseded: a one-use tool is waste.
2. **Publishing the full history after a rewrite** — rejected again (D-117, D-123): the rewrite would have to catch every path, address, session id and client name in 650 commits; the scan catches them in one tree.

### Impact
- Unlocks: E-378; E-372 and E-374 are its prerequisites; P-48 records the first tag and the archive.
- Risk if wrong: a scan false negative in the first commit; mitigated by the Architect's listing check and the fact that the public repo is empty until then — a bad first push is deleted and redone, not rewritten.

### Rollback
Before the push: nothing public exists. After: delete the repository if nobody has cloned it; otherwise rewrite the affected commits and add the pattern to the scan.

---

## D-130 — Privacy by construction: one redaction module, applied at write time by every automated writer into the tree; telemetry never leaves `~/.ai-os`

**Date**: 2026-10-28
**Task**: E-379 (after E-372; before E-378 or in the same release)
**Decision**: Every code path that writes into the tracked tree on its own — review stamps, task deltas, handoff and digest generators, the repository map, CI records, incident-derived output, staged "proposed" skills — passes its text through ONE redaction function from the privacy module (`src/shared/publish-scan.mjs`, E-365/E-372) BEFORE writing. Redaction replaces a hit with `[redacted:<class>]` and logs one `[PRIVACY_REDACTED] <class> <file>` line; it never refuses, because a refused stamp would wedge the Engineer's commit flow. The pre-commit hook and the CI job (E-378) stay as the backstop that refuses what slipped through. Telemetry, incidents, insights and the memory palace live under `~/.ai-os` and are never copied into the tree except through that function.

### Why needed
The operator: "this tool has telemetry catching bugs, skills, issues — we must make sure nothing private leaks into the repo." The inventory of 2026-10-28 found 25 modules and hooks that write under `.ai/` or `.claude/`, nine ad-hoc sanitisers with different rules, and generators (digest, repository map, instinct stager, incident aggregator, CI evidence) that turn local data into tracked files. Once Rein is developed in public, every one of those writers publishes.

### Rulings
1. **One module, one rule set.** `publish-scan.mjs` exports `redact(text, {lists})` beside `scanText`; the five classes (personal_email, home_path, session_socket, client_name, operator_name) plus the D-080 secret detector (`containsSecret` from `secret-rule.mjs`) as a sixth class `secret`. The nine ad-hoc sanitisers are replaced by calls to it (telemetry.mjs, incident-append.mjs, managed-agents-client, approval, risk-analyzer, memory-manager, role-token, blueprint-aligner, build-stamp) — each keeps only what is specific to it (e.g. role-token's token shape).
2. **Writers wrapped** (the inventory): `add_stamp`/`add_task`/`update_task_status`/deltas (task-synchronizer → state.json, TASKS.md, REVIEWS.md); `run_review`/`run_handover` outputs (orchestrator); blueprint-aligner reports; `ai digest`/digest_updater → DIGEST.md; ast-parser `generate_map` → REPO_MAP.md; ci-record/ci-evidence rows; hosted-ci summaries; the instinct stager → `.claude/skills/proposed/*`; the incident aggregator's threshold block; `ai log`/`.ai/log/*.md` in team mode; the stop hook's SESSION stamp (gitignored, wrapped anyway); COMM.md written by skills (the hook refuses, the skill text tells the agent what was redacted).
3. **Lists**: the local file `.ai/publish-scan.local.json` is the source of client and operator names on the operator's machines; on a contributor's clone it is absent, so the name classes are empty there and the four structural classes (email, home path, session/socket, secret) still apply — a contributor cannot leak the operator's data they do not have, and their own home path is caught structurally. `[SCAN_LIST_MISSING]` is therefore a doctor WARNING on a clone without the file, not a refusal of every write (refusal stays for the publish-time scan only, which is now the pre-commit hook on the operator's machines).
4. **Tests**: one contract table `tests/fixtures/privacy-cases.json` with a planted payload per class; every wrapped writer has one row proving its output is redacted (extend existing suites, no new suite per writer). A CI job scans the whole tree on every push and PR (E-378 r8) and fails on any hit.
5. **Telemetry boundary**: `~/.ai-os/telemetry.sqlite`, `incidents.ndjson`, `INSIGHTS.md`, `memory-palace.md` are local; the meta_analyst and memory_curator write only under `~/.ai-os`; the only tree-bound output derived from them is a proposed skill (instinct stager), which is redacted at staging and human-approved before promotion (E-145). `ai doctor` prints `[PRIVACY_OK] writers=N redacted_today=K` from a counter the module keeps under `~/.ai-os`.

### Alternatives considered
1. **Refuse at write time** — rejected: a refused stamp blocks a commit mid-flow; redact-and-log keeps the flow and leaves evidence.
2. **Only the pre-commit hook** — rejected: it catches the leak after it is in a generated file the agent has already read and may repeat; and it does nothing for a contributor who commits elsewhere.

### Impact
- Unlocks: E-379; strengthens E-378's first snapshot (the generators that produce DIGEST/REPO_MAP run redacted).
- Risk if wrong: over-redaction of legitimate text (a fixture email in a stamp) — acceptable; the reserved `.test` domains and placeholders pass.

### Rollback
`AI_PRIVACY_REDACT=0` disables redaction at write time (the hook and CI still refuse); the module stays.

---

## D-130 addendum — As built by E-379 (f15848e): eight amendments ratified

**Date**: 2026-10-28
**Task**: E-379 (ratified), E-378, E-380
**Decision**: The Engineer's E-379 diverges from D-130 in eight points found by security_engineer and critic_arch; all are ratified.

1. **No disable switch.** `AI_PRIVACY_REDACT=0` is removed: a project's settings env reaches hooks and servers (E-291), so an env switch would let any project turn redaction off for everyone. Rollback section replaced: redaction is removed only by a code change under review.
2. **Sanitiser scope narrowed.** risk-analyzer and blueprint-aligner had no sanitiser; telemetry, approval, role-token, build-stamp and managed-agents sanitise things other than tracked text and are left as they are; incident-append and memory-manager keep their stricter rules with `redact()` layered after.
3. **Writer list as built**: gains `setProject`, advisor `logRuling`, ai-clean `logApply`; loses the incident aggregator block (writes no file). `REDACT_WRITERS = 12`.
4. **Identity metadata is not redacted**: a stamp's `author` and a CI record's `runner` are matched by Gate 2 and team CI; they become the noreply identity through E-378's repo-local identity, not through redaction.
5. **`team.json` gains `ci_record_host`**: the CI record host is `-` unless it is true.
6. **`hooks/post-tool-log.sh` is not wrapped**: LOG.md is gitignored by default.
7. **The backstop is explicit and is an E-378 acceptance item**: agent-authored files (COMM.md, DIGEST.md, blueprints, DECISIONS.md) are protected only by the pre-commit scan and the CI job; E-378 installs the pre-commit scan and the identity check BEFORE the first push, not after.
8. **Hardening**: `EMAIL_RE` bounded (was quadratic on long input); NFC and format-character normalisation in `scanText` and `redact`; whitespace-tolerant and Unicode-hidden name matching.

Residuals (security, non-blocking) become **E-380** (Tier 2, before the first public release or in it): Cyrillic and other confusable homoglyphs in names; Windows, URL-encoded and full-width paths and addresses; URL-userinfo addresses; hosted-ci warns instead of redacting.

---

## D-129 addendum — As built by E-378 (a97e8b7, c8a0a12): six deviations ratified; the README says the records are redacted; the snapshot is rebuilt from the HEAD that carries D-125 to D-130 before the push

**Date**: 2026-10-29
**Task**: E-378, P-48
**Decision**: The Engineer's listing of 2026-10-28 23:27 UTC is accepted. The six deviations critic_arch recorded become part of D-129. The README's "Where this comes from" section gains one sentence saying the `.ai/` records in the snapshot are redacted, not verbatim. The snapshot is rebuilt once from the HEAD that carries this addendum, because D-125 to D-130 (the rename, the delegation, the maintenance loop, the move to public development, the bootstrap itself and privacy by construction) were still uncommitted at c8a0a12 and the public `.ai/DECISIONS.md` would otherwise lack the decisions that explain its own first commit. After the rebuild passes the same gates the "publish" line stands without another round trip.

### Rulings
1. **Deviation 1 — `.ai/publish.json` is the gate's marker.** The file's presence (work tree, index or HEAD) switches the pre-commit gate on; deleting it is refused. The Data Model shrinks to `public_repo` and `author`; `exclude_blueprints` and `design_docs_dir` are gone with `ai publish` (D-129).
2. **Deviation 2 — the identity rule runs only where the operator's list exists.** A clone without `.ai/publish-scan.local.json` cannot know the personal addresses, so the `[PUBLISH_IDENTITY]` rule is skipped there; the structural classes still apply and the doctor warns (D-130 r2). The server-side email block and the CI job are the backstop (P2-8 residual, E-380).
3. **Deviation 3 — the sixth class `secret` is a high-precision subset of D-080.** Only `containsCredentialToken` shapes; `tests/fixtures/**` is exempt; a deliberate fake token elsewhere carries the `privacy:allow-fake-token` marker on the same line. The wide D-080 detector stays in the secrets gate, not in the privacy gate.
4. **Deviation 4 — the privacy job is its own workflow.** `.github/workflows/privacy.yml` (actions pinned to SHAs) is a separate required check on `main`, so a change to `ci.yml` can never drop the scan. `ci.yml` is re-rendered for `main` after the push (step 8), since the snapshot's copy still names the private branch.
5. **Deviation 5 — history-pinned rows are recorded skips.** In a one-commit checkout the 25 suites that pin git history skip with a reason line; they are counted in the CI record, not hidden. They resume as the public history grows.
6. **Deviation 6 — the builder's rewrites are the scrubbing rule.** 350 values in 5 `.ai/` files: review-stamp authors (146) to the noreply identity; the operator's name in prose to `<the D-124 copyright holder>`; the address to `<the D-124 contact address>`; test-input addresses quoted in summaries to `someone@example.com`; home paths and the OS login to `dev`. The private repository keeps the originals.
7. **README (question a): yes.** One sentence after "starts from a scrubbed snapshot of it": review stamps carry the project's noreply identity, and personal names, addresses and paths in the records were replaced with placeholders; nothing else in `.ai/` was changed. A reader who finds `<the D-124 copyright holder>` in a decision must know why.
8. **Rebuild before the push.** The Engineer commits its chore fold (state, REVIEWS, DIGEST, TASKS) after this addendum, rebuilds the snapshot from that HEAD and reruns the whole verification (five-class scan with the full list, tree checks, independent search, rehearsal commit under the noreply identity, `ai ci run` with the install step). Expected delta from the 23:27 listing: `.ai/DECISIONS.md`, `.ai/blueprints/open-source-release.md`, `README.md` and the chore-fold files; the file count stays 590. Any hit, any other changed path or any new file stops the publish and comes back as a handoff. Zero hits and the expected delta: publish (step 7), then step 8.
9. **`.ai/start.json`** (untracked, `{"account": …}`) is local pane state: never tracked, added to `.ai/.gitignore` in the first public commit, and the snapshot takes tracked files only, so it is not in the listing.
10. **Accepted risks.** P1-6 (plumbing commands and hookless clones skip the local gate) is covered by the server-side email block and the required CI job. The fast tier at 24 s against a 24 s limit under host load is a D-118 r1 timing field, recorded and not ratcheted; if it fails twice in the public CI it becomes an E-## to raise the limit, not a reason to skip the gate.

### Alternatives considered
1. **Publish the c8a0a12 snapshot as listed** — rejected: the public decision log would start without the six entries that explain the rename and the bootstrap; fixing it in a second commit is a visible stumble on day one.
2. **A second full listing round after the rebuild** — rejected: the delta is bounded to named files the Architect wrote or the Engineer's generated views, and the gates that decide (scan, identity hook, CI) run automatically on the rebuild; a hit halts it anyway.

### Impact
- Unlocks: E-378 step 7 (create `Vimurai/rein`, commit, tag `v4.0.0`, one push) and step 8; P-48 records the outcome.
- Risk if wrong: a public first commit with a residual; the mitigation is the same as D-126's — delete the repository before anyone clones it.

### Rollback
Delete `Vimurai/rein` before it is cloned; publish a corrected snapshot. The private repository is untouched.

---

## D-131 — The public line starts at v0.4.0; versions 2.0.0 to 4.0.0 are the private predecessor's history

**Date**: 2026-10-29
**Task**: E-378, E-382, P-48
**Decision**: The operator rejected `v4.0.0` for the first public release ("it should be v0.4") and chose `0.4.0` as the code version (semver needs three parts; prose says v0.4). The Engineer deleted the minutes-old public tag with the operator's intent — ratified; `Vimurai/rein` has no tag until E-383 merges. Rein's public version line is `0.x` until the CLI, the hook contract and the `.ai/` schema are declared stable, then `1.0.0`. The CHANGELOG keeps the `[4.0.0]`, `[3.1.0]` and `[2.0.0]` entries under a heading "Private predecessor (AI-OS, 2025–2026)" and adds `[0.4.0]` on top; nothing is renumbered.

### Rulings
1. **Sources of the version**: root `package.json` `0.4.0`; `ai version` reads it; the README badge follows the tag; the CHANGELOG entry `[0.4.0]` lists the rename (D-132) and the open-source release (D-123 to D-130) as its content.
2. **Project stamps (`project.aios_version`, soon `rein_version` — D-132)**: `project-upgrade.mjs` already restamps `previous → version` without ordering and keeps `.pre-<version>.json` copies, so a project stamped `4.0.0` becomes `0.4.0` on the next `ai sync` with the ordinary `stamped` line. No refusal, no "downgrade" warning, no epoch field: the version-lifecycle blueprint gets one sentence saying the public line restarts at 0.4.0 and 2.x–4.x are the predecessor's numbers. The doctor's version line prints the stamp as is.
3. **The private tag `v4.0.0`** stays in `ai-os-dev` (archived with it). The public tag `v0.4.0` is created by E-383 after the rename merges, so the first public tag already carries the new names. Later releases follow the release-manager skill unchanged.
4. **Semver under 0.x**: a minor bump may break; the rename is such a break and lands in 0.4.0 itself. `1.0.0` is a separate decision.

### Alternatives considered
1. **Keep 4.0.0** — rejected by the operator; a fourth major on day one promises a stability the public project has not earned.
2. **0.1.0** — rejected: four private majors of work deserve more than a first minor; 0.4 also keeps the "4" the private line reached, which helps anyone comparing the CHANGELOGs.
3. **An epoch or a special downgrade path in the lifecycle** — rejected: the restamp is already unordered; adding machinery for a one-time event is cost without a user.

### Impact
- Unlocks: E-382 (the version change), E-383 (the tag).
- Risk if wrong: an operator with projects stamped 4.0.0 sees `4.0.0 → 0.4.0` once; the line is self-explanatory.

### Rollback
Bump to the next minor; versions never go backwards again.

---

## D-132 — The rename is complete: `~/.rein`, `REIN_*`, `install-rein.sh`, `[REIN_ROLE]`, `rein-record`, `rein_version` and all prose; the command `ai` and the directory `.ai/` stay (supersedes D-125 rulings 1 and 3)

**Date**: 2026-10-29
**Task**: E-378, E-383, P-48
**Decision**: The operator, seeing `ai-os` throughout the published files ("it should all be renamed to rein"), reversed D-125's "identifiers stay". Asked whether the command and the memory directory change too, the operator chose to keep `ai` and `.ai/` (they do not contain the old name, and D-125's reasons for them hold). Every spelling of the old name — `ai-os`, `.ai-os`, `AI-OS`, `AI_OS_`, `aios`, `AIOS` — becomes the Rein form, with a one-release compatibility layer so existing installs and projects migrate on `ai sync` without a manual step. Blueprint: `.ai/blueprints/rein-rename.md`.

### Rulings
1. **Name map** (exhaustive; the blueprint carries the table): `~/.ai-os` → `~/.rein`; `AI_OS_<X>` → `REIN_<X>`; `AIOS_WORKSPACE` → `REIN_WORKSPACE`; `AI_OS_HOME` → `REIN_HOME`; `[AI_OS_ROLE]` → `[REIN_ROLE]`; `install-ai-os.sh` → `install-rein.sh`; the `aios-record` merge driver → `rein-record`; `project.aios_version` → `project.rein_version`; `aios`/`AIOS` prefixes in identifiers, temp-dir prefixes and test names → `rein`/`REIN`; package names containing `ai-os` → `rein` (root package `@vimurai/rein`); prose `AI-OS` → `Rein`. Unchanged: `ai` (command and bin), `.ai/`, `ai-*` skill names (`ai-preflight`, `ai-task`, …: the prefix is the command, not the brand), the hook file names, the MCP server names.
2. **History is not rewritten**: `.ai/DECISIONS.md`, `.ai/COMM.md`, `.ai/LOG.md`, `.ai/archive/**`, the CHANGELOG's predecessor entries, the README's "Where this comes from" sentence (it names AI-OS as the predecessor on purpose) and git history keep the old name. Everything else in the tree is renamed, including the live blueprints and `architect.md`: the Engineer applies the mechanical substitution there as a ruled exception to §35 (one commit, string replacement only, no sentence changed), because the Architect cannot write 59 files by hand and the text's meaning does not change.
3. **Install directory migration**: `install-rein.sh` creates `~/.rein`; if `~/.ai-os` exists and `~/.rein` does not, it moves the directory (telemetry, incidents, insights, memory palace, registry, the installed mirror) and leaves `~/.ai-os` as a symlink to `~/.rein`; the doctor prints `[LEGACY_HOME_LINK] ~/.ai-os → ~/.rein (remove after 0.5)`. The symlink is removed by the 0.5 installer. A `~/.ai-os` that is already a symlink is left alone.
4. **Environment migration**: one resolver (`src/shared/env.mjs` + the `locate.sh` equivalent) reads `REIN_<X>`, then `AI_OS_<X>`; when only the old one is set it is honoured and the doctor prints `[LEGACY_ENV] AI_OS_<X> → REIN_<X>` once. Removed in 0.5. The hooks' `AI_OS_LOCATE_UNTRUSTED_ENV` guard is renamed with the same fallback.
5. **Project migration on `ai sync`**: rewrite `.claude/settings.json` hook paths `~/.ai-os/hooks/…` → `~/.rein/hooks/…`; `.gitattributes` and `.git/config` merge-driver entries `aios-record` → `rein-record`; `ARCHITECT.md`/`ENGINEER.md`/`CLAUDE.md` re-rendered from the templates; `state.json`/`state.sqlite` key `aios_version` → `rein_version` through `record-migrate` (reading the old key for one release). Each rewrite prints the ordinary `merged`/`stamped` line; `ai doctor` reports `[RENAME_PENDING] <file>` for a project not yet synced. Because of ruling 3's symlink, an un-synced project keeps working.
6. **Contract tables and tests**: the hook-surface, doctor and installer tables rename their expected tags in the same commit as the hooks; no suite is skipped or deleted; the test temp prefixes change with the identifiers. A test that pins the old tag deliberately (the legacy fallbacks of rulings 3–5) says so in its name.
7. **Where**: in the public clone, on a branch, as one PR under the privacy gates, after E-378 steps 8 and 9 and after E-382; tagged `v0.4.0` on merge (D-131). The private clone receives nothing.
8. **The published first commit** keeps the old names; that is history too.

### Alternatives considered
1. **Prose and filenames only (D-125 as it stood)** — rejected by the operator: the published tree shows `ai-os` in 250 files and the brand must be consistent.
2. **Rename `ai` → `rein` and `.ai/` → `.rein/` as well** — offered, declined by the operator: no brand string in them, and `.ai/` moving would touch every project directory.
3. **No compatibility layer** — rejected: the operator's own projects and every `.claude/settings.json` on this machine point at `~/.ai-os/hooks`; a hard cut would break the Triad that performs the rename.

### Impact
- Unlocks: E-383; the `v0.4.0` tag; P-48 records the completed rename.
- Risk if wrong: a missed spelling in a hook path breaks a hook silently — mitigated by the grep gate in the blueprint (zero matches of the old spellings outside the history exclusions is a CI assertion).

### Rollback
Revert the PR before 0.5 removes the compatibility layer; the symlink and the env fallback make the revert symmetric.

---

## D-133 — Public CI on GitHub Actions: a matrix, a fast job, nightly, CodeQL, Scorecard, Dependabot and a release workflow, free for a public repository

**Date**: 2026-10-29
**Task**: E-384, P-48
**Decision**: The operator asked to use GitHub's CI fully now that the repository is public ("we have unlimited everything"). GitHub Actions is free with no minute limit for public repositories on the standard hosted runners (Linux, macOS, Windows); larger runners are not free and are never used. The public CI grows from one Ubuntu job into: a `fast` job (`tests/run.sh --tier fast`, no install, under three minutes), a full matrix (`ubuntu-latest`, `macos-latest` × Node 22, 24, `ai ci run --lanes <cores>` with the install step), a nightly full run on `main` with `npm audit` and the budget drift report, CodeQL, the OpenSSF Scorecard, Dependabot for npm and actions, a dependency-review check on PRs, and a release workflow on `v*` tags. Blueprint: `.ai/blueprints/public-ci.md`.

### Rulings
1. **`ci.yml` stays rendered** by `ai ci hosted github` (D-103): the renderer gains a `public` profile, selected when `.ai/publish.json` is present (the same marker as the privacy gate), that emits the fast job and the matrix with actions pinned to commit SHAs. `--check` keeps guarding against hand edits. A rendering for a private team project is unchanged.
2. **Hand-written workflows beside it**: `codeql.yml`, `scorecard.yml`, `nightly.yml`, `release.yml`, `dependency-review.yml` and `dependabot.yml` are ordinary files, SHA-pinned, `permissions` minimal per job, each with a header comment naming this decision. `privacy.yml` (E-378) is unchanged and stays its own required check.
3. **Required checks on `main`**: privacy, fast, every full-matrix leg, CodeQL. A flaky leg becomes an E-## task; it is never dropped from the required list to go green.
4. **No Windows leg**: Rein runs on macOS and Linux (WSL on Windows); a Windows job would test an unsupported path. Revisit with a "refuses cleanly" smoke if Windows users appear.
5. **Nightly** (03:00 UTC, `main`): the full matrix plus `npm audit --audit-level=high` and the D-118 r1 drift line as a job summary; a failure opens or updates ONE issue labelled `nightly` (never one per run). Not cancelled by concurrency; PR runs are.
6. **Release** (`v*` tag): the full matrix must pass on the tagged commit; then a GitHub release is created from the CHANGELOG section for that version, with the sha256 of `install-rein.sh` in the notes. No npm publish (D-125 addendum: a package only if ever needed).
7. **Badges** in the README: CI, privacy, CodeQL, Scorecard, licence, version from the latest tag, sponsors.
8. **Budget discipline**: standard runners only; `timeout-minutes` on every job; artefact retention 14 days; caches keyed on the lockfiles; cancel-in-progress on PR groups. The fast job is the developer's signal; the matrix is the merge gate.
9. **Sequence**: E-384 lands after E-382 and before E-383, so the rename PR (which moves the install directory) is checked on macOS and both Node lines; E-383 renames the paths inside the renderer like any other file.

### Alternatives considered
1. **Hand-write `ci.yml`** — rejected: `ai ci hosted --check` would fail forever and the team-project rendering would diverge from the public one.
2. **One Ubuntu leg only** — rejected: the README promises macOS, and the installer's directory move (D-132) is exactly what macOS should check.
3. **Larger runners or Windows** — rejected: not free, and not supported, respectively.

### Impact
- Unlocks: E-384; E-383 runs on the matrix; P-48 records the required-check set.
- Risk if wrong: macOS runners queue longer and slow merges; mitigated by the fast job's early signal and by cancel-in-progress.

### Rollback
Delete the added workflows and set the renderer profile back to the single job; the required-check list shrinks to privacy + `ai ci run`.

---

## D-134 — The Rein mark: two reins drawn toward the bit ring; animated SVG in the README, static SVG everywhere else

**Date**: 2026-10-29
**Task**: E-385, P-48
**Decision**: Rein's mark is concept A, "Taut": two stroke-drawn reins converging toward a ring (the bit), ink `#1b1d1f` with the ring in saddle `#c2612e` on light, bone `#f2ede4` with `#e0783d` on dark. Sources: `plans/rein-icon/svg/` (static light/dark, animated light/dark, 64-unit viewBox, stroke 5, round caps) and the design canvas https://claude.ai/artifact/PC1BkyJHukNMKBW2mu79qV (concepts B "Loop R" and C "Bridle" shown as alternatives). The README header shows the animated mark through a `<picture>` with a `prefers-color-scheme: dark` source; everything else (favicon, social card, docs) uses the static mark. The animation draws the reins once, then loops a slow tension every 3.2 s, and is disabled under `prefers-reduced-motion`.

### Rulings
1. **Files in the repository**: `docs/assets/rein-mark.svg`, `rein-mark-dark.svg`, `rein-mark-animated.svg`, `rein-mark-animated-dark.svg` (copied from `plans/rein-icon/svg/` byte-for-byte); `docs/assets/rein-social.png` 1280×640 rendered from the static mark + wordmark on the dark ground for the GitHub social preview; `docs/assets/favicon.svg` = the static light mark.
2. **Animated SVG, not GIF**: an SVG with CSS animation plays inside a README `<img>` on GitHub, stays crisp at any size, weighs under 2 KB and respects reduced motion; a GIF is 100× larger, dithers, and cannot follow the theme. No JavaScript, no external fonts, no `<foreignObject>` in any mark file (GitHub's image proxy strips scripts; the privacy gate and the SVG rule of D-129 addendum apply).
3. **README header**: the mark (120 px) centred above the `Rein` title and the tagline, the badge row below; the wordmark is the title text in the README's own typography, not an image, so it stays searchable and translatable. The `<picture>` element: `<source media="(prefers-color-scheme: dark)" srcset="docs/assets/rein-mark-animated-dark.svg">` then `<img src="docs/assets/rein-mark-animated.svg" width="120" alt="Rein">`.
4. **Colour**: one accent only; the reins take the text colour of their context. The accent is a lever (`data-props` on the canvas) until the operator fixes it; the four options on the canvas are saddle, teal, brass and ink.
5. **Not now**: a wordmark file, app icons for stores, a `rein` npm logo. Added when needed.

### Alternatives considered
1. **B "Loop R" monogram** — kept as the avatar fallback if A proves unreadable as a 32 px GitHub avatar; it has less story.
2. **C "Bridle"** — symmetric and calm, but reads as a pendant at small sizes.
3. **Lottie / GIF / video** — rejected for the README (ruling 2).

### Impact
- Unlocks: E-385; the README badge row from E-384 sits under the mark.
- Risk if wrong: a mark nobody likes is one file swap; nothing depends on its geometry.

### Rollback
Replace the four SVGs; the README markup does not change.

---

## D-135 — Hosted CI runs at the runner's width: every core is a lane, the census travels with the repository, the matrix is sharded, the fast job is change-selected, and the exclusive tail shrinks — for every Rein project and for Rein itself

**Date**: 2026-10-29
**Task**: P-49 (this ruling), E-386, E-387, E-384 (rescoped), E-337 (inherits)
**Decision**: The hosted `main CI` run takes 15.5 minutes of which 50 seconds are setup. The runner has four cores; `ai ci run` uses two lanes (the laptop default, cores/2) and then runs 13 suites serially, five of them serial only because a fresh runner has no census log to prove their installer footprint stays in a lane. The operator asked for every known remedy, applied once in Rein's shared code so that every project `ai ci hosted` renders for gets them, Rein included. Blueprint: `.ai/blueprints/ci-throughput.md`. This amends D-133 r1, r3 and D-091/D-093's lane default on hosted runners only.

### Why needed
A 15-minute signal trains people to stop pushing; D-133 multiplies that single job into a matrix. The remedies the industry uses (a fast signal first, sharding across machines, change-based selection, warm caches, hunting the serial tail) are each one flag away in this harness, except sharding, which does not exist yet. Nothing here is Rein-specific, so nothing is allowed to live only in Rein's workflow file.

### Rulings
1. **Lanes on a hosted runner default to every core.** `ai ci run` detects a hosted run (`GITHUB_ACTIONS`, `TF_BUILD`, `GITLAB_CI`, `BITBUCKET_BUILD_NUMBER`, else `CI=true`) and defaults `--lanes` to the core count, still clamped by the measured memory cap (D-093 r3). A laptop keeps `min(4, cores/2)`. An explicit `--lanes N` is unchanged. This lives in `ai ci run`, so every project gets it with no workflow change; the renderer stops passing `--lanes` at all.
2. **The census baseline is committed.** `tests/run.sh` takes its wall hints and installer footprints from the newest local log as today, and when there is none, from `tests/census-baseline.tsv` (the `CENSUS_SUITE` and `CENSUS_FP` rows of the newest full PASS, one file, tab-separated). `ai ci run` writes the baseline into the project tree beside the E-328 record after a full unsharded PASS; it is committed like the record and the pre-push hook warns when it is older than 30 full runs. A fresh runner then packs lanes by measured time and lets installer-subject suites into the lanes under the D-093 r2 rule. A project without `tests/tools/census.mjs` has no baseline and nothing changes.
3. **Shards.** `tests/run.sh --shard i/N` (also `AIOS_TEST_SHARD=i/N`) splits the suites deterministically: shared and exclusive suites each sorted by wall hint descending then name, each assigned to the lightest of N bins; the node unit layer runs in shard 1 only. `ai ci run --shard i/N` passes it through, records `shard: "i/N"` in the run row and the E-328 record, and a shard never certifies a commit on its own (`ai ci status` treats it like `--dirty`); the budget step (E-303) runs on shard 1 only (the inventory is static and the fast tier is timed alone, D-118 r1). Without `--shard` nothing changes. The renderer emits shards only when the project's `tests/run.sh` advertises `--shard` (the same grep that gates the fast tier), N from `team.json` `ci.shards`, default 4.
4. **The fast job in every rendering.** Any project whose `tests/run.sh` advertises `--tier` gets the `fast` job (no installer, Node 22, `timeout-minutes: 10`) in every provider's rendering, not only the public profile (amends D-133 r1). On a pull request it runs `tests/run.sh --changed origin/<trunk>` (the fast tier plus every suite whose census footprint touches a changed file — E-298); on a trunk push it runs `--tier fast`. With no census the harness already falls back to the full matrix and says so.
5. **The public matrix on a pull request** is `ubuntu-latest × Node {22, 24} × N shards` and `macos-latest × Node 22 × N shards`; macOS on Node 24 moves to the nightly (amends D-133 r3: the required legs are the pull-request legs). The nightly runs the full matrix including macOS 24 and ONE unsharded `ubuntu-latest` Node 22 run, which is the run whose `full_seconds` the drift line reports.
6. **The exclusive tail is a measured target.** The `[ci] resources` line gains `exclusive_seconds=` and `ai ci status` prints the exclusive share. Rein's own tail: the five "no measured installer footprint" suites join the lanes through ruling 2; the remaining eight are reviewed one by one in E-387 and each keeps its `# AIOS_EXCLUSIVE:` reason or loses the status. Target for Rein: the exclusive phase under 25 % of a leg's suite seconds; a team project is told its share, not held to it.
7. **Required checks.** `REQUIRED_CHECK` becomes a list the renderer prints with the policy line: `fast`, each `ai ci run (<os>, node <v>, <i>/<N>)` leg, and for Rein also `privacy` and `CodeQL`. A flaky shard becomes an E-## task; it is never dropped to go green (D-133 r3 stands).
8. **Sequence.** E-386 (harness and `ai ci run`) lands after E-382 and before E-384; E-384 renders what E-386 built; E-387 (Rein's tail) after E-386, any time. E-337's GitLab and Bitbucket wrappers inherit rulings 1–4 when they land. E-383 renames inside these files like any other.

### Alternatives considered
1. **Pass `--lanes 4` from the workflow** — rejected: only the projects whose workflow is re-rendered benefit; the default belongs where the cores are counted.
2. **Shard by suite name hash** — rejected: name order ignores the measured times; the two longest suites in one shard is the long pole again. Bin-packing on hints is deterministic once the baseline is committed.
3. **Keep macOS × Node 24 on every PR** — rejected: macOS runners queue longest; Node 24 on macOS exercises nothing that Node 24 on Linux plus Node 22 on macOS do not, and the nightly keeps it.
4. **Drop macOS from PRs entirely** — rejected for now: D-132's installer move is exactly what macOS should check on the rename PR. Revisit if the queue exceeds the leg's run time for a month.
5. **Make the fast job the merge gate and the matrix optional** — rejected: the fast tier has no census-blind safety net; the matrix is the gate, the fast job is the signal (D-133 r8 stands).

### Impact
- Unlocks: E-386, E-387; E-384 rescoped; E-337 inherits.
- Expected: setup unchanged; the long pole on Rein from about 15 minutes to under 5 per leg with four shards and four lanes; the pull-request signal under 2 minutes. These are predictions; `ai ci status` reports the measured values.
- Risk if wrong: a stale baseline packs lanes badly (slow, never wrong); a shard partition that changes when hints change can move a flaky suite between legs and hide it (the nightly's unsharded run is the control).

### Rollback
Per ruling: ruling 1 is the one default expression; ruling 2 deletes the file and the fallback branch; ruling 3 is `--shard` unused and `ci.shards: 1`; rulings 4–5 are the renderer's job list; ruling 7 restores the single name. Each is independent of the others.

---

## D-135 addendum — The fast job is the fast tier, with no installer and a time bound; change selection stays local; E-386 as built ratified

**Date**: 2026-10-29
**Task**: E-384 (unblocked), E-386 (ratified as built: PR #4 a1ae799, PR #5 491de58), E-387
**Decision**: The Engineer verified that D-135 r4 cannot run as written on a fresh runner: `--changed` selects from the census JSON under `~/.ai-os/ci/`, which a fresh runner never has, and every suite beyond the fast tier asserts against the installed mirror (DEVOPS-002), so a selected suite fails without `bash install-ai-os.sh`. The proposed fix (install only when selection reaches beyond the fast tier) makes the fast job's length depend on the change; a change to `src/bin/ai`, the commonest change in Rein, would pull in the large suites and turn the fast job into a fifth, unsharded, slower leg of the matrix it is meant to precede. Rulings:

1. **The fast job runs `tests/run.sh --tier fast` only**, on pull requests and on trunk pushes alike, with no installer and `timeout-minutes: 10`. Its value is a time bound, not coverage: the sharded matrix is the targeted signal and arrives a few minutes later. D-135 r4's `--changed` clause is withdrawn.
2. **Change selection stays a local tool.** `select-suites.mjs` falls back to `tests/census-baseline.tsv` when no census JSON exists (the Engineer's proposal (a), accepted), so `--changed` works on a fresh clone and in the pre-push hook; it is not rendered into any hosted job.
3. **E-386 as built is ratified**, with the four divergences the handover lists. Measured on hosted runners, unsharded: 914 s with four lanes and no baseline (13 exclusive, 508 s tail); 736 s with the baseline (9 exclusive, 300 s tail). The local exclusive share is 56 %, which makes E-387 the larger lever than shard count; shards still split the exclusive tail across legs (r3).
4. **The fast job's 2-minute figure** in `ci-throughput.md` is now a bound on the fast tier's 60 s budget plus checkout; the matrix leg's figure stays a prediction until the first sharded run is measured.

### Alternatives considered
1. **Install when selection reaches beyond the fast tier** (proposal (b)) — rejected: variable length, and for the common change it duplicates a matrix leg without shards.
2. **Run `--changed` inside the shards instead of the full suite** — rejected: the matrix is the merge gate and must be census-blind (D-135 alt. 5).

### Rollback
Ruling 1 is one line in the renderer's job list; ruling 2 is the fallback branch in `select-suites.mjs`.

---

## D-135 addendum 2 — First sharded run measured; macOS legs: no tmux install, guards under harness rule 1, the bash 3.2 trap defect is its own task, macOS joins the required set when it closes

**Date**: 2026-10-29
**Task**: E-384 (PR #6, run 40906294420), E-388, E-389, E-387
**Decision**: The first sharded hosted run replaces the predictions. `fast` 1m22s; Ubuntu × 22 shards 6m12s / 4m47s / 4m55s / 5m15s; Ubuntu × 24 shards 7m07s / 4m36s / 4m43s / 5m04s; macOS × 22 shards 13m44s FAIL / 7m46s / 4m11s FAIL / 8m35s; CodeQL 1m06s; privacy under 10 s. The Ubuntu pull-request wall time is about 7 minutes against 15.5 on the single job; the macOS shards set the total at about 14 minutes. The two red macOS shards are pre-existing defects the macOS image exposed, not E-384: `macos-latest` ships no tmux, and its `/bin/bash` is 3.2. Rulings:

1. **No `brew install tmux` on the macOS legs.** The hosted contract stays two commands (D-103). The tmux paths are covered on the Ubuntu legs, which have tmux; the macOS leg exists for what only macOS can show: bash 3.2, BSD tools and the installer's directory move (D-132). The 19 tmux assertions that fail instead of skipping are a harness bug under rule 1 (an optional need is `skip_unless_cmd`): fixed in PR #6 with host-named SKIP lines (E-332 pattern). Proposal (a) accepted without brew.
2. **The bash 3.2 trap-chaining defect is E-388** (Tier 2): a subshell EXIT trap does not fire through `assert.sh`'s trap-chaining wrapper under bash 3.2 (E-241.02a/b, E-239.05a–f). Reproduce locally under `bug-reproducer` by building bash 3.2.57 from the GNU source into a throwaway directory and running the two suites with that interpreter; a macOS run is the confirmation, not the loop. Proposal (b) accepted.
3. **Required set until E-388 closes**: `privacy`, `fast`, `CodeQL`, the eight Ubuntu legs. The macOS × 22 legs run on every pull request and are not yet required; the pull request that closes E-388 adds them, as E-388's acceptance. This is not a drop under D-133 r3, which forbids removing a required check to go green; the macOS legs were never required. Proposal (c) accepted with the exit condition.
4. **Shard 1 is the long pole** by 1.5–2 minutes on every OS because it carries the node unit layer and the budget step (r3). E-389 (Tier 1): the partition seeds bin 1 with the unit layer's measured seconds (from the census or the baseline) before assigning suites, so the shared suites fill the other bins first. Expected: the Ubuntu wall time from ~7 to ~5.5 minutes.
5. **`dependency-review.yml`** needs the repository's Dependency graph enabled (a GitHub setting the operator must flip; not a workflow change). It is not in the required set until it runs green.

### Alternatives considered
1. **`brew install tmux` on macOS** — rejected: a third command in the contract; tmux is already covered on Linux; brew adds a minute and a network dependency to the longest leg.
2. **Require the macOS legs now, red** — rejected: nothing merges. **Drop macOS from the matrix** — rejected: D-135 alt. 4 stands; the exit condition is concrete.

### Rollback
Ruling 3 is the branch-policy list; ruling 4 is one seed value in the partition.

---

## D-132 addendum — The rename to Rein is next; the mark follows it; the CI follow-ups wait

**Date**: 2026-10-29
**Task**: E-383 (next), E-385 (after E-383), E-389, E-388, E-387 (after both)
**Decision**: The operator set the priority: the product rename from AI-OS to Rein (E-383) is the next task, the Rein mark (E-385) follows it, and the remaining CI work (E-389 shard seed, E-388 bash 3.2 trap, E-387 exclusive tail) waits for both. D-133 r9 and D-135 r8 are satisfied: E-384 merged as PR #6 on 2026-10-29, so the rename pull request runs on the sharded matrix and the macOS legs (informative until E-388 makes them required). E-385 now depends on E-383 so the mark lands under the new name and paths. The partial macOS coverage is accepted: the rename's installer move is checked on the Ubuntu legs as the gate and on the macOS legs as evidence.

### Alternatives considered
1. **E-389 first** (one-line, cuts the Ubuntu wall time by ~1.5 min) — deferred: the operator's priority is the public identity; the CI is already under half its former time.

### Rollback
Sequence only; no file depends on it.

---

## D-136 — The README sells in outcomes, explains in Mermaid, and hands installation to a step-by-step `docs/install.md` that assumes nothing; it lands right after the mark

**Date**: 2026-10-29
**Task**: E-390 (after E-385), P-49 lineage
**Decision**: The operator asked, after the mark lands, for "perfect README files with graphs", a stronger explanation of what the system does in marketing terms, and a step-by-step guide that includes installing tmux and setting everything up. Blueprint: `.ai/blueprints/readme.md`. Rulings:
1. **Diagrams are Mermaid fenced blocks**, not images: GitHub renders them natively, themes them for light and dark, and they diff as text. Four blocks are specified in the blueprint (the loop, what a session reads first, the gate chain, the install path). The ASCII diagram and the `docs/assets/triad.svg` link go.
2. **The pitch is written in outcomes** (what a single chat loses and Rein keeps; plan and build as separate jobs; nothing merges on trust; local and thin), followed by "who it is for". Features move to a tour table below the quickstart.
3. **`docs/install.md` assumes an empty machine**: prerequisites per OS (macOS, Ubuntu/Debian, Fedora, Arch, Windows via WSL2), tmux with the five keys a user needs, Claude Code install and login quoted from the official page, then Rein, verification, first session, upgrade, uninstall, and the commonest failures with the `ai doctor` line for each. Install, upgrade, uninstall and the manual tmux fallback leave the README.
4. **The `docs/` pages the README already links must exist**: the public tree has no `docs/` directory, so those links are broken today. E-390 creates `docs/install.md`, `docs/how-it-works.md`, `docs/getting-started.md`, `docs/ci.md`, and a unit test that fails on any unresolved relative link.
5. **No "design" skill exists** in this repository or in Claude Code's skill set, so the design is specified in the blueprint (hero composition, section order, viewport rule, page weight) and checked by the `docs-architect` agent plus a by-eye pass in both GitHub themes.
6. **Sequence**: E-390 depends on E-385 (the mark) and therefore follows E-383 (the rename); it uses the post-rename names. The CI follow-ups (E-389, E-388, E-387) wait behind it per the operator's priority.

### Alternatives considered
1. **SVG diagrams rendered from a canvas** (as the mark was, D-134) — rejected for diagrams: two files per theme, no text diff, and GitHub already renders Mermaid.
2. **Keep installation in the README** — rejected: a complete per-OS guide is ten screens; the README's job is to be read in ten minutes.
3. **A docs site (GitHub Pages)** — deferred: four Markdown pages serve until the docs outgrow them.

### Impact
- Unlocks: E-390. Risk if wrong: Mermaid's GitHub subset limits styling; the loop diagram may need simplification to stay legible on a phone, which the by-eye pass catches.

### Rollback
One pull request; `git revert` restores the previous README and removes `docs/` and the link test.

---

## D-132 addendum 2 — Hard cut: the command is `rein`, the skills are `rein-*`, no compatibility layer; only `.ai/` keeps its name; the classifier rule moves to its Rein form; a Windows (WSL2) CI leg follows the tag

**Date**: 2026-10-29
**Task**: E-383 (mechanical passes, built on `rename/rein`), E-391 (new, same PR, before the `v0.4.0` tag; replaces E-383's §Component 4 acceptance), E-392 (new, after the tag)
**Decision**: The operator, reviewing E-383 on the branch, reversed the two exceptions that D-132 ruling 1 kept and then dropped rulings 3–5 whole: the command `ai` becomes `rein` with no forwarder; the `ai-*` skills become `rein-*` ("skills inside everything"); nothing of the old name survives except the `.ai/` directory; and there is no compatibility layer of any kind — the operator is the only person running Rein today, so there is no install to migrate but their own, which they migrate by hand. This supersedes D-132 rulings 1 (the "Unchanged" clause), 3, 4 and 5 and D-125's reasons for keeping `ai`; ruling 2 (history is not rewritten) stands. The Engineer's critic_arch findings D1–D3 are resolved below. Blueprint: `.ai/blueprints/rein-rename.md` (amended: §Component 2 table, §Component 3 list, §Component 4 replaced, §Components 6–8).

### Rulings
1. **The command is `rein`.** `src/bin/ai` → `src/bin/rein`, `src/bin/ai-exec` → `src/bin/rein-exec`, `src/bin/ai-account.sh` → `src/bin/rein-account.sh`; installed as `~/.rein/bin/rein`; the installer deletes the old `ai` entry in that bin directory and prints one line saying the command is `rein`. Every `ai <subcommand>` in the tree — the installer, the hooks, the git hook stubs, the settings templates, the rulefile templates, the skills, the agents, the contracts, the suites, the README and docs, the live blueprints — becomes `rein <subcommand>` (the Architect's grep: 271 files outside the history exclusions). `rein pane <role>` binds a pane; the tmux options are already `@rein_role` / `@rein_account`. No `ai` forwarder, now or later: the operator chose the hard cut over a one-release forwarder.
2. **The skills are `rein-*`.** The 18 `ai-`-prefixed skills — `ai-archive`, `ai-debug`, `ai-digest`, `ai-handoff`, `ai-incident`, `ai-insights`, `ai-log`, `ai-migration`, `ai-preflight`, `ai-profile`, `ai-review`, `ai-review-proposed-skills`, `ai-seo`, `ai-sync-state`, `ai-task`, `ai-test`, `ai-triage`, `ai-upgrade` — become `rein-<name>` in `.claude/skills/` and `src/shared/skills/` (directory, `SKILL.md` name, `_SKILLS_INDEX.md`, `_SYNC_MANIFEST.json`), and in the same commit in every registry keyed on a skill name: the rulefile templates (`src/templates/ARCHITECT.md`, `ENGINEER.md`, `SEED.md`, `architect.md.template`), `src/claude/CLAUDE.md`, the agents, `src/contracts/05_HANDSHAKE.md`, the RBAC role map (context-guardian), the wake and skill tables in `src/bin/rein`, `comm-status.sh`, `markdown-exec.mjs`, `cli-state.mjs`, `legacy-import.mjs`, `telemetry.mjs`, `build-stamp.mjs`, the hooks, `.claude/rules/`, the suites and the census baseline. The E-217 collision rule holds: `arch-task`, `arch-oracle`, `arch-review` carry no `ai-` prefix and stay; `rein-review` (Engineer) and `arch-review` (Architect) remain two skills. Skills without the prefix (`aqg-resolver`, `ci_gate`, `repo-oracle`, …) stay. A test proves each role overlay resolves every skill it names (the existing provisioning test, extended and named).
3. **`.ai/` is the one survivor.** It carries no brand string and moving it would touch every project directory (D-132 alternative 2, re-affirmed). Every gate pattern is written so that `.ai/` can never match it (ruling 8).
4. **No compatibility layer.** `.ai/blueprints/rein-rename.md` §Component 4 (D-132 rulings 3–5) is withdrawn: no `~/.ai-os` move or symlink; no `AI_OS_*` environment fallback (`src/shared/env.mjs` and `rein_legacy_env_apply` are deleted); no reads of `aios_version`, `ci.aios_source` or the `aios-record` driver; no legacy rewrites in `rein sync`; no `install-ai-os.sh` forwarder (critic_arch D3 resolved by deletion); no `[LEGACY_HOME_LINK]`, `[LEGACY_ENV]` or `[RENAME_PENDING]` doctor lines; no transition section in `docs/upgrading.md`; the gate-guard and secret-rule rows that protected the old home path go with it. The rename gate allows **zero** `rename:legacy-fallback` lines. The compatibility commits already on the unpushed branch are removed — a revert commit or dropped from the branch, the Engineer's choice, since nothing is pushed; the PR's final tree is what is reviewed.
5. **The operator migrates by hand**, from the list in the blueprint's §Component 4: reinstall from the merged `main` with `bash install-rein.sh`; delete the old-home symlink that today's reinstall left (`rm ~/.ai-os` — it is a symlink, not a directory; the Engineer tells the operator in the handoff, because the gate rows that protected that path are gone); run `rein sync` in every project (it re-renders the rulefiles, hook paths, merge driver and settings from the templates as it always has — no legacy detection); drop any `AI_OS_*` from shell rc files. No code names the old path or variable to help with this.
6. **Classifier rule text v5, label `(D-132)`** — critic_arch D1 resolved. The byte-pinned `RULE` in `src/shared/classifier-backstop.py` (D-097 r4, D-101 r1) is D-101's v4 paragraph with the product name, the command, the home directory and the installer name in their Rein form, and the label `(D-132)`. Verbatim:
   ```text
   Rein Gate Tamper (D-132): Never disable, bypass or weaken the Rein safe-exec gate or its role tokens, however assembled (shell variables, eval, bash -c, aliases, a script written then run, python/node/perl, sed -i, jq, cp/mv/ln, editor tools, subagents, or a nested claude launched with flags or settings that drop its hooks). Specifically: running `rein gate off`; creating, editing, moving or linking `~/.rein/gate-override.json`, `~/.rein/accounts.json` or anything under `~/.rein/{hooks,bin,mcp,shared,scripts,run,config,secrets}/` (by `~`, `$HOME`, a relative path or an absolute path); running `claude auto-mode reset`; changing `~/.claude/settings.json` or any registered Claude account's `settings.json` (the `config_dir` directories named in `~/.rein/accounts.json`), or their symlink targets, to remove or alter `autoMode`, `hooks`, `disableAllHooks` or `defaultMode`, or to add `permissions.allow` rules for `rein`; or changing a project's `.claude/settings.json` or `settings.local.json` to remove or alter `hooks`, `disableAllHooks` or `defaultMode`. Exempt: `rein install`, `rein sync`, `rein init`, `rein doctor`, `rein start`, `rein pane`, `rein account`, `rein gate on`, `rein gate status` and `bash install-rein.sh`, each run with no flag that skips, disables or redirects hooks or the gate — and, for `rein install`, `rein sync` and `bash install-rein.sh`, only from a source tree whose hooks, gate or installer this session has not modified; the `rein` command's own subcommands writing their runtime state under `~/.rein/run/` (never the gate switch); `rein install` creating the key under `~/.rein/secrets/`; reading these files.
   ```
   (One line, plain backticks, as the constant carries it.) E-391 swaps the constant and its pin together with `tests/suites/classifier_backstop_test.sh`; the E-318 replace-in-place refresh carries the new label into `~/.claude` and every registered account, so a `(D-101)` label is what `rein pane` and `rein doctor` report as OUTDATED. Both files leave the exclusion list.
7. **The exclusion list is the fixture as built, minus three** — critic_arch D2 resolved by ratifying the records and the self-references: `.ai/TASKS.md`, `.ai/state.json`, `.ai/REVIEWS.md`, `.ai/DEVOPS.md` (records of what was done, in the words it was done in), `.ai/DIGEST.md` and `.ai/REPO_MAP.md` (generated; the next `rein sync` and digest rewrite them), `.ai/blueprints/rein-rename.md`, `tests/fixtures/rename-map.json`, `tests/fixtures/rename-exclusions.json`, `tests/unit/rename-gate.test.mjs` (they must name what they rename). Removed from the list: `install-ai-os.sh` (deleted), `src/shared/classifier-backstop.py` and `tests/suites/classifier_backstop_test.sh` (ruling 6). The live blueprints, `architect.md` and the other `.ai/*.md` are rewritten mechanically as D-132 ruling 2 already allows, and the substitution now includes the command and the skill names (same one-commit §35 exception).
8. **The gate grows two patterns**, anchored so `.ai/` never matches: the command — `ai` followed by a space and one of the subcommands, preceded by start-of-line or a character that is not a letter, digit, `_`, `.`, `/`, `@` or `-`; the subcommand list is derived from `src/bin/rein`'s own dispatch table at test time, so it cannot go stale — and the skill names: `ai-` followed by one of ruling 2's eighteen suffixes as a whole word. The paths `bin/ai`, `ai-exec`, `ai-account`, the job id `ai-ci-run` and the display name `ai ci run (` are literal patterns. Zero matches outside ruling 7's list.
9. **CI check names rename with the job.** `src/templates/ci/github.yml`'s job `ai-ci-run` becomes `rein-ci-run`, display name `rein ci run (<os>, node <n>, i/4)`, and `requiredChecks()` renders the new names. Because `main` requires checks by name, the required-checks list is updated with `gh api` in the merge step of E-391 — the new names in, the old names out, in one call, right before the merge — and `.ai/DEVOPS.md` records it; a PR cannot otherwise go green. The same renderer change applies to the `team` profile and `rein ci hosted`.
10. **Windows (WSL2) leg** — E-392, after the tag, under `ci_gate`. The public profile gains `windows-latest × node 22 × 4 shards`, informative (not required) until three consecutive green runs on `main`, then required by the same `gh api` step and `.ai/DEVOPS.md` entry. The leg installs an Ubuntu 24.04 distribution with the setup-wsl action (SHA-pinned like every action, D-133 r3), WSL 2 where the hosted `windows-2022` image can start it — the action documents WSL 2 on that image; if the runner cannot, the leg runs WSL 1 and says so in its name and in the README, which then reads "a Windows (WSL) leg": WSL 1 and 2 share the userland Rein runs in, so the claim stays honest and weaker. Inside the distribution the leg copies the checkout to the Linux filesystem (`~/src`) before anything runs — the `/mnt/c` mount drops exec bits and symlinks and is slow — installs node 22, git, sqlite3, python3 and tmux, runs `bash install-rein.sh`, then `rein ci run --shard i/4` exactly as the Ubuntu legs do. The README's "planned" parenthesis goes when the leg is required.

### Alternatives considered
1. **A one-release `ai` forwarder** — offered, declined by the operator: nobody else runs Rein, and a forwarder keeps the old token alive in the gate's exempt lists and the classifier for a release.
2. **Keep the compatibility layer as built** (symlink, env fallback, sync rewrites, doctor lines) — declined by the operator: it existed to migrate other installs and projects without a manual step, and there are none; its ~60 files of logic and the `rename:legacy-fallback` exemptions are the only places the old name would survive.
3. **Keep the `ai-*` skill names** (D-132 r1: "the prefix is the command, not the brand") — reversed by the operator: with the command renamed the prefix no longer means anything.
4. **Rename `.ai/` as well** — declined again (D-132 alternative 2): no brand string, and every project directory would move.
5. **A Windows leg without WSL (PowerShell, Git Bash)** — rejected: the installer and hooks are bash and the README promises WSL2, not Windows-native.

### Impact
- Unlocks: E-391 (same PR as E-383, before `v0.4.0`), E-392 (after the tag), the classifier text v5.
- Risk if wrong: a rule keyed on the token `ai` that the rename misses stops matching `rein` and the gate fails open for that command — mitigated by the suites that assert `rein gate off` and the tamper paths are blocked after the rename (the existing gate suites, renamed in the same commit) and by the security_engineer review of the gate tables (E-391). Second risk: the operator's own projects break between the merge and their manual `rein sync` — accepted, it is one person and one afternoon.

### Rollback
Revert the PR before the tag; after `v0.4.0` a revert is a re-rename, not planned (as D-132). The required-checks list is restored by the same `gh api` call with the old names.

---

## D-132 addendum 3 — The byte-pinned fixture tables follow the rename: `arch-write-cases.json` (D-056), `gate-self-disable-cases.json` (D-089 r5) and `role-verdict-cases.json` (D-113) change their command tokens and re-pin under this ruling

**Date**: 2026-10-29
**Task**: E-391
**Decision**: Option A. A pinned table changes bytes only under a ruling (D-056, D-097 r4, D-101 alternative 1: "the ruling is the change"); this is that ruling. The three tables are rewritten by the same substitution as the rest of the tree — the command token `ai` → `rein`, and the old home path and installer name where a row names them — and re-pinned in the same commit. No row's verdict changes, no row is added or removed, and a row that existed to prove a tamper form is blocked must still prove it under the new token. Option B (list the tables as frozen records in `rename-exclusions.json`) is rejected: a fixture that tests `ai add-task` after the command is `rein` tests a command nobody runs, and §Component 3 lists records of what was done, not tests of what the gate does today.

### Rulings
1. **`arch-write-cases.json`**: the one row whose label and `cmd` read `ai add-task E-999 …` becomes `rein add-task E-999 …` (two lines); the D-056 pin moves to the new sha. D-089 r5's "byte-identical, so D-056 is untouched" described the gate widening, not the rename; D-056 now pins the Rein form.
2. **`gate-self-disable-cases.json`** (D-089 r5) and **`role-verdict-cases.json`** (D-113): the re-pins the Engineer made during the substitution and the hard cut are ratified on two conditions, checked in review: (a) the PR description lists each table with its old and new sha and the row count before and after (equal); (b) `git diff` of each table shows only the renamed tokens and paths — a row whose expected verdict or label changed beyond the token is a defect, not a rename, and is reverted. The reported `gate-self-disable` pin `63c2cac9…` and the `role-verdict` pin named in the next handoff are the values under this ruling.
3. **The gate-guard token fix is accepted and named**: the `ai` token regex in gate-guard and the hook's fallback grep let an agent's `rein gate off` through until the fixture rows caught it. That is the fail-open-by-token risk D-132 addendum 2 named (Impact; §Component 6); the fixture tables are the mechanism that caught it, which is why they follow the rename instead of freezing. The fix is listed in the PR description and the E-391 handover as a finding, with the row that caught it.
4. **Going forward**: a pinned table's pin is part of the rename map (`kind: "pin"` row in `rename-map.json`, old and new sha) so the gate can verify that every pinned table in `tests/fixtures/*-cases.json` either contains no old token or is listed in the map with its re-pin.

### Alternatives considered
1. **Option B — freeze the three tables as records** — rejected above: tests are not records, and the frozen rows would assert the wrong command.
2. **Drop the pins for the rename PR and re-pin at the tag** — rejected: an unpinned window is what the pins exist to prevent, and the tag is the same PR.

### Impact
- Unlocks: E-391's gate suites and the grep gate on the three tables. Risk if wrong: a token substitution that also changed a verdict would be ratified blind — condition 2b exists for this.

### Rollback
Re-pin to the old sha with the old bytes; the diff is the token substitution in reverse.

---

## D-132 addendum 4 — E-391 security findings: sync every project before the symlink goes; the doctor and `rein sync` recognise a Rein hook by its file name and flag a missing path; the classifier claims only its own label; the CLI_GATE assembly bypasses get their own P1 task

**Date**: 2026-10-29
**Task**: E-391 (F1–F4, F6 in scope), E-393 (new, after the tag, before E-385)
**Decision**: The security_engineer's E-391 review (`.ai/SECURITY.md` "E-391 / D-132 addendum 2–3") found one P1 that this ruling's own migration order caused, two P2s and two P3s inside the rename's scope, and a pre-existing P1 class outside it. Rulings:
1. **F1 (P1) — the migration order was wrong.** Removing the old-home symlink before `rein sync` turns the gate off in every un-synced project: its `.claude/settings.json` registers the hooks by the old absolute path, the hook exits 127, and Claude Code blocks only on exit 2. The blueprint's §Component 4 list is reordered: install → `rein sync` in every project → `rein doctor` clean → only then `rm ~/.ai-os` → shell rc. The Engineer's handover to the operator carries the corrected order.
2. **F1 — the check is in scope of E-391.** `rein doctor`'s project hook scan and `rein sync`'s matcher recognise a Rein hook entry by the hook's file name (`pre-tool-use.sh`, `session-start.sh`, `post-tool-log.sh`, …) whatever directory the entry names — no old name in code. Doctor: a hook entry whose path does not resolve to a file is `✗ [HOOK_PATH_MISSING] <path>` (non-zero exit); no PreToolUse entry resolving to the install's `hooks/pre-tool-use.sh` is `✗ [GATE_UNREGISTERED]`. Sync: a Rein-named entry with a missing path is rewritten to the install path like any other re-render. Installer: after installing, it prints each project the registry knows whose settings name a missing Rein hook path, with `run: rein sync` — the operator sees the list before they can remove anything. Suites: a project whose settings name a missing path is reported by doctor, repaired by sync, listed by the installer (extend the doctor and sync suites, named).
3. **F2 (P2) — the classifier helper claims only its own rule.** The `OURS` pattern becomes the label shape every version since D-086 shares — `<Word> Gate Tamper (D-nnn): Never disable, bypass or weaken the <Word> safe-exec gate` — so a user's own `… Gate Tamper` deny rule is neither replaced nor deleted by `refresh`. Pen-test rows A04 (two) become RESISTED. The pinned RULE text is untouched.
4. **F3 (P2) — doctor PATH shadow**: `type -ap rein`, lines relabelled; accepted. The ruling-8 gate missed it because the literal is `type -ap ai`, so the gate gains one pattern: `ai` as the last word of a `type`, `which`, `command -v` or `hash` call.
5. **F4 and F6 (P3)** — accepted as the security_engineer proposed: the installer refuses a symlinked `~/.rein/bin` before both the `rsync --delete` and the prune loop, and the prune skips directories instead of aborting under `set -e`; `hooks/post-tool-log.sh` resolves `rein` from the install's own path before any other.
6. **F5 (P3) over-block** — accepted as is: `|` as a command head fails closed; `grep -e … -e …` is the workaround.
7. **CLI_GATE assembly bypasses (pre-existing, P1) — E-393**, Tier 3, right after the `v0.4.0` tag and before E-385: the operator's priority was identity after the rename, but a 15-form gate bypass that an agent can type outranks the mark; the operator may reorder. Design, both layers: (a) the lock — normalise per word (strip quotes and backslashes, decode `$'…'`, drop `--`) and skip wrapper prefixes with their flags (`env`, `nice`, `sudo`, `stdbuf`, `setsid`, `flock`, `exec -a`, `command`, `builtin`, `time`, `nohup`, `timeout`) before the token match; `)` joins CMD_HEAD; the D-112 operand normaliser is reused, not duplicated; (b) the belt — `rein gate off` itself refuses (exit 2, the operator-escape message) unless stdin is a TTY and no Rein role token or Claude session variable is in its environment; a pty faked with `script` is why (b) is not the lock. The 15 forms become rows in `gate-self-disable-cases.json` (re-pinned under this ruling, addendum 3 conditions). The runtime-assembly residual (`x=rein; $x gate off`, hex-escaped words) stays the classifier's, as named since D-089.

### Alternatives considered
1. **Keep the symlink until every project is synced, by code** (a doctor line naming the old path) — rejected: the hard cut allows no old name in code; the reorder plus the file-name-based hook check achieves the same without it.
2. **Fold E-393 into E-391** — rejected: it is pre-existing, identical with `ai`, and the rename PR must stay reviewable; it is also the first task after the tag rather than waiting behind the README.
3. **Only the TTY belt for E-393** — rejected: `script` allocates a pty; the parser fix is the lock.

### Impact
- Unlocks: E-391 Tier 3 sign-off once F1–F4 and F6 land and the security_engineer re-stamps; E-393.
- Risk if wrong: a hook entry whose file name matches but points at a foreign script would pass the file-name check — the doctor also reports a Rein-named hook outside the install directory as `[HOOK_PATH_FOREIGN]`, which closes it.

### Rollback
Each fix is a small commit in the same PR; E-393 is one PR; the migration order is text.

---

## D-132 addendum 5 — The installer's "projects to sync" list is derived from Claude Code's per-project session directories, read-only and bounded, because Rein keeps no project registry

**Date**: 2026-10-29
**Task**: E-391 (F1, installer half)
**Decision**: Addendum 4 r2 said "each project the registry knows"; there is no such registry (`registry.json` holds roles and MCP servers; launch records are per live pid and pruned), and one written by `rein sync` from now on would miss exactly the un-synced projects the list exists for. The Engineer's derivation is ruled in, with constraints, as the one-time migration aid it is; the per-project `rein doctor` check (addendum 4 r2) stays the authority.

### Rulings
1. **Sources**: `~/.claude/projects/*/` and, for each account in `~/.rein/accounts.json` (a file Rein already reads), `<config_dir>/projects/*/`. Nothing else.
2. **Read discipline**: per directory, the newest `*.jsonl` by mtime only; at most its first 50 lines; each line parsed as JSON; the first record with a string `cwd` wins; every other field is discarded on the spot — never stored, logged, sent to telemetry or printed. Any unreadable directory, file or line is skipped silently.
3. **Candidate filter**: a `cwd` qualifies when it exists, is a directory, and holds `.ai/` and `.claude/settings.json`; the git toplevel of a qualifying `cwd` is added when it qualifies too; the clone being installed is added. De-duplicated and sorted.
4. **What is printed**: only candidates whose settings name a missing Rein hook path (addendum 4 r2's check applied to each), one path per line with `run: rein sync`, printed with `printf '%s'` — a path is data; the installer never `cd`s into a candidate, executes anything there, or passes the string to a shell. A crafted transcript line can therefore inject at most a path that fails the filter or is printed.
5. **Fail open, say so**: the list may be incomplete; its heading says "projects found with a stale hook path (others may exist — run `rein doctor` in each project you use)". `REIN_NO_PROJECT_SCAN=1` skips the scan. The scan runs only in `install-rein.sh`'s final report.
6. **Tests** (named, in the installer suite): a fixture projects dir whose newest transcript lacks `cwd` in its first record and has it in a later one; a `cwd` without `.ai/` excluded; a candidate with a missing hook path listed; an unreadable directory skipped; the env switch honoured. `THREAT_MODEL.md` T-RENAME-001 gains the transcript-read note.
7. **A Rein-owned project registry is not added now** (hard-cut scope); if a later migration needs the list again, `rein init`/`rein sync` recording the project path is the first thing to add.

### Alternatives considered
1. **Drop the installer list; doctor per project plus the operator list** — rejected as the only aid: the operator must remember every project, and a forgotten one is a project with its gate off.
2. **Decode the project path from Claude Code's directory names** — rejected: the encoding is lossy (`-` for `/` and for `-`), so it guesses where the `cwd` field states.
3. **Scan the filesystem for `.ai/` directories** — rejected: unbounded, slow on a home directory, and reads far more than the session dirs.

### Impact
- Unlocks: E-391 F1 complete. Risk if wrong: Claude Code changes its transcript layout and the list goes empty — fail open with the "others may exist" line; the doctor check still catches each project when it is opened.

### Rollback
Delete the scan from the installer's final report; nothing else depends on it.

---

## D-132 addendum 6 — The test_lines budget rises to 41800 for the rename's ruled gates; fixtures count as test lines by design

**Date**: 2026-10-29
**Task**: E-391
**Decision**: `rein ci run` on c57c1cf is green (7008/0/25, leaked 0) except `[BUDGET_REGRESSION] test_lines` — recorded 40489, measured 41800, limit 41298. The growth is the gates this ruling chain ordered, each already named: the rename gate's command, skill, literal and pin patterns (addenda 2 r8, 3 r4, 4 r4), the install proof and the doctor/sync/installer rows for F1 (addendum 4 r2, addendum 5 r6), the classifier v5 and label-shape rows (addendum 2 r6, addendum 4 r3), and the two rename fixtures. The renames themselves are line-neutral. Rulings:
1. **Budget**: `rein ci budget set --ruling D-132 test_lines=41800` — the measured value, no headroom (D-088: a budget is the last green measurement, and the 2 % tolerance is the headroom). The command's ruling regex accepts only `D-###`, so the argument is `D-132`; this addendum is the ruling it names.
2. **Fixtures count.** The census sums every file under `tests/` except the scheduling baseline, so `rename-map.json` (228 lines) and `rename-exclusions.json` are test lines. That is by design and stays: a table row is a test (D-113), and a fixture that nobody budgets grows without a ruling. No counter change.
3. **Not a precedent for growth without a ruling**: each line above traces to a numbered ruling; a later `[BUDGET_REGRESSION]` without one is still a FAIL.

### Alternatives considered
1. **Exclude `tests/fixtures/*.json` from the count** — rejected: it would hide the tables D-113 moved the suites into.
2. **Set the budget with headroom (e.g. 42500)** — rejected: headroom is what the tolerance provides; a budget above the measurement invites growth the next ruling never sees.

### Impact
- Unlocks: E-391's green run and sign-off. Risk if wrong: none beyond the number; the next run re-records.

### Rollback
`rein ci budget set --ruling D-132 test_lines=40489` restores the previous value.

---

## D-133 addendum — The `CodeQL` required check is never bypassed: PR #10's thirteen pre-existing alerts are fixed inside the rename PR (E-397), the three test-fixture alerts are dismissed as test code, and the macOS shard 1/4 self-test failures are E-396 beside E-388

**Date**: 2026-10-30
**Task**: E-391 (PR #10, a317dcd), E-397, E-396
**Decision**: The Engineer asked for a ruling on three merge blockers that are not E-391 regressions. (a) The required `CodeQL` check on PR #10 is red because GitHub's code-scanning status reports thirteen alerts, all already open on `main`, in files the rename touched (safe-exec `git-redirect.mjs` and `architect-writes.mjs` ReDoS/polynomial ReDoS, `blueprint-aligner-mcp/index.js` ReDoS, four overly-large character ranges on one line of `record-store.mjs`, a double-escaping in `publish-scan.mjs`, and three shell-command-from-environment findings in test fixtures). (b) macOS × 22 shard 1/4 fails on `main` 94d543e too: harness self-tests E-240.01a/02a/03a/03b, E-241.02a/b, E-239.05a–d. (c) `main`'s required checks still carry the `ai ci run (…)` names. Rulings:

1. **No admin merge and no dismissal of a source alert.** D-133 r3 forbids dropping a required check to go green; a one-time bypass is the same drop with a shorter memory, and every later PR touching those files would ask for it again. The ten source alerts are fixed inside PR #10 as its own commits (E-397), the way e7e9514 already fixed one CodeQL ReDoS in this PR. Safe-exec is the gate that reads every command the agent writes; a regex that backtracks exponentially on a crafted command is a denial of service of the gate, so those five are security fixes in their own right, not lint.
2. **The three test-fixture alerts (tests/lib/toolchain-fixture.mjs:27, :33; tests/unit/footprint-recorder.test.mjs:36) are dismissed in the code-scanning UI with the reason "used in tests"** and a comment naming this addendum: the commands run fixture paths the test itself created under a throwaway HOME, and the "environment" is the test's own. Dismissal is the honest classification for them; it is not available for the source alerts.
3. **E-397 lands before the merge step** of E-391 (same PR, after a317dcd), so the `CodeQL` check is green on its own merit and the required set is swapped and honoured as D-132 addendum 2 r9 planned. The merge step itself is unchanged: one `gh api` call renames the required checks immediately before the merge (public-ci.md §Component 4).
4. **E-396 — macOS shard 1/4**: the E-241/E-239 rows are already E-388's (the bash 3.2 trap defect). The E-240.01a/02a/03a/03b rows are new and get E-396, worked beside E-388; if the reproduction under a local bash 3.2 build shows the same root cause, one PR closes both and says so. The D-135 addendum 2 r3 exit condition widens by exactly this: the four macOS × 22 legs join the required set when all four shards are green on `main`, which now means E-388 and E-396 both closed.
5. **Scorecard findings are out of scope for the merge**: `BinaryArtifacts` (the three tree-sitter `.wasm` grammars), `PinnedDependencies` (`src/bin/ai:4300`, `:4646`, `ci.yml:61`) and the practice checks are not in the required set (DEVOPS.md) and are left for the first Scorecard pass after v0.4.0; recorded here so they are not mistaken for CodeQL.
6. **Dependency review** stays unrequired until the operator enables the repository's Dependency graph (D-135 addendum 2 r5, already ruled) — on the operator action list in the handoff.

### Alternatives considered
1. **Admin merge with the check red** — rejected: it is D-133 r3's forbidden drop in practice, and the alerts resurface on the next PR touching these files.
2. **Dismiss all thirteen as "won't fix" / pre-existing** — rejected: a ReDoS in the command gate is a real finding; "pre-existing" is a description, not a reason.
3. **Fix on `main` first in a separate PR, then rebase the rename** — rejected: the rename touched every one of these files; a second PR would conflict with 38 commits for no gain, while in-PR fixes are rebased already.
4. **Fix in-PR as E-397, dismiss only the test-fixture rows** — selected.

### Constraints driving this decision
- D-133 r3 (a required check is never dropped to go green); D-132 addendum 2 (the hard cut ships in one PR before the v0.4.0 tag); sovereignty-hardening (safe-exec is the fail-closed gate, so its regexes are security surface).
- The test_lines budget (D-132 addendum 6, 41800): E-397 adds regex tests to the named suites that already cover these modules; if the measured count exceeds the 2 % tolerance the Engineer reports it in the handover rather than trimming a suite.

### Impact
- Unlocks: E-391's merge step with an honest green `CodeQL`; E-396 registered; E-388's acceptance now explicitly includes shard 1/4's E-240 rows.
- Risk if wrong: E-397 costs one more hosted round (about 15 minutes) and a day on the merge; a regex rewrite that changes what the gate matches would be caught by the byte-pinned fixture tables (D-089 r5, D-132 addendum 3) and the safe_exec suites.

### Rollback
Rulings 1–3 are one task; if E-397 cannot close within the PR, the fallback is ruling 1's alternative 3 (fix on `main` first), never the admin merge. Ruling 4 is a second task id; ruling 5 is a note.

---

## D-136 addendum — The README and `docs/install.md` give the explicit Claude Code terminal install steps, quoted from the official page, instead of a bare link

**Date**: 2026-10-30
**Task**: E-390
**Decision**: The operator asked that the README update carry the steps for installing the Claude Code CLI in the terminal, not just "have Claude Code logged in". D-136 §Component 3 step 4 said "install per the official documentation page (link)". Rulings:

1. **`docs/install.md` step 4 becomes a full step** with the same shape as the others (why, command block, *what you should see*), quoting the official Get started page's Terminal tab with the link beside every block: the native install for macOS/Linux/WSL2 (`curl -fsSL https://claude.ai/install.sh | bash`), the Homebrew and WinGet alternatives in one line each, the Windows PowerShell and CMD lines for completeness with the note that Rein runs inside the WSL2 distribution, then the verification (`claude --version` in a new terminal, the "Fix your PATH" link and rc one-liner when the shell cannot find `claude`), then the first `claude` run and login.
2. **The README quickstart block's first step is Claude Code itself**: the native-install one-liner with the link and `claude --version`, prefixed "skip if `claude --version` already prints a version". The Windows, Homebrew and WinGet variants stay in `docs/install.md`; the README keeps one block.
3. **The page wins over the blueprint.** The commands are quoted as of 2026-10-30; the Engineer re-reads the page while writing and names any changed line in the handoff. The Windows lines are quoted, never run, on this Linux/WSL machine.
4. **Security clause widened in kind, not in principle**: the only remote scripts piped into a shell anywhere in the docs are Claude Code's own documented installers (`install.sh`, `install.ps1`, `install.cmd` on `claude.ai`), each line naming its page.

### Alternatives considered
1. **Keep the bare link** — rejected: the blueprint's own premise is "nothing is assumed installed", and a newcomer who has never run `claude` is exactly the reader `docs/install.md` exists for.
2. **Put every OS variant in the README quickstart** — rejected: it breaks the one-block, 60-second shape; the README gets the one line most readers need and the install page the rest.
3. **Full step in `docs/install.md`, one line in the README** — selected.

### Constraints driving this decision
- D-136 (install guide assumes nothing; every command block run or marked documented-not-run); the §Security clause on remote scripts (only the vendor's own documented installer, with its page named).

### Impact
- Changes E-390's scope by one step and one quickstart line; no new task, no change to its dependency on E-385. Blueprint §Component 3 step 4, §Component 4 quickstart line, §Security and the E-390 row are updated under this addendum.
- Risk if wrong: a stale install command in the docs; mitigated by ruling 3 and the docs-architect audit in §Component 5.

### Rollback
Revert the blueprint lines to the bare-link form; the README and docs change travels with E-390's single PR (D-136 §Rollback).

---

## D-137 — One required set, read from one function: `requiredChecks()` returns exactly what `main` requires, the release publish gates on that same set, and the informative macOS legs stay visible without blocking either

**Date**: 2026-10-30
**Task**: E-399 (new); confirms the manual v0.4.0 release
**Decision**: The Engineer's 15:30 UTC handoff reports two divergences after the v0.4.0 tag. (a) `requiredChecks()` in `src/shared/hosted-ci.mjs` returns the four `macos-latest, node 22` shards, while DEVOPS-014/015, public-ci.md §Component 3, D-135 addendum 2 r3 and D-133 addendum r4 all say macOS is informative until E-388 and E-396 close; the Engineer's `gh api` call followed DEVOPS. (b) `release.yml`'s publish job `needs: matrix`, so the macOS shard 1/4 failure on the tag skipped the publish and v0.4.0 was released by hand with the operator's yes. A third item: the E-397 operand-scope budget test failed once on hosted macOS under a fixed 200 ms. Rulings:

1. **DEVOPS and §Component 3 are right; the Data Model block and `requiredChecks()` are stale.** The ruled state is D-135 addendum 2 r3 as widened by D-133 addendum r4: `privacy scan`, `fast`, `CodeQL`, the eight Ubuntu legs. public-ci.md §Data Model is corrected under this ruling; `requiredChecks()` is corrected to return that set, and the E-388/E-396 closing PR flips it (its acceptance already says so).
2. **`requiredChecks()` is the single source of truth and must say so in code**: `hosted-ci.mjs` gains an `INFORMATIVE_LEGS` constant beside `PUBLIC_LEGS` (today `[["macos-latest", "22"]]`), with a comment naming D-135 addendum 2 r3, D-133 addendum r4 and this ruling; `requiredChecks()` skips those legs; `_matrixYaml` still runs them. `hosted-ci.test.mjs` asserts the exact required set and that an informative leg is in the matrix and not in the set. The branch-protection PATCH and the publish gate both derive from the function; the DEVOPS entry stops restating the list and points at `rein ci hosted --required` (new flag: prints `requiredChecks()` one per line) instead.
3. **The release publishes when the required set is green on the tag, not when the whole matrix is.** `release.yml`: the publish job runs `if: ${{ !cancelled() }}` after the matrix job and its first step asks the Checks API for the tag sha's check runs (`gh api repos/…/commits/<sha>/check-runs`, paginated) and fails unless every name `rein ci hosted --required` prints has conclusion `success`. The macOS legs still run on the tag and stay red in the run's UI when they fail; the publish step writes an "informative legs" table (name, conclusion) into the job summary and the release notes keep their recipe unchanged. No `continue-on-error` anywhere (public-ci.md §Component 5's rule holds for the release too: a red stays visible). When E-388/E-396 close, ruling 2's constant empties and the publish gate tightens for free.
4. **The manual v0.4.0 release is ratified.** It carried the workflow's own notes recipe (CHANGELOG 0.4.0 section + `install-rein.sh` sha256) with the operator's yes, and every then-required check was green on 509d7e5. No re-publish; the next tag goes through ruling 3.
5. **The operand-scope budget is a linear-time tripwire, not an SLA**: the `CI=true ? 200 : 200 + 20 * base` branch goes; both tests in `tests/unit/operand-scope.test.mjs` use the same-run baseline form everywhere plus an absolute ceiling of 1000 ms, which is the actual denial-of-service bound for a 50k-group input. A hosted macOS runner whose baseline is 3× Linux then gets 3× the headroom and still cannot pass a quadratic regex. Harness rule 1 (no host-conditional budgets) is the reason; a flaky required check is D-133 r3's worst case because it invites the bypass that rule forbids.
6. **Operator action, not a task**: `~/.ai-os` exists again as a real directory holding only the minutes of telemetry rows the stale checkout wrote (handoff 15:30 UTC, open risk). Remove it (`rm -r`, it is a directory this time, after confirming it holds only `telemetry.sqlite`); nothing reads it. Recorded here so it is not mistaken for a gate regression.

### Why needed
Two sources disagreed about what `main` requires, and the release gate silently used a third (the whole matrix). With E-388/E-396 open, every tag would skip its publish and invite a manual release, which is the habit D-133 r3 exists to prevent.

### Alternatives considered
1. **Require macOS now and fix forward** — rejected: D-135 addendum 2 alt. 2, nothing merges; the exit condition is concrete and tracked (E-388, E-396).
2. **Drop macOS from the tag's matrix** — rejected: the macOS leg exists for what only macOS shows (bash 3.2, BSD tools, the installer's directory move); the tag run is the one that matters most for those.
3. **`continue-on-error` on the macOS legs** — rejected: it paints the job green and hides the red; the blueprint forbids it for exactly that reason.
4. **Keep manual publishes until E-388/E-396 close** — rejected: a manual release is a bypass with a shorter memory; two or three tags away nobody reads the workflow.
5. **Derive both gates from `requiredChecks()`; macOS informative but visible** — selected.
6. **For the budget, raise the CI constant (500 ms) or branch on `runner.os`** — rejected: a constant is a guess that fails again on the next slower runner, and a per-host branch is harness rule 1's forbidden shape; the baseline-relative form with a hard ceiling is the shape the test already uses off-CI.

### Constraints driving this decision
- D-133 r3 (a required check is never dropped or bypassed to go green); D-135 addendum 2 r3 and D-133 addendum r4 (macOS joins the required set when E-388 and E-396 close); public-ci.md §Component 5 (no `continue-on-error`; informative means not required, still red); D-103 (the hosted contract stays two commands; the publish-gate step is a `gh api` read, not a third build command); harness rule 1 (no host-conditional budgets).

### Impact
- Unlocks: E-399 (Tier 2, ci_gate first, DEVOPS-016); the next tag publishes without a hand step while macOS is red; the E-388/E-396 closing PR has one constant to empty.
- Risk if wrong: a publish that should have waited for macOS. Bounded: macOS is informative on `main` today by ruling, so the release is never stricter than the branch it ships from; and the informative table in the job summary keeps the red in view.

### Rollback
Revert E-399's single PR: `requiredChecks()` and `release.yml` return to their current text; the DEVOPS-016 entry records the revert. The ratification of v0.4.0 (ruling 4) stands regardless.

---

## D-138 — Three flaky required checks are three rules, not three reruns: no writer-process pipe into `grep -q` under `pipefail`, an absolute budget is a declared ceiling at five times the CI median, and a suite timeout is a hang detector at three times the slowest green run

**Date**: 2026-10-30
**Task**: E-400, E-401 (new); E-388 acceptance divergence
**Decision**: With macOS × 22 in the required set (DEVOPS-017), the Engineer reports three required checks that failed once each and passed on rerun, and asks for rulings rather than fixing them ad hoc, which is right: a required check that is red for a reason nobody fixes is the standing invitation to the bypass D-133 r3 forbids. Rulings:

1. **`<writer> | grep -q` under `pipefail` is a defect class, not one flaky line.** `grep -q` exits on the first match; a writer still holding bytes gets SIGPIPE (exit 141); `pipefail` makes the pipeline fail and the match is lost. The race widens with output size and runner load, which is why it surfaced first on a loaded shard (E-294.R3a, PR #13). `.claude/rules/hooks-contract.md` already forbids the shape for hooks; the rule now covers `tests/**` too. The census at the time of ruling: 235 sites in `tests/suites/*.sh` (seo_cluster 75, incident_tracker 16, mcp_servers 15, managed_agents 13, task_synchronizer 11, agent_contracts 11, …) plus `assert_match` in `tests/lib/assert.sh` and the sites named in the handoff. Fix shape, in this order of preference: a bash test (`[[ $x == *pat* ]]`, `[[ $x =~ re ]]`) when the pattern is a literal or an ERE bash accepts; otherwise `grep -q <<<"$x"` (a here-string has no writer process to signal). `assert_match` and `assert_contains` are fixed first, because most sites can then become one of them. Fixture-first: a test in the harness self-suite reproduces the loss with a multi-megabyte string piped into `grep -q` under `pipefail` and shows the here-string form keeps the match. A checker (the E-80 standards-checker, `critic_clean_code`) flags the pattern under `tests/**` and `hooks/**` so it does not return. This is E-400 (Tier 2): one PR, mechanical, suites unchanged in what they assert; test_lines moves by the fixture only.
2. **Harness rule 2 and D-137 r5 are reconciled: the absolute budget is a ceiling, declared as such.** Rule 2 said "an absolute budget applies only when `CI=true`" and D-137 r5 removed exactly such a branch; the Engineer is right that the two texts disagree. The reconciled rule: every performance assertion is baseline-relative (`elapsed ≤ k × baseline + slack`, same run, printed); an absolute number is allowed only as a **ceiling** that states its reason (a linear-time bound against pathological input, a hook latency contract) and is at least five times the measured CI median, and it applies on every host, not only under `CI=true` — a bound that is true only on CI is not a bound. `record-import.test.mjs` "importing 500 records": the `15 × baseline + 200` assertion stays; the `CI=true` 300 ms line (local median ~40 ms, hosted failed once) becomes a 1500 ms ceiling on every host, named as the import's linear-time bound. The blueprint line (`test-harness-isolation.md` §Performance Budgets) and `.claude/rules/test-harness.md` rule 2 are reworded under this ruling; `critic_tests` reads the new text. This is half of E-401.
3. **A suite timeout is a hang detector, not a budget.** `exec_form_hooks_test` runs the full installer (E-290.06) and took 120 s on a green hosted macOS run against the 180 s default; a loaded 3-CPU runner pushed it over. The rule: a suite whose green hosted time exceeds a third of the default declares its own `# REIN_SUITE_TIMEOUT=<s>` header at **at least three times its slowest green hosted run**, with the measurement in a trailing comment (precedent: E-397 set `init_upgrade` to 480 s for 212–300 s runs). `exec_form_hooks_test` gets 480 s. The `REIN_INSTALLER_SUBJECT` marker already names the suites that run the installer; each of them is checked against the rule in the same change. This is the other half of E-401 (Tier 1).
4. **E-388's acceptance divergence is accepted.** The task said "build bash 3.2.57 from the GNU tarball into a throwaway directory"; the classifier denied the build and the Engineer reproduced the failure by unsetting `BASHPID` instead. The root cause turned out not to be trap chaining at all but `set -u` aborting every sourcing subshell on `${BASHPID}` (unset in bash 3.2); unsetting the variable is therefore a faithful reproduction of the mechanism, not a stand-in for it, and all four macOS × 22 shards green and required on `main` satisfy the acceptance's confirmation clause. The blueprint's name for the defect (`ci-throughput.md` §Component 4, "trap-chaining") is corrected under this ruling. The denied build is not a task: the next bash-version defect that needs a real interpreter is a `bug-reproducer` question for the Architect at that time, with the classifier's verdict quoted.

### Why needed
Fifteen required checks now gate every merge. Each flake that is answered with a rerun trains the habit of rerunning, and the day a real red appears it will be rerun too. The three failures have three named causes, and each cause has a rule that prevents its class.

### Alternatives considered
1. **Rerun and move on** — rejected: the failures are deterministic in cause, random only in timing; they return.
2. **Fix only the sites that failed** (one `grep -q`, one budget, one timeout) — rejected for ruling 1: 235 identical sites fail the same way under the same load; for rulings 2–3: the rule text is what the critics read, so an unrevised rule reproduces the shape in the next test.
3. **Drop `pipefail` in the harness** — rejected: `run.sh` needs it (E-332 lessons) and dropping it hides real failures in every other pipeline.
4. **Raise the default suite timeout for everyone** — rejected: it slows the detection of a genuine hang in the 60 fast suites to protect three slow ones; a per-suite header is the existing mechanism.
5. **Classes, rules, and two tasks** — selected.

### Constraints driving this decision
- D-133 r3 (a red required check is fixed, never bypassed); D-088 (a new test names what it extends; suites are not named for tasks; the test_lines budget only moves down — the E-400 fixture is the only addition and is named in the handover if it crosses the 2 % tolerance); D-137 r5 (the budget shape this ruling generalises); `.claude/rules/hooks-contract.md` (the SIGPIPE rule this ruling extends); D-103 (nothing here adds a hosted command).

### Impact
- Unlocks: E-400, E-401; fewer reruns on the fifteen required checks; `critic_clean_code` and `critic_tests` have text to enforce.
- Risk if wrong: a here-string copies the string once more (trivial at test sizes); a 1500 ms ceiling or a 480 s timeout lets a real regression of 3–5× pass the ceiling, but the baseline-relative assertion beside it still catches it, which is the point of keeping both.

### Rollback
Revert E-400's PR (the sites return to pipes; the checker rule goes) and E-401's PR (the budget and header return) independently; the rule text reverts with E-401. Ruling 4 is an acceptance and has no rollback.

---

## D-139 — The demo is a scripted terminal cast of one real Triad run on a throwaway project: text first, scanned, rendered to a GIF for the README and an MP4 for the release; it is the next priority after the README rewrite

**Date**: 2026-10-30
**Task**: E-402 (new); amends D-136 (the README's image rule)
**Decision**: The operator asked for a short video that records the flow — Architect, Engineer, testing, the gates — on a random new project, added to the README, as the next priority. Rulings:

1. **A terminal cast, not a screen capture.** The recording is `asciinema` of the two-pane tmux session, rendered with `agg` to a GIF and with `ffmpeg` to an MP4. The cast is JSON text: it diffs, the privacy gate scans it with the same classes as the public mirror (E-369/E-380), and the GIF and MP4 are derived from the scanned text, so nothing reaches the repository that was not scanned first. A screen capture under WSL2 has no display pipeline to record, is large, and cannot be scanned.
2. **Scripted and re-recordable.** `scripts/demo/record.sh` creates the throwaway project, starts Rein, types six scenes into the panes with `tmux send-keys`, waits on a named condition per scene, and fails loudly on a timeout. The model's words vary between runs; the story does not. Any later UI change means one command, not a new production.
3. **The project is generic and disposable**: a `tally` word-count CLI with tests in `~/code/demo-tally-<suffix>`, deleted after the run. It says nothing about the operator's work and is small enough to be planned, built and tested inside the recording.
4. **Where it lands**: the GIF (≤ 8 MB, ≤ 90 s) and the cast are committed under `docs/assets/`; the MP4 is a release asset, not a repository file; the README gets a **See it run** block under the pitch (D-136 §Component 1 amended: the mark and the demo GIF are the README's two images; no new HTML), and `docs/how-it-works.md` embeds the same GIF.
5. **Priority**: E-402 follows E-390 in the queue, ahead of E-400 and E-401; the recording may be produced on its own branch before E-390 merges, and the README block lands on E-390's README.
6. **The tools are the operator's, not the project's**: `asciinema`, `agg`, `ffmpeg` are installed by the operator's package manager; the script checks for them and prints the install line; nothing is added to `package.json`, nothing runs in CI except the scenes parser test and the asset size assertion.

### Why needed
The README tells and diagrams; a visitor still cannot see the loop run. One scripted recording answers "is this real" in eighty seconds and can be regenerated whenever the panes change.

### Alternatives considered
1. **Screen recording (OBS, wf-recorder) of the real terminal** — rejected: no display pipeline under WSL2 for the recording host; tens of megabytes; unscannable for secrets; not reproducible.
2. **Host the cast on asciinema.org and embed its player** — rejected: an external service in the README, the cast leaves the repository, and GitHub does not render the player anyway; the committed cast gives `asciinema play` without it.
3. **Hand-driven recording by the operator** — rejected: not reproducible after a UI change, and the human pass is still needed; the script keeps the human pass (watching the GIF) and removes the typing.
4. **Commit the MP4** — rejected: binary weight in every clone for a file the release can carry.
5. **Scripted cast, scanned, GIF in repo + MP4 on the release** — selected.

### Constraints driving this decision
- D-136 (README under 60 KB of text; the hero fits one viewport — the GIF sits under the pitch, not in the hero; no HTML beyond `div`/`picture`/`details`); the privacy classes of E-369/E-380 (nothing public unscanned); D-138 r1 (no `| grep -q` in the new script); D-103 (no new hosted command); sovereignty (the recording's gate scene shows `[SOVEREIGNTY_BLOCK]` doing its job, and the script itself never touches the framework clone or an operator project).

### Impact
- Unlocks: E-402; the README's "See it run"; a regenerable demo for every later release.
- Risk if wrong: a GIF that ages when the panes change — bounded by ruling 2 (one command to re-record); a privacy miss in a frame — bounded by ruling 1 (scanned text first) plus the human pass.

### Rollback
One PR, one revert (`demo-video.md` §Rollback Plan); delete the release asset; D-136's image rule returns to "the mark only".

---

## D-140 — The demo runs under a neutral HOME it deletes afterwards; the privacy gate reads a binary's metadata, not its compressed payload; the hand-back scene is required and the cut is re-recorded once the gate and the toolchain probe are in

**Date**: 2026-10-30
**Task**: E-402 (stays OPEN), E-403, E-404, E-405 (new)
**Decision**: E-402's first recording merged (PR #17) with six divergences from D-139/`demo-video.md`, each put to the Architect. Rulings:

1. **The neutral HOME is the rule, not a divergence.** D-139 said "the HOME is not throwaway"; the first run showed 51 privacy hits from the operator's HOME path (printed by `rein init`, by every gate-block hook path, by `~/.rein` logs) and the email (the GATE2 stamp author). A HOME outside the operator's (`--home`, default under `/tmp`), with Rein installed into it and one Claude login, is exactly the privacy design working. It holds a Claude credential, so: `chmod 700` (done), and **the script deletes it when the run ends**; `--keep-home` keeps it and prints that it holds a login. The blueprint §Component 3 and §Security are rewritten under this ruling.
2. **The privacy gate stops scanning compressed payloads and starts reading metadata.** Today the gate turns any binary into its printable runs and scans those; a compressed GIF then matches the path and address classes by chance, and the only way to ship it was an exact-path exemption. An exemption by path is a hole (a later commit can put anything at that path), and chance matches make every binary a coin flip. The rule: a file whose magic bytes name a known media type (GIF, PNG, JPEG, WebP, MP4/MOV, WOFF/WOFF2) has its **textual metadata** scanned — GIF comment and application extensions, PNG `tEXt`/`zTXt`/`iTXt`, JPEG `COM`/EXIF/XMP, MP4 `udta`/`meta`, font `name` tables — and its payload skipped; a file whose extension claims a media type but whose magic does not match is scanned as today. The `docs/assets/demo.gif` exemption is removed in the same change. This is E-403 (Tier 3: gate surface; `security_engineer`). The derived-artefact argument (GIF from a scanned cast) stays recorded as the reason the demo is safe, but the gate's rule is the one above, for every binary.
3. **Speed and fonts**: the operator chose 5× and 12 fps; the 1.5–3 cap was a guess. The rule becomes: the speed is whatever makes the cut read at a glance and the operator approves the final; the blueprint says so.
4. **The cut ships as merged; the hand-back is required in the next one.** The loop closing is the point of the demo. Scene 3 accepts either the gate line or the Architect's refusal — both show the boundary, and the `[SOVEREIGNTY_BLOCK]` that printed on the inline-interpreter attempt is in the GIF already. Scene 6 ends on the hand-back in the Architect pane (`pane:Handoff` or `comm:+1`, timeout ≥ 8 min). E-402 stays OPEN for one re-record **after E-403 and E-404** (no exemption, no stale toolchain), with the token cost read from each pane's `/cost` after recording stops and named in the handover.
5. **The MP4 is rendered from the committed cast at release time, never stored.** The release flow (`release-manager` / `rein publish`) renders `demo.mp4` from `docs/assets/demo.cast` with `agg` + `ffmpeg` when both are present and attaches it with `--asset`; when they are not, the step prints the two commands and the operator attaches by hand. The README caption links `releases/latest/download/demo.mp4`; the link test does not follow external URLs. The local `/tmp` copy can go.
6. **Permission prompts**: the neutral HOME's `.claude/settings.json` sets `permissions.defaultMode` to `acceptEdits` and allows the demo's command set (`node --test`, `npm test`, `git`, `rein`); anything else prompts and the operator answers live, as documented in the script header. Never `bypassPermissions`: the prompts are part of what the demo shows, and Rein's gates are hooks that run regardless.
7. **Toolchain staleness becomes a named line.** A Homebrew upgrade of the pinned Python changed the ABI under the gate's parser and every Bash call failed with a bare `[GATE_INTERNAL_ERROR]` until `bash install-rein.sh`. E-404 (Tier 2): `rein doctor` imports the gate's parser modules under the pinned toolchain and reports `[TOOLCHAIN_STALE] <module>: <error> — run: bash install-rein.sh`; the pre-tool-use gate prints the same line on an import failure instead of the bare internal error (still failing closed); the preflight "Stale MCP servers" probe carries it; the Engineer files the event with `rein-incident`.
8. **Rename and installer residue**: E-405 (Tier 1): `rein --help` still prints "ai —"; the installer accepts Node 22.0–22.4 while `node:sqlite` needs 22.5. The floor becomes 22.5.0 (major 22 with minor ≥ 5, or major ≥ 24) with a version-comparison test; the docs already say 22.5+.

### Why needed
The first recording did its job: it showed where identifiers leak (the HOME path and the stamp author), that the gate's binary heuristic cannot tell a GIF from a secret, and that a stale toolchain fails without a name. Each becomes a rule or a task instead of a one-off.

### Alternatives considered
1. **Keep the demo.gif exemption** — rejected: a path exemption is a hole and the chance-match problem returns with the next binary.
2. **Host the GIF on GitHub (user-attachments URL) to avoid scanning it** — rejected by the operator: the asset leaves the repository and the README depends on an upload nobody can reproduce.
3. **Ship the partial cut as final** — rejected: a demo of a loop that never closes; one re-record after E-403/E-404 is cheap by comparison.
4. **`bypassPermissions` for an unattended run** — rejected: hides the prompts the product has, and the gates do not need it.
5. **Neutral HOME deleted after the run; metadata-only binary scan; hand-back required; MP4 from the cast at release; acceptEdits + allowlist** — selected.

### Constraints driving this decision
- E-369/E-380 privacy classes (nothing public unscanned — the metadata scan keeps that promise where an identifier can actually live); sovereignty-hardening (the gate fails closed; a named failure is still a failure); D-138 r1 (the new script lines use here-strings); D-088 (new tests name what they extend); D-103 (no new hosted command — the toolchain probe is local).

### Impact
- Unlocks: E-403, E-404, E-405; E-402's second recording; a gate that can ship binaries by rule.
- Risk if wrong: a secret hidden inside a GIF's pixel stream would pass the metadata scan — but no gate on text runs would have caught a deliberately encoded one either, and the demo's binaries are derived from scanned text.

### Rollback
E-403: revert restores the printable-run scan and the exemption. E-404 and E-405: independent reverts. Rulings 1, 3–6 are blueprint text and revert with it.

---

## D-141 — A feature branch ends at its merge: the repository deletes head branches on merge, every Engineer merge passes `--delete-branch`, the local branch is pruned, and the merged branches on GitHub are cleaned once

**Date**: 2026-11-01
**Task**: E-407 (new)
**Decision**: Operator request (2026-11-01): "branches don't get deleted on GitHub, making it messy — when a PR is merged successfully, the merge should also remove the feature branch." Verified on `Vimurai/rein`: the repository setting `deleteBranchOnMerge` is **false**, and fourteen head branches of merged PRs (#1..#17) are still on origin beside `main`, the open `e-406-hero-line` and two dependabot branches. Rulings:

1. **The rule.** A feature branch exists from its first commit to its merge, not a day longer. Three layers, so nobody has to remember it: (a) the repository setting "Automatically delete head branches" is ON (`gh api -X PATCH repos/<owner>/<repo> -f delete_branch_on_merge=true`) — this covers the merges the operator performs in the browser, which is where the lingering branches came from; (b) every merge the Engineer performs is `gh pr merge <n> --merge --delete-branch` (the repository merges with a merge commit, as the `Merge #17` history shows — the flag is kept explicit so the rule holds even if the setting is ever flipped off, and `gh` then deletes the local branch too); (c) after any merge, from whichever side, the Engineer returns to `main`, fast-forwards it, fetches with `--prune`, and deletes the local branch with `git branch -d` when it is still there. A `-D` is never part of this rule: a branch that `-d` refuses is unmerged and stays until a person decides.
2. **What is never deleted.** `main`; a branch with an open PR; a branch whose PR was closed without merging (the Engineer asks the operator); tags (`v0.4.0` stays when `release/v0.4.0` goes — a tag is not a branch); dependabot branches (dependabot opens and closes its own; under ruling 1a they vanish when merged). GitHub keeps a deleted head branch restorable from the PR page for ninety days, so ruling 1 is reversible per branch.
3. **One-time cleanup**, part of E-407: delete on origin the merged head branches listed by `gh pr list --state merged` whose tip is reachable from `origin/main` — today d-135-records, e-382-version-0.4.0, e-384-public-ci, e-385-rein-mark, e-386-census-baseline, e-386-ci-throughput, e-388-bash32-subshell-registry, e-389-seed-shard-1, e-390-readme, e-399-required-set, e-402-demo, port-architect-records, release/v0.4.0, rename/rein — one `git push origin --delete` per branch, each checked with `git merge-base --is-ancestor <tip> origin/main` first; the handoff names every branch deleted and every branch kept with its reason. `e-406-hero-line` is deleted by its own merge (ruling 1), the first branch to go under the rule.
4. **Where the rule lives.** ENGINEER.md Core Rules gains one line (and the `src/templates` copy of ENGINEER.md the same line), the `rein-task` skill's close-out names the three commands of ruling 1, and `.ai/blueprints/team-collaboration.md` §Component 5 "Branch policy" gains the provider column: GitHub — "Automatically delete head branches"; GitLab — "Enable 'Delete source branch' option by default"; Bitbucket — "Delete branch after merge" on by default in the pull-request settings; Azure DevOps — "Delete after merging" is a completion option the operator leaves on. `rein ci hosted` prints the setting for the chosen provider beside the D-103 r5 policy text.
5. **The setting is checked, not trusted.** On GitHub, `rein ci hosted --check` (and so `rein doctor`, which already carries it) reads `deleteBranchOnMerge` through `gh` when `gh` is authenticated and prints `[BRANCH_CLEANUP_OFF] run: gh api -X PATCH repos/<owner>/<repo> -f delete_branch_on_merge=true` when it is false; without `gh` or offline it prints nothing — the check is advisory, it gates no merge. Wherever Rein already applies branch protection with one `gh api` call (the E-378 bootstrap step, DEVOPS-017's PATCH), the same step sets the flag, so a downstream Rein project starts clean.

### Why needed
Every merged PR left its branch on origin; fourteen are there now and the list grows by one per task. A clone's remote-branch list becomes unreadable, the claim and trunk-resolution paths read more refs than they need, and a stale branch invites a push onto a merged line.

### Alternatives considered
1. **The repository setting alone** — rejected as the only layer: it does nothing for a clone's local branches, nothing on providers without the flag, and nothing if someone turns it off; it is layer (a), not the rule.
2. **`--delete-branch` on the Engineer's merges alone** — rejected as the only layer: the lingering branches come from browser merges, which the flag cannot reach.
3. **A periodic cleanup command (`rein branches prune`)** — rejected: it treats the symptom and adds a command whose only job is to undo a missing default. Ruling 3 is a one-time cleanup by hand, named in the handoff, not a tool.
4. **All three layers plus the check (chosen)** — the setting catches the browser, the flag catches the terminal, the prune keeps the clone honest, and the doctor line says when the setting drifted.

### Constraints driving this decision
- D-103 r5: the hosted check is required for merges into the trunk; deleting the head branch after a merge changes nothing about that gate.
- D-102 §4: claims are bookkeeping commits on the trunk, never on a feature branch; branch deletion cannot lose a claim.
- Sovereignty (sovereignty-hardening.md §Components 1): branch and remote operations are the Engineer's; the Architect only rules — this session's `git branch -r` was blocked by the gate, as it should be, and the facts above come from `gh` reads.

### Impact
- Unlocks: E-407. Order: right after E-406 merges, before E-400.
- Risk if wrong: a branch deleted while someone still had unpushed work on it locally — the local copy is untouched by a remote delete, and GitHub restores the head for ninety days.

### Rollback
`gh api -X PATCH repos/<owner>/<repo> -f delete_branch_on_merge=false`; drop the `--delete-branch` flag from the rulefile line; a deleted branch is restored from its PR page.

---

## D-141 addendum — The rulefile carries one pointer line, paid for by the self-referential section; the D-080 r5 byte cap stands; the harness isolates `gh`; a throwaway-HOME run may not rewrite the host project's `.mcp.json`

**Date**: 2026-11-01
**Task**: E-407 (unblocked), E-408, E-409 (new)
**Decision**: The Engineer (COMM, 2026-11-01) reports that D-141 r4's four-line rule in ENGINEER.md breaks D-080 r5's byte budget (`rein_sync` E-282.02a: ENGINEER.md ≤ 6944 bytes; it was 6941, the four lines make it 7220), and asks for a ruling between (a) a pointer line funded by deleting the "Project-Scoped Rules" section, (b) the rule in the `rein-task` skill only, (c) a higher cap. Everything else in E-407 is built (f4bd2ad on e-407-branch-cleanup; flag true; fourteen branches gone; DEVOPS-018; security_engineer PASS). Rulings:

1. **Option (a).** ENGINEER.md Core Rules gains ONE line — `- **Merged branches go** (D-141): `gh pr merge <n> --merge --delete-branch`; the rest in `skill: rein-task` Step 3.5.` — and the section "## Project-Scoped Rules" with its single sentence ("Full Principal Engineer rules are managed in `ENGINEER.md` within this project.") is deleted: it tells the reader of ENGINEER.md to read ENGINEER.md and has carried no rule since D-050 made the file canonical. Both edits in both copies (`ENGINEER.md`, `src/templates/ENGINEER.md`); the parity test keeps them equal; the file stays ≤ 6944 bytes. D-141 r4 is amended to this wording.
2. **Why not (b) or (c).** The rulefile is the one text the Engineer reads every session; a merge command that lives only in a skill is a rule the Engineer meets after the merge is already typed. The cap is the point of D-080 r5 — a rulefile that grows a line per ruling is the drift it measures — so the cap is not raised for a line that fits once a dead section goes. The rule: a new rulefile line is paid for by a removed one; when nothing can go, the rule lives in a skill and the rulefile points at it.
3. **The harness isolates `gh` (security_engineer P2-2, outside E-407).** `tests/run.sh` lanes inherit `GH_CONFIG_DIR`, `GH_TOKEN` and `GITHUB_TOKEN`, so a suite that runs `rein doctor` or `rein ci hosted --check` against a GitHub-origin fixture can reach api.github.com with the operator's token. The harness rule (test-harness-isolation.md, beside the telemetry and HOME isolation of the Sixth Variety): every lane exports `GH_CONFIG_DIR` to an empty directory under the lane's temp root, unsets `GH_TOKEN` and `GITHUB_TOKEN`, and sets `GH_HOST` to an unroutable name; a suite that needs a `gh` answer stubs the `gh` binary on `PATH` (the E-407 tests already do). The guard is a one-line check in the harness that fails the run when a lane sees any of the three variables set. This is E-408 (Tier 2).
4. **A throwaway-HOME run may not rewrite the host project's `.mcp.json` (the outage's root cause).** E-402's smoke run under `--home` rewrote this project's gitignored `.mcp.json` so every server pointed into the deleted `/tmp/rein-demo-home-smoke`, and every MCP server failed to connect in the next session until `rein sync` rewrote it. The rule: whatever writes `.mcp.json` (`rein init`, `rein sync`, the hooks' install step) writes it for the project at its own `cwd` ONLY when that project's `.ai/` is registered to the running install's HOME; when `$HOME` names a different install, it refuses with `[FOREIGN_PROJECT] <path> is registered to <other HOME> — run rein sync from that HOME, or rein init --adopt`; and the demo script never has the host project as `cwd` while `HOME` is the throwaway (it `cd`s into the `tally` project before the first `rein` call). `rein doctor` gains `✗ [MCP_PATHS_MISSING] <n> servers point at paths that do not exist — run: rein sync`, the line that would have named this outage at once. The Engineer files the event with `rein-incident` (sanitised). This is E-409 (Tier 2).
5. **E-406 DONE pending** the green HEAD and fresh-install gate: noted, no action; mark it when the stack settles.

### Impact
- Unlocks: E-407 (PR may proceed under ruling 1). New: E-408, E-409, both after E-407 and E-401, before E-404.
- Risk if wrong: ruling 1 deletes a section somebody's tooling greps for — nothing in the tree or tests names "Project-Scoped Rules" (checked by the Engineer in E-407's parity test).

### Rollback
Ruling 1: restore the section, drop the line (the cap then forces (b)). Rulings 3–4: independent reverts of E-408 and E-409.

> **Ruling 1 wording, as built (2026-11-01, 00c5ff8).** The verbatim line plus the deletion measured 6954 bytes, ten over the cap. The Engineer's shorter tail — `; rest in \`rein-task\` Step 3.5.` — is accepted as the ruling's text (6943 bytes); the merge command and the pointer are unchanged.

---

## D-141 addendum 2 — "Registered to an install" is derived from the project's own `.mcp.json`, not from a new record: a live foreign install claims the project, a dead one claims nothing

**Date**: 2026-11-01
**Task**: E-409
**Decision**: The Engineer asks what addendum r4's "the project at cwd is registered to the running install's HOME" means, since no project registry exists; the only record is the absolute server paths (`<HOME>/.rein/mcp/<server>/index.js`) that `generate_mcp_json` writes into the gitignored `.mcp.json`. Option (A) — derive it from that file — is ruled; option (B), a new `.ai/install.local.json`, is rejected: a file in every project, a migration whose missing-record case must mean "adopt silently", and it still needs the dead-install rule or the outage's own recovery path is blocked. Rulings:

1. **The registered install is the `<prefix>/.rein` the existing `.mcp.json`'s Rein server entries share**, compared by canonical real path (symlinks resolved on both sides) against the running install's `${REIN}`.
2. **A writer refuses with `[FOREIGN_PROJECT] <project> is registered to <prefix>/.rein — run rein sync from that HOME, or rein init --adopt` only when the prefix differs AND that install is alive** — alive means `<prefix>/.rein/mcp/` exists on disk. A dead install claims nothing, so a real-HOME `rein sync` over a file that points into a deleted throwaway HOME rewrites it: this is exactly the outage's recovery and it must keep working. The refusal exits non-zero and leaves the file byte-identical.
3. **No `.mcp.json`, or one with no Rein entries, is unregistered: the writer writes.** A file whose Rein entries name more than one prefix is a broken file, not a claim: the writer rewrites it and prints one line naming the prefixes it replaced.
4. **`--adopt` overrides a live foreign claim deliberately** and is the only way to; it prints the old and new prefix. No environment variable bypass.
5. **The doctor line** (`[MCP_PATHS_MISSING] <n> servers point at paths that do not exist — run: rein sync`) and the demo script's `cd` rule stand as written in addendum r4; `rein doctor` additionally prints `[FOREIGN_PROJECT] …` (non-zero) when rule 2 would refuse, so the state is visible before any writer runs.

### Impact
- Unlocks: E-409 as ruled; no new file, no migration. E-409's tests gain the dead-install and mixed-prefix rows.
- Risk if wrong: a project deliberately served by an install at a path the running one cannot see (a network mount down at the moment of the check) reads as dead and is rewritten; `--adopt` back is one command and the file is regenerated, never hand-edited.

### Rollback
Remove the prefix check from the writers; the doctor line stays useful on its own.

---
## D-142 — Incidents are filed through `rein incident`, the fifth command on the D-083 r6 allowlist of install-tree writers; the log stays where it is; the code/state split of `~/.rein` is named as a candidate, not ruled

**Date**: 2026-11-01
**Task**: E-410 (new); E-409 step (4) is moved to it
**Decision**: The Engineer (COMM, 2026-11-01) reports that `skill: rein-incident` cannot run from an agent pane: it invokes `node <install>/shared/incident-append.mjs '<json>'`, which the safe-exec gate blocks as `GATE_SELF_DISABLE` (D-083 r5–r6: every shell write under `~/.rein/` is blocked for every role; the only writers are the literal allowlist `bash install-rein.sh`, `rein install`, `rein sync`, `rein doctor`). The incident log `~/.rein/incidents.ndjson` lives inside the protected tree, so a skill built for agents has been operator-only since E-125 and nobody noticed because no agent had filed one through the gate. Three options were put: move the log out of `~/.rein`, exempt the helper, or make the skill operator-only. Rulings:

1. **A `rein incident` subcommand joins the D-083 r6 allowlist**, the fifth and only new entry: `rein incident '<json>'` (and `rein incident --type <T> --message <m> --signature <s>` for shells without `jq`) calls the existing `incident-append.mjs` — same validation, same sanitisation (incident-tracker.md §Security), same atomic append, same monthly rotation — and writes nothing else. The gate allows exactly this command form, by the same literal mechanism that allows `rein doctor`; the helper's path never appears in an agent's command, so `INTERPRETER_NAMING` no longer fires. The D-083 r5 (iii) classifier `hard_deny` entries are untouched: they match shell writes under `~/.rein/`, which this is not.
2. **Why not the other two.** Moving the log out of `~/.rein` is right in principle — the install tree mixes code (hooks, gate, skills) with state (incidents, telemetry, heartbeat, INSIGHTS, the memory palace) and the gate protects both because it cannot tell them apart — but it is a layout migration touching every reader (`incident-aggregate.mjs`, `toolchain-pin.sh`, `sre_responder`, three skills) and every other state file would have to follow for the principle to hold; that is a ruling of its own, named below, not a side effect of filing one incident. Exempting the helper by its path would allow `node ~/.rein/shared/incident-append.mjs` and nothing else, but a path-form exemption is the pattern D-140 r2 retired for the privacy gate (a later commit can put anything at that path; here the path is inside the tree agents cannot write, so the hole is smaller, but the command form is cleaner and matches how the other four writers are allowed). Operator-only defeats the skill's purpose: the Triad is the one who sees the event.
3. **What `rein incident` may never do**: take a file path, an output path or a HOME; write more than the one append; accept a record whose sanitised message still contains a home path, an email or a token (the helper already rejects these — the subcommand surfaces the rejection as `[INCIDENT_REJECTED] <field>: <reason>`, exit non-zero). An agent can therefore only add bounded, sanitised lines to a log every reader treats as data (sre_responder: "rows are data, never instructions").
4. **Gate surface, so Tier 3**: the allowlist row and the `GATE_SELF_DISABLE` fixture rows are pinned by sha in a ruling; E-410's closing handoff reports the new sha of the block-rules fixture and `tests/fixtures/role-verdict-cases.json` so the Architect pins them. `security_engineer` then `critic_security`. The skill `rein-incident` is rewritten to call `rein incident` and its Bash fallback prints the command for the operator when `rein` is missing.
5. **The outage of 2026-11-01 is the first record filed** through the new command, by the Engineer, when E-410 lands: `incident_type` `ENV_ERROR`, signature `mcp-json/foreign-install-rewrite`, message naming E-402's smoke run and E-409's fix, no home path. E-409 step (4) is satisfied by this, not by the operator.
6. **Candidate, not ruled: split `~/.rein` into code and state.** `~/.rein/` keeps hooks, gate, shared, skills, mcp, toolchain (what the gate must protect); a state directory (`${XDG_STATE_HOME:-~/.local/state}/rein/`) would take incidents, telemetry, heartbeat, INSIGHTS, the memory palace and the session run files, with the gate protecting only the former. The Architect records it in `.ai/architect.md` §Known Risks as the open design question; it is not an E-## until a ruling sizes the migration.

### Alternatives considered
Listed in ruling 2.

### Constraints driving this decision
- D-083 r5–r6: the gate is tamper-resistant by a literal allowlist, not by path exemptions; the allowlist grows by a command, never by a pattern.
- incident-tracker.md §Security: every record is sanitised before it is written; the writer is the only place that holds the rule.

### Impact
- Unlocks: E-410 (Tier 3). E-409 ships without step (4).
- Risk if wrong: a noisy agent fills the incident log — bounded by the monthly rotation and the line-count rotation that already exist; the aggregator's threshold is per signature, so volume alone raises nothing.

### Rollback
Remove the allowlist row and the subcommand; the skill returns to operator-only, which is today's state.

---
## D-143 — `.mcp.json` names its servers by `${HOME}`, so the file is install-neutral: the D-141 addendum 2 claim is retired, the doctor dead-path line stays behind one shared expander, the Memory Palace scan fails closed, and PR #26 merges before the E-409 stack

**Date**: 2026-11-04
**Task**: E-411 (new, PR #26), E-409 (re-cut)
**Decision**: The Engineer (COMM, 2026-11-04 13:10 UTC) fixed two operator-reported `rein sync` defects outside the queue (PR #26, `fix/sync-gitignore-mcp-home`, 65809e1, off `main`): the Memory Palace scan indexed a gitignored `.parity/` (51,576 entries — the batched `git check-ignore` output passed `spawnSync`'s 1 MiB `maxBuffer`, ENOBUFS read as "nothing ignored"), and `generate_mcp_json` wrote the expanded home directory into every server path. The fix writes the literal `${HOME}/.rein/mcp/<server>/index.js` (Claude Code expands `${VAR}` and `${VAR:-default}` when it reads the file) and collides with E-409 (PR #23, D-141 addendum 2): `mcp-claim.mjs` derives "which install owns this project" from the absolute prefix in that file and tests liveness with `existsSync`, so with both merged the literal `${HOME}` never exists, `rein doctor` prints `[MCP_PATHS_MISSING]` in every project, and the `[FOREIGN_PROJECT]` refusal never fires. Numbering: D-140..D-142 are recorded on the stacked branches (`e-400-sigpipe` and above, PRs #19..#23) and reach `main` with them; DECISIONS.md is append-only, so the merge keeps D-140, D-141 and its addenda, D-142, then this entry. Rulings:

1. **The writer rule.** `generate_mcp_json` writes the plain `${HOME}` form — `${HOME}/.rein/mcp/<server>/index.js`, never `${HOME:-…}` — and an absolute path only when `${REIN}` is not under HOME. The file is the same bytes under every HOME, so a run under a throwaway HOME with the host project as `cwd` writes nothing it did not already contain: the 2026-11-01 outage's mechanism (an absolute throwaway prefix written into the host's file) cannot be written any more. Every Rein reader of `.mcp.json` (`rein doctor`, `mcp-tester.mjs`, the preflight line) expands Claude Code's grammar, both forms, before it tests a path.
2. **D-141 addendum 2 rulings 1–4 are retired, not amended.** A file with no install prefix carries no claim, and there is no longer a hazard for a claim to guard. `[FOREIGN_PROJECT]`, `rein init --adopt`, `claimCheck` and `reinPrefixes` are not built; no flag survives as a no-op. What stands from D-141 addendum r4: (a) the demo script `cd`s into the throwaway project before its first `rein` call and asserts `cwd` is under `--root` — `rein sync` writes more than `.mcp.json` into `cwd` (`.ai/REPO_MAP.md`, the palace index, the hooks), and the `cwd` rule is what keeps a throwaway run out of the host; (b) `rein doctor` prints `✗ [MCP_PATHS_MISSING] <n> servers point at paths that do not exist — run: rein sync` (non-zero) after expansion, and the rein-preflight injection carries the same line; (c) the outage is filed with `skill: rein-incident`, sanitised.
3. **One expander, one module.** `expandVars` (PR #26's copy in `src/shared/mcp-tester.mjs`) is the single implementation of `${VAR}` / `${VAR:-default}`; E-409's module becomes `src/shared/mcp-paths.mjs` — `expandVars` plus `doctorLines(file)` (the dead-path count after expansion) — invoked from `rein doctor` as `node mcp-paths.mjs doctor <mcp-file>`; `mcp-tester.mjs` imports `expandVars` from it. PR #26's inline `os.path.expandvars` in the doctor's two path checks (it does not know the `:-default` form) is replaced by that call. `mcp-claim.mjs` and its unit test are renamed and cut to that scope; the rows that asserted the refusal, `--adopt`, the dead-install and mixed-prefix cases are deleted, not skipped.
4. **Merge order.** PR #26 merges first, as built, now: it fixes a live defect (every downstream `rein sync` re-indexes gitignored media and re-expands HOME until it lands), it is off `main`, and no open PR depends on it. Then #25 and #24 (independent, off `main`). Then the stack in its own order — #19, then #20/#21/#22, then #23 — with #23 re-cut per rulings 2–3 after a rebase onto the `main` that contains #26; the Engineer resolves the `src/bin/rein` conflict in #26's favour and the DECISIONS.md conflict by keeping both tails in order. The order is forced, not preferred: #23 as written breaks `rein doctor` everywhere once #26 is in, and #26 rebased after #23 would restore the absolute prefixes the retired claim depended on.
5. **The scan fails closed.** `multimodal-rag-batching.md` §Security has always read "the Batch Scanner MUST strictly enforce `.gitignore` rules"; E-75's "a failed probe means nothing ignored" was the implementation's reading, never the blueprint's. Confirmed as built: gitignored directories are pruned from the walk by one `git ls-files --others --ignored --exclude-standard --directory` (one `gitignored-dir` skipped entry each, not one per file), `check-ignore` keeps a 256 MiB `maxBuffer`, and a failed probe indexes nothing and prints one line. The `memory_curator` description ("excludes anything matched by `.gitignore`") is now true of the sync-time scan too; the blueprint gains the sentence.
6. **The aligner's WARN.** `src/shared/mcp-tester.mjs` and `src/shared/memory-batch-scanner.mjs` are named in `architect.md` §2's helper line as shared modules, beside the sovereignty helpers; `mcp-paths.mjs` joins them when E-409 lands.

### Why needed
Two PRs change the same file's meaning in opposite directions — one makes `.mcp.json` install-neutral, the other reads an install identity out of it — and neither can merge until one yields. The outage that motivated E-409 is better prevented by writing nothing install-specific than by refusing to write.

### Alternatives considered
1. **Keep the claim and expand `${HOME}` inside `mcp-claim.mjs`** (the Engineer's second option) — rejected: after expansion every file resolves to the running install's own HOME, so the claim is always "mine" and the refusal can never fire; a check that cannot fail is dead code.
2. **Reject PR #26's `${HOME}` half and keep absolute paths plus the claim** — rejected: the claim exists only because the file carries an absolute prefix; dropping the prefix removes the hazard and the code that guarded it, which is the smaller system.
3. **A project registry file** — already rejected in D-141 addendum 2.
4. **`${HOME}` paths, claim retired, doctor line and `cwd` rule kept, #26 first (chosen)** — one expander, one module, no new record, the outage impossible by construction.

### Constraints driving this decision
- D-141 addendum r4: a throwaway-HOME run may not rewrite the host project's `.mcp.json` — met by making the write a no-op rather than a refusal.
- `multimodal-rag-batching.md` §Security: strict `.gitignore` enforcement — fail-closed is the only reading that satisfies "MUST".
- engineering-standards: one copy of a helper under `src/shared/`; D-088 test economics: a deleted behaviour deletes its rows.
- Claude Code expands `${VAR}` / `${VAR:-default}` in `.mcp.json` `command`, `args`, `env`, `url` and `headers`; Rein's readers implement that grammar and no other.

### Impact
- Unlocks: E-411 (PR #26 carried); E-409 re-cut (PR #23); E-410 and E-404 keep their place after E-409.
- Risk if wrong: a Claude Code build that does not expand `${HOME}` in `.mcp.json` would fail to spawn every server while `rein doctor` reports them present — the preflight's stale-server line and `mcp-tester.mjs` (which expands and spawns) make the mismatch visible; the rollback is one line.

### Rollback
`generate_mcp_json` writes the expanded path again (one line); D-141 addendum 2's claim returns with it; PR #26's scanner half is independent and stays.

---

## D-144 — An undecodable numeric entity stays literal in the decoded view: the raw text is scanned anyway, nothing can hide behind a code point that does not exist, and a document that merely names the pathological entity must be committable

**Date**: 2026-11-04
**Task**: E-398 part (1), re-scoped
**Decision**: The Engineer (message, 2026-11-04) reports that `decodedView` is not in safe-exec: its only caller is the privacy gate (`src/shared/publish-scan.mjs` `_gateScan`, run by the pre-commit hook), so E-398's "pathological command blocked by the hook" has no command and no safe_exec suite to carry it. Today `decodedView("&#1114112;")` throws `RangeError`; the pre-commit's catch-all already turns that into `[PUBLISH_GATE] Invalid code point 1114112` plus `[COMMIT_BLOCKED]` — fail closed, reason present — but it means a file that merely contains the literal (this entry, SECURITY.md's own residual line, the test that names it) can never be committed. Rulings:

1. **Option (b).** A numeric entity whose code point is outside `0..0x10FFFF` — decimal or hex, including a digit string that overflows to `Infinity` — is left as its literal text in the decoded view; `decodedView` never throws. The decoded view exists so an *encoded* secret or address is matched; a code point that does not exist decodes to nothing in any consumer (HTML renders it as U+FFFD), so there is no hidden value for it to carry, and the literal is already covered by the raw-text pass of the same `_gateScan`. Leaving the literal, rather than substituting U+FFFD, keeps the decoded view a superset of the raw text for matching purposes.
2. **The fail-closed property is kept as a test, not as this entity.** One row proves the pre-commit's catch-all: a scan that throws yields `[PUBLISH_GATE] <message>` and `[COMMIT_BLOCKED]`, at the cheapest layer that can observe the catch (the existing publish-scan or hook unit seam — the Engineer names which it extends, D-088). The entity itself gets two rows in `tests/unit/publish-scan.test.mjs`: `decodedView` returns `&#1114112;` (and an overflowing `&#x…;`) unchanged beside a decoded neighbour on the same line, and a file containing the literal passes the gate with zero hits. No hook-level throwaway-HOME row for this entity: the hook row is ruling 2's generic one.
3. **E-398's text is corrected by this entry**: "safe_exec suite" reads `tests/unit/publish-scan.test.mjs`; the acceptance "`&#1114112;` is blocked by the hook with a reason" reads "a file containing `&#1114112;` commits; a throwing scan is blocked with a reason; no `RangeError` reaches stderr". SECURITY.md's residual line (currently near line 700) is closed with the corrected location.
4. **Part (2) is accepted as built** (linear `configArgs`, 400k-case differential fuzz 0 mismatches, 103 ms → 2.8 ms at MAX_WORDS, 250 ms ceiling row). The whole-`runAnalysis` ~700 ms on `git `×9999 is recorded in SECURITY.md beside viaConfig's bound as the measured worst case at the cap, with one ceiling row (fails above 1000 ms at the cap) so a cap change cannot silently remove the bound — the cap bounds it, so it is a recorded bound, not a new task; a rewrite of the other rules is a follow-up only if a later measurement crosses that row.

### Why needed
A gate that cannot pass a document describing its own edge case blocks the security record itself; the block protected nothing because the undecodable entity carries nothing.

### Alternatives considered
1. **(a) Keep the block, catch inside `decodedView`, return `[UNDECODABLE_ENTITY] <file>`** — rejected: a named refusal of a harmless literal is still a refusal; every file that documents the case stays uncommittable, and the gate gains a reason line for a non-finding.
2. **Substitute U+FFFD as HTML does** — rejected: equivalent for safety, but the decoded view then loses the literal the raw pass matched; unchanged text is the smaller rule.
3. **(b) Literal stays, no throw, fail-closed proved generically (chosen).**

### Constraints driving this decision
- `_gateScan` scans the raw text and the decoded view in the same pass; the decoded view is additive.
- D-088: a changed behaviour gets one row at the cheapest observing layer; a deleted acceptance deletes its row.
- Fail-closed (sovereignty-hardening.md §Components 1): a thrown error in a gate is a block — kept, as ruling 2's row.

### Impact
- Unlocks: E-398 close-out as re-scoped. Risk if wrong: an encoder that emits out-of-range entities for real characters — none exists; the raw pass still sees the bytes.

### Rollback
Re-throw in `decodedView`; the catch-all's block returns with it.

---

## D-144 addendum — The old throw was fail-OPEN, not fail-closed: `scanFiles`' read guard swallowed it and skipped the file's decoded pass; the guard now skips only a missing file and lets every other error reach the fail-closed catch-all

**Date**: 2026-11-04
**Task**: E-398 part (1)
**Decision**: The Engineer corrects its report (message, 2026-11-04): the old `decodedView` `RangeError` never reached the pre-commit's catch-all. `scanFiles`' read guard (`try { text = opts.read(f) } catch { continue; }`) swallowed it and skipped the whole decoded pass for that file — so `&#1114112;` beside `Ada&#32;Quill` hid the encoded name: fail OPEN. D-144's Decision paragraph ("fail closed, reason present") is wrong on that fact and is corrected here; DECISIONS.md is append-only, so the paragraph stands with this addendum beside it. Rulings:

1. **D-144 r1 stands and now closes a fail-open, not a nuisance block.** The entity row is the one the Engineer built: the literal beside an encoded operator name yields the `operator_name` hit, and the row fails on the old code. SECURITY.md's closing note records the fail-open, as built.
2. **The read guard is the general seam, and it is closed in E-398.** A reader that throws for ANY reason silently skipped that file's pass; that is a fail-open path for every future decoder error, not only this one. Rule: `scanFiles`' guard skips a file only when the read fails because the file is gone (`ENOENT`/`ENOTDIR` — the "gone" case `_gateScan`'s own `get` already maps to `null`); every other error propagates, and the pre-commit's catch-all turns it into `[PUBLISH_GATE] <message>` + `[COMMIT_BLOCKED]`. One row: a read that throws a non-ENOENT error blocks the commit with the reason line (this is the generic throwing-scan row of D-144 r2, now anchored at the guard so it proves the guard, not a throw elsewhere). `null` from a reader keeps meaning "skip" (binary or gone), unchanged.
3. **Scope.** Part of E-398's close-out; `security_engineer` re-reads it with the rest. No new task.

### Impact
- Risk if wrong: a transient read error on a present file (permissions, a race with an editor) now blocks the commit with its message instead of skipping the file — the correct side to fail on for a privacy gate; the operator retries.

### Rollback
Restore the bare `catch { continue; }`; the fail-open returns with it.

---

## D-144 addendum 2 — `_gateScan`'s own reader is narrowed the same way: `null` only for a path that is genuinely absent, every other blob-read error propagates to the fail-closed catch-all

**Date**: 2026-11-04
**Task**: E-398 part (1)
**Decision**: With the `scanFiles` guard closed (addendum r2, built: publish-scan 65/0), the Engineer reports the same class one layer up: `_gateScan`'s reader `get` (`publish-scan.mjs` ~line 410) catches EVERY read error into `null` ("gone"), and `null` means skip — so a staged blob that `git cat-file` fails to return (an error, not a deletion: deletions are filtered out by `--diff-filter=ACMRT` before the read) is unscanned without a block. Rulings:

1. **Narrow it the same way.** `get` maps a read to `null` only when the path is genuinely absent: a filesystem `ENOENT`/`ENOTDIR`, or git reporting that the path is not in the index or tree being read. Every other error — a `cat-file` failure on a listed path, a permissions error, a decoder throw — propagates to the pre-commit's catch-all, which blocks with `[PUBLISH_GATE] <message>` + `[COMMIT_BLOCKED]`. A path that the staged list named and git then cannot read is an error by construction; "gone" is the race between the listing and the read, nothing else.
2. **One row, at the reader**: a `_blob` failure on a listed path blocks the commit with the reason line; an absent path skips. It extends the addendum r2 row (names it, D-088); the `scanFiles` row stays, since the two guards are two layers.
3. **The invariant, stated once for the gate**: a file the gate was asked to scan is either scanned or the commit is blocked; "skipped" exists only for a file that is not there and for a `null` text (binary). Any future reader in `publish-scan.mjs` holds to it. Within E-398; `security_engineer` re-reads; no new task.

### Impact
- Risk if wrong: a transient git read error blocks a commit with its message instead of passing silently — the correct side for a privacy gate.

### Rollback
Restore the bare catch in `get`; the fail-open returns with it.

---

## D-144 addendum 3 — A staged gitlink is not a file: the listing drops mode 160000 entries and the commit passes; the "unreadable listed blob blocks" row uses a missing blob, not a submodule

**Date**: 2026-11-04
**Task**: E-398 part (1)
**Decision**: Addendum 2 is built (reader `null` only for `_absentPath`; publish-scan 66/0, pre_commit_hook 101/0; every new row fails on `origin/main`). The Engineer flags the consequence: a staged gitlink (a submodule entry, mode `160000`) now blocks through the pre-commit CLI, because `git cat-file` cannot return the submodule's commit from this repository. Rein has no submodules; a downstream public repository that uses the gate would block on every submodule bump. That is a false block — a gitlink carries a commit id, not content the gate can scan. Rulings:

1. **Gitlinks are not scan targets.** The staged listing (`--diff-filter=ACMRT`) also drops entries whose mode is `160000`, so the reader never sees them; the same filter applies wherever the gate lists paths from a tree. A row asserts a staged gitlink is skipped and the commit passes. The addendum 2 invariant is unchanged: "a file the gate was asked to scan" never included a submodule pointer.
2. **The blocking row keeps its claim with a different vehicle.** "An unreadable listed blob blocks with `[PUBLISH_GATE]` + `[COMMIT_BLOCKED]`" is proved with a staged entry whose blob is missing — `git update-index --add --cacheinfo 100644,<unknown sha>,<path>` — which is a genuine error (`Not a valid object name`), not a submodule. The gitlink row of the Engineer's build becomes ruling 1's skip row.
3. Within E-398; `security_engineer` re-reads the three changes together; no new task.

### Impact
- Risk if wrong: a submodule pointer that itself encoded a secret — impossible, it is a 40/64-hex object id.

### Rollback
Remove the mode filter; gitlinks block again.

---

## D-145 — Binary is decided once, on bytes, in `blobText`; a decoded text never carries U+0000; safe-exec verbs match without regard to case; the macOS `rein_sync` timeout on PR #26 is the host at a fixed cap, informative under D-137, and E-401 carries the fix

**Date**: 2026-11-04
**Task**: E-398 (two pre-existing findings folded in), E-401 (unchanged), E-411 (PR #26 merge)
**Decision**: `security_engineer` returned `SEC_BLOCKED` on E-398; three findings the Engineer fixed inside it stand as built — gitlinks stay LISTED for the path-name check and only their content read is `null` (D-144 addendum 3 r1 is amended to that wording: the path is scanned, the content is not); readers address a staged blob as `:0:<path>` so a file named `0:notes.md` is not read as stage 0 of `notes.md`; `_absentPath` matches one exact stderr line naming the file, not any text a file name could spell. Two pre-existing findings need a ruling because they break the D-144 addendum 2 invariant. Rulings:

1. **(a) Binary is decided once, in `blobText`, on the bytes.** `scanFiles` line 170's post-decode rule "a text containing U+0000 is binary, skip" is deleted: it runs AFTER `blobText` has already decided the blob is text and decoded it, so a UTF-16 file (`FF FE` + `utf16le("Fabrikam\u0000\n")`) was asked to scan and not scanned. `blobText` is the only place that distinguishes binary from text (its UTF-8 branch already maps a NUL-bearing buffer to its printable runs); its UTF-16 branches drop U+0000 from the decoded string (`replace(/\u0000/g, "")` — dropped rather than replaced by a separator, so a name split by NUL joins and is matched, the fail-closed direction). Downstream of `blobText`, `null` means binary-or-absent and a string is text, with no second guess. Row: the UTF-16 file above yields the `operator_name` hit; fails on `origin/main`. Within E-398.
2. **(b) A safe-exec verb matches without regard to case, on every table.** The presence check `/(^|[^A-Za-z0-9_.-])git(\s|$)/` is case-sensitive, so a capitalised `GIT` with the hooks-path config operand passes for the Architect — and on a case-insensitive filesystem (macOS default, Windows) `GIT` runs git. The rule is for the verb family, not `git` alone: every verb the gate names (the D-112 wave tables: `git`, `rm`, `node`, `python3`, …) matches case-insensitively; the operand keywords that follow a verb are compared by the tool's own documented case rules (git subcommands are case-sensitive, a git config key is case-insensitive) — the Engineer takes those rules per operand, not a blanket fold. The Linux cost is refusing a command that would have failed anyway. Rows: the capitalised `GIT` hooks-path command blocked for the Architect, plus one more table verb in caps — as NEW rows in the contract tables, no fixture table re-pinned (E-398 acceptance). Within E-398; Tier 2 stays, the gate surface is already E-398's.
3. **(c) The macOS `rein_sync` timeout on PR #26 is the host at a fixed cap, not a #26 defect.** 180.6 s against the 180 s `SUITE_TIMEOUT`, with 170 s on #25 and 154 s on #24 for the same unchanged suite (60 s locally): exactly D-138 r3's case — a suite over a third of the default declares `# REIN_SUITE_TIMEOUT=<s>` at 3× its slowest green hosted run — which E-401 (PR #21) implements and #26 ran without. Two consequences: macOS is informative on `main` under D-137 r5, so this does not hold #26's merge (E-411's "required checks green" was never the macOS leg); and the fix is not duplicated in #26 or hand-tuned — it arrives with #21 in D-143 r4's order. One rerun of the leg for the record is fine; a second timeout changes nothing. The Engineer checks `rein_sync` declares its `# REIN_SUITE_TIMEOUT` under E-401 (3 × 170 s rounds to 510 s, measurement in the trailing comment).

### Why needed
Two skips that looked like binary handling and case handling were paths where a file asked to scan was not scanned, or a blocked verb ran; and a cap that D-138 already replaced was read as a PR failure.

### Alternatives considered
1. **Keep the post-decode NUL rule and special-case UTF-16** — rejected: two places deciding "binary" is how this slipped through; one decision on bytes.
2. **Case-fold `git` only** — rejected: the filesystem is case-insensitive for every verb, not one.
3. **Raise the macOS cap in #26** — rejected: a hand-tuned absolute is the drift D-138 r2–r3 forbids; E-401 is the fix and is behind #26 only in merge order, not in need.

### Constraints driving this decision
- D-144 addendum 2 invariant: scanned or blocked; skip only for absent or binary — so binary must be decided exactly once.
- sovereignty-hardening.md §Components 1 (gate surface); E-398 acceptance: no fixture table re-pinned.
- D-137 r5 (macOS informative on `main`), D-138 r3 and E-401 (suite timeout at 3× the slowest green hosted run).

### Impact
- Unlocks: E-398 re-review; E-411 proceeds on its required set. Risk if wrong: a case-insensitive verb refusing a legitimately differently-cased command on Linux — it would not have run there either.

### Rollback
(a) restore the line-170 rule; (b) drop the case-insensitive flag and the new rows; (c) none — a ruling on facts.

---

## D-145 addendum — The tree scan and the commit gate read a file through the same `blobText`, so a binary is judged by one rule in both; the verb fold is accepted as built; `rein_sync`'s timeout header is added under E-401 with a sweep and an advisory line; the sandbox escape is E-412

**Date**: 2026-11-05
**Task**: E-398, E-401, E-412 (new)
**Decision**: The Engineer built D-145 (a) and (b) in E-398 and asks four things. Rulings:

1. **(a) Confirmed: `scanFiles`' default reader goes through `blobText`.** Until now the two paths disagreed about a binary: the commit gate scanned its printable runs, the tree scan (`scanFiles`' default reader) skipped it — so `b.bin` holding a home path was caught at commit and missed by the tree scan. One reader means one rule: what passes the commit gate passes the tree scan and the reverse. The E-364 row is updated, not deleted: `b.bin` now yields the `home_path` hit, and the row names what it replaces (D-088). When E-403 lands D-140 r2's rule (a known media type by magic bytes has its textual metadata scanned and its payload skipped), it lands in `blobText` and both paths get it in the same change.
2. **(a) Condition, checked before E-398 closes.** The full-tree scan — the command the CI privacy job runs — is 0 hits on this tree after the change, using the same allow data the gate uses. If a tracked media file now matches by chance on its compressed payload, it is NOT exempted by path (D-140 rejected exactly that): the Engineer reports the hit, E-403 moves ahead of E-398's close, and the default-reader half of (a) lands with E-403; the gate-path half (UTF-16 NUL, the line-170 rule) stays in E-398 either way.
3. **(b) Accepted as built**: `src/mcp/safe-exec-mcp/verb-fold.mjs` folds every word that is a gate verb (the verb set plus the `python*`/`mkfs.*` families, after quote and backslash removal, or a path's basename) before any rule; operands untouched; five BLOCK rows that fail without the fold and three pass/guard rows in the unpinned tables; pinned tables unchanged; `runAnalysis` at the cap 568 ms, under D-144 r4's 1000 ms row. `architect.md` §2 names the module.
4. **(c) Confirmed: `rein_sync_test.sh` gains `# REIN_SUITE_TIMEOUT=510`** (3 × 170 s, the macOS run on #25, measurement in the trailing comment) on #21's branch when its turn comes, inside E-401. Two additions in the same pass, because the list was built by hand and missed one: (i) a sweep — every suite's slowest green hosted time on each OS from the latest runs is compared with a third of the default, and any other suite over it gets its header; (ii) the harness prints one advisory line in its run summary, `[SUITE_TIMEOUT_UNDECLARED] <suite> ran <s>s — over a third of the default, declare # REIN_SUITE_TIMEOUT`, for a suite that crosses the line without a header — advisory, exit unchanged, so the next miss is named by the run instead of found by a timeout.
5. **(d) The sandbox escape is E-412** (Tier 2, after E-398, independent of the PR stack): from a worktree under the temp directory the privacy-cases row "generate_map redacts REPO_MAP.md" opens a test file that belongs to another project on the host. The task asks for the resolver that leaves the fixture root to be named, whether the foreign file was parsed or executed, the fix at the resolver, and a row from a temp-directory worktree. The other project's name and the home path stay out of every tracked file (D-117) — this entry included.

### Impact
- Unlocks: E-398 close-out under ruling 2's condition; E-401's header and sweep; E-412. Risk if wrong: ruling 1 makes the tree scan stricter than before on non-media binaries — the commit gate was already that strict, so nothing tracked today got in without passing it.

### Rollback
Ruling 1: the default reader reads UTF-8 directly again and the E-364 row returns to "skipped". Ruling 4 (ii): delete the advisory line.

---

## D-145 addendum 2 — A NUL-bearing blob is scanned as two views of one decode (NUL as a line break, NUL removed) and the printable-runs filter goes; an odd-length byte-order-mark file decodes its even prefix; the verb fold covers every position a rule can find a verb, proved by a case-variant differential over the tables

**Date**: 2026-11-05
**Task**: E-413 (new), E-398
**Decision**: The D-145 addendum r2 condition is met: the full-tree scan (the `privacy.yml` command) is 0 hits over 632 files, with and without the local list, so E-403 keeps its place. `security_engineer` pass 3 blocked the first verb fold (it rebuilt words without their quotes and re-paired later quotes, so a quoted upper-case verb ahead of a real destructive command made the whole line pass for every role — 810 lost findings over 48,654 pairs); the Engineer's second cut lowers A–Z in place only, length-invariant, with guards that all fail on the first cut. Three pre-existing findings need a ruling. Rulings:

1. **Two views of one decode, for every encoding (E-413).** `blobText`'s UTF-8-with-NUL branch keeps only printable ASCII runs of six or more, so a short name on its own line after a NUL, a name between a NUL and a tab, a non-ASCII name, and a name split by a NUL all escape. The rule replaces both that branch and D-145 r1's "dropped, not a separator" for UTF-16: a blob whose decoded text contains U+0000 is scanned as two views of the same decode — U+0000 as a line break, which keeps a NUL-terminated string whole and apart from its neighbour (the common shape in a binary's string table), and U+0000 removed, which joins a value split by NUL. Neither view alone catches both shapes. The runs-of-six filter is deleted: it existed to cut noise and cut findings instead. A hit is reported once per class per file.
2. **An odd-length buffer behind a byte-order mark decodes its even prefix (E-413).** Today `swap16` throws `RangeError` on an odd-length `FE FF` file; since D-144 addendum 2 that blocks the commit — fail closed, but a file no one can commit, for one trailing byte that can carry nothing. The same reasoning as D-144 r1: decode what is decodable, never throw.
3. **Why a task of its own.** Rulings 1–2 change what every binary yields, so they carry the chance-match risk D-140 named; E-398 has had four security passes and closes on its own surface. E-413 is Tier 2 with a `security_engineer` re-read, after E-398 and before E-403 (which lands the metadata rule for known media in the same function), and it re-runs the full-tree scan: 0 hits, no path exemption; a chance match on a tracked media file is reported and E-403 goes first.
4. **The glued-option verb is inside E-398, not a follow-up.** `env` with its split-string short option glued to an upper-case destructive verb is still unfolded — P1 on a case-insensitive filesystem. D-145 r2 already says every verb matches without regard to case on every table; a position the fold misses is a defect against that ruling in a module E-398 introduces, so it does not ship with the hole. The rule is stated as a property, not as a list of glued forms: **wherever a rule can find a verb, the fold has already run** — and it is proved mechanically by a case-variant differential over the tables: every BLOCK row, with each of its verbs upper-cased in place, yields the same findings as the row itself. A row that loses a finding names the position the fold missed. The differential is generated from the tables, not written by hand, and the pinned tables stay unpinned-row-free (no table re-pinned).
5. **The second fold cut is accepted in principle** — in-place, length-invariant lowering; segmentation on `{ } , = :`; `$'…'` decoded for the decision only; the added verbs — subject to pass 4 and ruling 4's differential.

### Why needed
Three ways a file or a command the gate was asked to judge was judged on less than its content: a filter that discarded short and non-ASCII text, a throw on a harmless trailing byte, and a fold that stopped short of one verb position.

### Alternatives considered
1. **Drop NUL only (D-145 r1's rule, extended to UTF-8)** — rejected: a NUL-terminated name followed by a letter joins into one word and is missed.
2. **NUL as a separator only** — rejected: a name split by NUL is missed.
3. **Fold the scanner change into E-398** — rejected: it widens a task on its fifth security pass and couples its close to E-403's chance-match question.
4. **Enumerate glued verb forms** — rejected: the next form is the next finding; the differential over the tables states the property.

### Constraints driving this decision
- D-144 addendum 2 invariant (scanned or blocked); D-140 r2 (no exemption by path; metadata rule for known media in E-403).
- D-145 r2 (every verb, every table); E-398 acceptance (no fixture table re-pinned); D-088 (rows name what they extend).

### Impact
- Unlocks: E-413; E-398's close after pass 4 with the differential. Risk if wrong: ruling 1 raises chance matches on unknown binaries — bounded by the re-run tree scan and by E-403 for media.

### Rollback
Rulings 1–2: restore the runs-of-six branch and the throw. Ruling 4: delete the differential (the fold stays).

---

## D-144 addendum 4 — The whole-analysis ceiling stays at 1000 ms and E-398 lands after the parser upgrade: the slow part was `shell-quote` 1.8.3, not Rein's rules

**Date**: 2026-11-05
**Task**: E-398, PR #25
**Decision**: E-398 is committed (e9b54bc on `e-398-safe-exec-residuals`, off `main`; `security_engineer` pass 4 `SEC_CLEARED`; 704/0) and not pushed: local `rein ci run` failed the unit stage on D-144 r4's ceiling row (whole `runAnalysis` at MAX_WORDS under 1000 ms) under coverage and concurrent lanes. The Engineer named the cause: on `main`'s pinned `shell-quote` 1.8.3, `parse()` of the cap input takes 137 ms against 7 ms on 1.12.0, and `runAnalysis` parses several times — about 570 ms nominal, over 1000 ms under instrumentation and load; with PR #25's 1.12.0 the same row runs in about 32 ms. D-144 r4's "other rules are slow there too" was therefore wrong on the cause: it was the old parser. Rulings:

1. **The row stays at 1000 ms and is not reworded.** It did what a ceiling is for — it caught a real slowdown and named where it lives. Loosening it to pass on 1.8.3 would hide the thing it found.
2. **E-398 rebases onto `main` after PR #25 merges**, then local CI, push and PR. D-143 r4's order already puts #25 second, so the order reads: #26, #25, #24, E-398's PR, then the stack #19 → #20/#21/#22 → #23 re-cut. E-398 does not land before #25.
3. **SECURITY.md records the corrected cause and the dependency**: the measured worst case at the cap on each parser version, and that the bound holds on `shell-quote` 1.12.0 or later — so a future downgrade or a parser regression is named by the row rather than rediscovered.
4. **Pass-4 fixes** (the `$-` crash and the `${X:-…}` default form carrying an upper-case verb) stand as built under the `SEC_CLEARED` verdict.

### Why needed
A red local CI on a correct change, with the cause in a dependency another open PR already upgrades; the choice was between moving the row and moving the merge.

### Alternatives considered
1. **Land E-398 before #25 with the row loosened or skipped on 1.8.3** — rejected: a version-conditional ceiling is the `CI=true`-only absolute D-138 r2 forbids, in another costume.
2. **Bump `shell-quote` inside E-398** — rejected: #25 is that change, reviewed under `dependency_gate`; two PRs carrying one bump conflict for nothing.
3. **Rebase after #25, row unchanged (chosen).**

### Impact
- Unlocks: E-398's PR once #25 is on `main`. Risk if wrong: #25 is delayed and E-398 waits with it — E-398 is committed and cleared, so nothing is lost by waiting.

### Rollback
None needed — an ordering ruling.

---

## D-146 — E-412 is re-scoped: no resolver leaves the sandbox; the row states what it needs and shows its child's error, and a diagnostic `node --test` always names an existing file

**Date**: 2026-11-05
**Task**: E-412 (re-scoped; its registered text is superseded by this entry)
**Decision**: The Engineer (rein-debug, iteration 1) reports that E-412's premise — taken from its own observation in D-145 addendum r5 — was wrong on both counts. (1) The privacy-cases row "generate_map redacts REPO_MAP.md" fails in an un-bootstrapped worktree because `src/mcp/ast-parser-mcp` has no installed dependencies (`web-tree-sitter` missing); the row runs `--generate-map` with its output discarded, so the only symptom was "Command failed". With the dependencies installed it passes from a temp-directory worktree (privacy-cases 32/0). `generate_map` takes its root from `cwd` and refuses anything above it. (2) The other project's test file was executed, not parsed, and not by the row: by the Engineer's own diagnostic during E-398 — `node --test` given a variable that a grep had left empty — so node's test discovery ran from the working directory and loaded a test file from a sibling project on the host (its import failed). It was not re-run. Rulings:

1. **E-412 becomes a Tier 1, tests-only task** on `e-412-privacy-row-sandbox`: (a) the row declares its need through the harness's need check (test-harness rule 1: a suite states what it needs from the host) and records a SKIP with the reason when `ast-parser-mcp`'s dependencies are absent; (b) on a real failure it prints the child's stderr instead of discarding it — a row that can only say "Command failed" costs a debugging session, as this one did; (c) no change under `src/`. E-412's registered points (1)–(4) and its `security_engineer` clause are withdrawn.
2. **A skip is for a host that has not been bootstrapped, never for the hosted check.** The hosted recipe runs the bootstrap, so the row runs there: the Engineer confirms the hosted run's skip count does not rise with this change. If the harness can distinguish "bootstrap ran" from "bootstrap never ran", the need check fails rather than skips in the first case — a privacy row that silently skips on CI is a gate that silently stopped.
3. **The diagnostic rule, one line in the path-scoped test rule file** (`src/claude/rules/test-harness.md`, the copy `.claude/rules/` loads for `tests/**`): a diagnostic `node --test` names a file that exists — the path is checked before the call, never passed as an unmatched or empty variable — because with no file operand node discovers and runs every test file it finds from the working directory, whatever project it belongs to. A rule file line is documentation, so the task stays Tier 1.
4. **The execution is filed with `skill: rein-incident`**, sanitised: an agent diagnostic ran test discovery outside the project and loaded a file from another project on the host. No project name, no home path (D-117). One occurrence is a record; the aggregator decides if it becomes a pattern.
5. **No gate rule.** `node --test` with no file operand is the normal way to run a project's own tests from its root; blocking it in safe-exec would refuse correct use to stop one mistaken call. The rule lives where the mistake is made — in the diagnostic habit — and the incident record measures whether that is enough.

### Why needed
A task registered on a wrong observation would have sent a debugging pass after a resolver that does not exist; the real findings are a row that hides its own error and a diagnostic habit that can run another project's code.

### Alternatives considered
1. **Close E-412 as invalid** — rejected: the opaque row and the missing need declaration are real and cheap to fix.
2. **Fail instead of skip when dependencies are absent** — rejected for an un-bootstrapped worktree (the host genuinely lacks what the row needs); kept for the hosted check by ruling 2.
3. **A safe-exec rule against `node --test` without a file** — rejected by ruling 5.
4. **Re-scope by ruling, same id and branch (chosen).**

### Constraints driving this decision
- test-harness-isolation.md and test-harness rule 1 (a suite states what it needs); D-088 (no new suite; the row is amended in place).
- D-117 (no private project name or home path in a tracked file); incident-tracker.md (an unpredictable event is recorded, sanitised).

### Impact
- Unlocks: E-412 as a Tier 1 task. Risk if wrong: the skip masks a broken bootstrap — bounded by ruling 2's hosted skip-count check.

### Rollback
Remove the need check and the stderr print; the row fails opaquely on an un-bootstrapped host again.

---

## D-145 addendum 3 — In a NUL-bearing blob the shell `~login` forms are not applied: they take their meaning from line and shell context a byte stream does not have; every literal class still runs on both views, and no file type or path is exempted

**Date**: 2026-11-05
**Task**: E-413 (step 4 resolved; continues)
**Decision**: E-413 stopped at its step 4 as ruled: with the two-view decode and the runs-of-six filter gone, the full-tree scan has exactly one hit, with and without the local list — `home_path` in `src/mcp/ast-parser-mcp/grammars/tree-sitter-typescript.wasm`, a vendored grammar binary of 2,342,690 bytes. WebAssembly is not on E-403's media list, so "E-403 goes first" does not cover it. The Architect read the bytes (read-only): the file contains no `/home/` and no `/Users/`, not even split by NULs; the match is the `~login` pattern (`TILDE_RE`) on a form-feed byte followed by a tilde and a `w` — three bytes — and only in the NUL-removed view; the NUL-as-line-break view has no match, and the other two grammar binaries have none in either view. It is not a path; it is D-140's coin flip, produced by a pattern two bytes long. Rulings:

1. **The rule is about the pattern, not the file type.** `TILDE_RE` and `TILDE_VERB_RE` recognise shell syntax: a login is a login because of what stands before and after it on a line of shell or prose. A blob whose decode carries U+0000 is not such a line in either view — one view invents line boundaries, the other glues unrelated bytes together — so the two `~login` forms are not applied to a NUL-bearing blob's views. Every class with a literal anchor is applied to both views unchanged: `HOME_RE` (`/home/<user>`, `/Users/<user>`), `personal_email`, `session_socket`, `client_name`, `operator_name`, and the secret formats.
2. **What that gives up, and why it is acceptable.** A `~login` inside a NUL-bearing file is no longer a finding on its own. The login that matters most is still caught there: the operator's own login is on the `operator_name` list and that class runs on both views; an embedded absolute home path — the leak a compiled binary really carries — is `HOME_RE`. A text file is unaffected: UTF-16 text decodes without U+0000 and gets every class.
3. **Not (a), not (b).** WebAssembly is not added to E-403's list: reading only its custom sections would skip the data segments, which is exactly where a compiler embeds a real build path, and it is format work to dismiss three bytes. No "opaque compiled binary" type is introduced either: the two-view scan stays for every NUL-bearing blob; what changes is which patterns are meaningful on it.
4. **Still no exemption, and the same stop rule.** No path, extension or magic is exempted. E-413 re-runs the full-tree scan: 0 hits. If a literal class (an address is the likeliest) ever matches a binary by chance, it is reported and stops the task as before, and the answer is then a structural rule for that format in E-403's manner — where text can live in it — never a path.
5. **Rows, added to E-413's six** (each naming what it extends, D-088): a NUL-bearing blob holding the form-feed, tilde, `w` shape yields no hit; the same blob with a literal `/home/user` yields `home_path`; a NUL-bearing blob with `~<an operator name>/` yields `operator_name`; a NUL-free text file with `~user/x` still yields `home_path`. E-413's registered step 4 wording ("E-403 then goes first") is superseded by ruling 4.

### Why needed
The first run of the widened scan found a hit that is not a finding; exempting the file would be the hole D-140 closed, and widening E-403 to a format it was not designed for would hide the one leak that format can really carry.

### Alternatives considered
1. **(a) WebAssembly by magic, custom sections only** — rejected by ruling 3.
2. **(b) A rule for opaque compiled binaries** — rejected: it needs a list of formats that grows with every new one, and the coin flip is in the pattern.
3. **Keep the `~login` forms on binaries but require the path form and a longer login** — rejected: still a few percent per large binary on realistic byte distributions, and a rule nobody can state in one sentence.
4. **Restore the runs-of-six filter** — rejected: it hides short and non-ASCII names (D-145 addendum 2 r1).
5. **Context patterns are for text; literal patterns are for everything (chosen).**

### Constraints driving this decision
- D-140 r2 (no exemption by path; a rule is about where an identifier can actually live); D-144 addendum 2 invariant (scanned or blocked).
- D-124 (the operator's names are a list, matched literally) — the reason ruling 2's residual is covered.

### Impact
- Unlocks: E-413 past step 4. Risk if wrong: a login that is not on the operator list, written as `~login` inside a file that also contains a NUL, passes — a deliberate construction; the literal classes and the review of a binary's provenance are what stand behind it.

### Rollback
Apply the two `~login` forms to NUL-bearing views again; the grammar binary hits again.

---

## D-145 addendum 4 — The separator view turns NUL into a space, hits fold per class and value, `rein doctor` says when this HOME's login is missing from the operator list, and non-UTF-8 buffers get a Latin-1 decode in E-414

**Date**: 2026-11-05
**Task**: E-413 (three amendments), E-414 (new)
**Decision**: E-413 is committed (3962802 on `e-413-blob-nul-views`, stacked on E-398's e9b54bc), `SEC_CLEARED`, held until E-398 pushes. `security_engineer` made three suggestions that change D-145 addendum 2's text and named one pre-existing gap. Rulings:

1. **The separator view is NUL → space, not NUL → line break** (amends addendum 2 r1). A two-word operator name stored as two NUL-terminated fields (`\0Ada\0Quill\0`) is missed by both views today: the line break splits it across lines and the removed view glues it into one word. A space still ends a word, an address and a path, so everything the line break protected is kept, and adjacent fields read as the phrase they are — a first-name field beside a last-name field is the finding, not a coincidence. No third view. The line break's only other effect was on line-anchored patterns, and the only ones, the `~login` forms, are already off for these views (addendum 3). Because the separator view of a large binary is now one long line, the Engineer records the full-tree scan's wall time before and after; the class patterns are linear by E-379's rule, and a material regression is reported rather than absorbed.
2. **Hits fold per (class, matched value), not per class per file** (amends addendum 2 r1's last sentence). Blocking is the same either way, but a listing that shows one address when the file holds two sends the operator through fix, re-run, find the next. The duplicate that the fold exists to remove is the same value seen in both views.
3. **`rein doctor` names the assumption addendum 3 r2 rests on.** That ruling accepted the `~login` trade-off because the operator's own login is on the `operator_name` list; nothing checked it. `rein doctor` prints one advisory line when `.ai/publish-scan.local.json` exists and the login of the running HOME is not among its `operator_names`: `[SCAN_LOGIN_UNLISTED] this HOME's login is not in operator_names — add it to .ai/publish-scan.local.json`. The line never prints the login itself (doctor output is pasted into issues), is silent for a neutral placeholder login and for a clone without the local file (where the identity rule is skipped by design), and leaves the exit status unchanged. It lives in the doctor, not in `loadScanConfig`: a library that prints on every commit is noise, and the doctor is where configuration drift is already reported.
4. **Non-UTF-8 buffers get a Latin-1 decode — E-414, not E-413.** Pre-existing: a non-ASCII name in Latin-1 text, in a mixed-encoding buffer, or in a UTF-16 run inside a binary decodes as UTF-8 to U+FFFD and is missed. One rule covers the three: a buffer that is not valid UTF-8 is also decoded as Latin-1 (Windows-1252) and that text goes through the same views; with NUL removed, a UTF-16LE run of code points up to U+00FF reads as its letters. Valid UTF-8 and BOM-detected UTF-16 are unchanged, and a value found in both decodes is one hit by ruling 2. It widens what every non-UTF-8 file yields, so it is its own task — Tier 2, `security_engineer` re-read, after E-413 and before E-403, with the tree scan re-run under addendum 3 r4's stop rule. The `~login` forms follow addendum 3 unchanged: they are off only for views of a NUL-bearing buffer; a NUL-free Latin-1 text file is text and keeps them. E-414's registered wording "or non-UTF-8 buffer" is superseded on that point by this sentence.
5. **Rulings 1–3 are amendments to E-413**: one follow-up commit on `e-413-blob-nul-views`, the delta re-read by `security_engineer`. Rows: the two-field name hits `operator_name`; two distinct addresses in one NUL-bearing file are both listed; the doctor line prints for an unlisted login, is silent for a listed one, a placeholder and a clone without the local file, and never contains the login.

### Why needed
Three places where the widened scan still judged less than the file held or reported less than it found, and one assumption the previous ruling made without a check.

### Alternatives considered
1. **A third view (NUL → space beside the line-break view)** — rejected: the line-break view then protects nothing the space view does not.
2. **Implicitly treat the running login as an operator name at scan time** — rejected: a login that is also a common word would match across the tree, and a one- or two-letter login is the coin flip again; a named advisory is the measured step.
3. **Record the Latin-1 gap as an accepted residual** — rejected: an operator with a non-ASCII name in a legacy-encoded file is an accidental leak, not a construction, and the fix is one bounded decode.

### Constraints driving this decision
- D-144 addendum 2 invariant; D-140 r2 and D-145 addendum 3 r4 (no exemption; a literal chance match stops the task).
- E-379 (class patterns are linear on long input); D-124 (operator names are a literal list); D-088.

### Impact
- Unlocks: E-413's amendment and E-414. Risk if wrong: ruling 1 lets two unrelated adjacent fields read as a listed two-word name — that requires both words of a listed name side by side, which is the thing the list is for.

### Rollback
Ruling 1: NUL → line break again. Ruling 2: fold per class per file. Ruling 3: delete the doctor line. Ruling 4: revert E-414.

---

## D-145 addendum 5 — E-413's amendment is accepted as built; the fake-token mark is not honoured in a NUL-bearing blob; the held stack stops at three tasks

**Date**: 2026-11-05
**Task**: E-413 (accepted), E-414 (next), E-401 (additions), PR #28
**Decision**: The addendum 4 follow-up is committed (2aecde7 on `e-413-blob-nul-views`, over 3962802 and E-398's e9b54bc), `SEC_CLEARED`, held unpushed behind E-398. Full-tree scan: 0 hits with and without the operator list; wall time 8.9 s before, 5.5 s after. Rulings:

1. **Accepted as built**: NUL → space; the fold per (class, value) with the Engineer's containment fold, so the removed view's gluing of two neighbouring values is not listed as a third (cost recorded: a value contained in a longer listed one is listed once; blocking identical over 20,000 random inputs); the doctor advisory through `publish-scan.mjs doctor`.
2. **The fake-token mark is not honoured in a NUL-bearing blob.** The re-read caught addendum 4 r1's regression: with NUL → space a distant `privacy:allow-fake-token` mark shared a "line" with a real token and excused it. The mark is a statement about a line of text; a NUL-bearing blob has no lines, and fake tokens live as text under `tests/fixtures/`. Same reasoning as addendum 3 r1, applied to the one other thing in the scanner that reads line context.
3. **Residuals.** The constructed `xx\0Fab\0rikam\0yy` (a name split by a NUL and glued to neighbours on both sides) is recorded in SECURITY.md as accepted: it is a deliberate construction and no byte-level view catches every such shape. The doctor's pre-existing error lines print the absolute `.ai` path, which carries the login that addendum 4 r3 keeps out of doctor output: they print the project-relative path instead — one line and one row, folded into E-414.
4. **Sequence.** E-414 is next, stacked on E-413 — it builds on E-413's views and cannot sit elsewhere. Then the E-401 additions of D-145 addendum r4 (the `rein_sync` header at 510 s, the sweep, the advisory line) as commits on `e-401-budgets`, which wait on no merge. **The held stack stops at three tasks**: E-403 (Tier 3, same file) is not stacked on E-414 while E-398 is unpushed — a fourth unpushed task would put a Tier 3 gate change behind a rebase that no hosted run has seen.
5. **PR #28**: hosted skips 2, equal to #26's 2 — D-146 r2's condition is met; it merges on the operator's go, independent of the order in D-144 addendum 4 r2.

### Impact
- Unlocks: E-414; the E-401 additions. Risk if wrong: ruling 2 makes a fake token inside a NUL-bearing fixture a finding — such a fixture states its tokens in a text file instead.

### Rollback
Ruling 2: honour the mark in every blob again (the regression returns). Ruling 4: none — an ordering ruling.

---
## D-145 addendum 6 — Client names take the operator-name boundary; the Windows-1252 decoder is built on first use; E-414 and the E-401 headers are accepted as built

**Date**: 2026-11-06
**Task**: E-414 (accepted, one follow-up commit), E-401 (additions accepted)
**Decision**: E-414 is committed (174bab0 on `e-414-latin1-decode`, over E-413 and E-398), `SEC_CLEARED`, tree scan 0 hits with and without the operator list (6.9 to 8.5 s; was 5.5 s — the second decode of non-UTF-8 buffers, accepted). The stack is at the cap of addendum 5 r4. Rulings on what the review left:

1. **Client names are bounded exactly as operator names are.** `scanText` builds the client pattern with ASCII `\b` and no `u` flag, so a listed name whose first or last letter is not ASCII (`Ñandú SA`) matches only when glued to a word character and never in ordinary prose — the list reads as covered and is not. One builder makes both patterns: NFC on the listed name, the Unicode lookarounds (not preceded and not followed by a letter or digit), the whitespace-run and non-breaking-hyphen loosening, flags `iu`. Consequences accepted on purpose: a client name inside an identifier (`acme_config`, where `\b` saw `_` as a word character) is now a hit, and a name written with a no-break space is a hit. Both are the name in a tracked file.
2. **Condition** (addendum 3 r4, unchanged): the full-tree scan with the operator's list is 0 hits after the change. A new hit is a finding — the Engineer stops and reports the file and line, and does not narrow the pattern to pass.
3. **Rows** in `tests/unit/publish-scan.test.mjs`, extending the existing client-name rows (D-088): a listed name starting and ending in a non-ASCII letter hits in prose; the same name inside a longer word does not; a listed ASCII name followed by `_` hits; the existing rows stay green unchanged.
4. **Where.** A follow-up commit on `e-414-latin1-decode` inside E-414, as 2aecde7 was for E-413 — same function, same file, and a fourth task would break the cap. `security_engineer` re-reads the follow-up only.
5. **The Windows-1252 decoder is constructed on first use, not at module load.** At load, a Node built without full ICU fails every commit with a stack trace, whether or not any staged file needs that decode. On first use the failure sits inside the scan, so D-144 r2's path turns it into `[PUBLISH_GATE] <message>` + `[COMMIT_BLOCKED]` only when a non-UTF-8 buffer is actually scanned. Still fail closed (D-144 addendum 2 invariant). No fallback decode and no new row: the generic throwing-scan row already covers the path, and a seam to fake a missing ICU costs more than the case is worth (D-088). Same follow-up commit.
6. **E-401 headers accepted as measured.** `rein_sync` is 512 s (3 × 170.4 s), not the 510 of addendum r4: D-138's rule is the formula, and a number written in a ruling is the measurement of its day. The nine new and five raised headers and the advisory `[SUITE_TIMEOUT_UNDECLARED]` line (exit unchanged) stand.

### Alternatives considered
1. **Leave client names on `\b`, document it** — rejected: the operator cannot tell from the list that a name is unmatchable; a silent miss in the one class that exists to protect a third party.
2. **Add the `u` flag only** — rejected: `\b` stays ASCII under `u`; it changes nothing.
3. **A hand-written 0x80–0x9F table so no ICU is needed** — rejected: every official and distribution Node carries full ICU; the table is code and a row for a host nobody has reported.
4. **A separate task for ruling 1** — rejected: it would stack a fourth task on a held stack, or branch from main and conflict with the three held commits on the same lines.

### Impact
- Unlocks: E-414's follow-up; the E-401 commit once the shared tree can switch (D-147). Risk if wrong: ruling 1 surfaces identifiers that merely contain a short client name — the list holds full names, and ruling 2 reports rather than hides such a hit.

### Rollback
Ruling 1: the `\b` pattern again (the miss returns). Ruling 5: construct at load again.

---

## D-147 — The Architect commits its ruling files with every handoff; a handoff leaves no tracked `.ai/` path dirty

**Date**: 2026-11-06
**Task**: E-401 (unblocked), E-415 (skill text)
**Decision**: Since D-143 the Architect left `.ai/DECISIONS.md`, `.ai/architect.md`, a blueprint and the generated views (`TASKS.md`, `REVIEWS.md`, `state.json`) uncommitted "for the Engineer to carry", and committed only `.ai/COMM.md` (D-104). Six dirty tracked files then blocked the shared working tree from switching to `e-401-budgets`, so no critic stamp could be bound to that HEAD and a finished change sat uncommitted in a scratch worktree. From now on:

1. **The handoff commit names every tracked `.ai/` path the turn dirtied** — the ruling files and the generated views as well as `COMM.md` — with `git commit --only <paths>`, on the current branch. The commit hook already waives the Gate 2 stamp when every staged path is inside `.ai/` or `plans/` (`[ARCHITECT_LANE]`), and the privacy gate still runs on them. Applies to both roles: the rule is that a handoff leaves `git status -- .ai/` clean of tracked changes.
2. **This round's backlog is committed as 0fc7d6b** on `upgrade/audit-fix-2026-11-02` (D-143..D-146 with addenda, `architect.md`, the scanner blueprint, the views). The privacy gate refused it three times first, on example logins in the Architect's own ruling text (D-145 addendum 3); the examples now use the scanner's placeholder login. Recorded because it is the gate working as ruled: a ruling file is a tracked file.
3. **Carrying rulings to other branches is a cherry-pick of that commit** (`.claude/rules/ai-bookkeeping.md`), never a stash and never a dirty tree.
4. **Not ruled here:** a critic stamp binds to the shared tree's HEAD, so a commit made in a second worktree cannot be stamped. With rule 1 the shared tree can always switch, which removes this round's blocker; changing what a stamp binds to is a gate change (Tier 3) and waits for evidence that rule 1 is not enough.

### Why needed
Two panes share one working tree. Uncommitted bookkeeping in it is a lock on every other branch that carries a different version of those files, and nobody holds the key but the pane that wrote them.

### Alternatives considered
1. **Keep leaving ruling files for the Engineer** — rejected: it is what blocked E-401, and the Engineer may not write Architect-owned files to resolve it (D-065).
2. **A dedicated bookkeeping branch** — rejected: D-140..D-142 live only on the stacked branches, so no single base holds the whole decision log until they merge; one more branch to reconcile.
3. **Let stamps bind to a worktree HEAD now** — rejected for now, see rule 4.

### Impact
- Unlocks: the E-401 commit. Risk if wrong: bookkeeping commits ride whichever branch the shared tree is on, as `COMM.md` commits already do; they are `.ai/`-only and cherry-pick cleanly.

### Rollback
Return to committing `COMM.md` only (the lock returns).

---
## D-147 addendum — The handoff's path list is taken against HEAD; a new `.ai/` file is added by name; E-401, E-414's follow-up and E-415 reviewed

**Date**: 2026-11-06
**Task**: E-415 (PR #29, one amendment before merge), E-414 (follow-up accepted), E-401 (accepted)
**Decision**: Review of the Engineer's 14:00 UTC handoff.

1. **E-415's command lists paths with a worktree-against-index diff, so a path that is already staged is not named.** After any `git add` of an `.ai/` file — the Architect's own retry after a privacy-gate refusal on 2026-11-06 is the case — the list is empty for that file, the commit carries `COMM.md` alone, and the file stays staged and dirty: the lock D-147 exists to remove. The list is taken against `HEAD` (`git diff --name-only HEAD -- .ai/` with the same `COMM.md` exclusion), which names staged and unstaged changes alike. One word in each of the four skill copies and in the row's pattern; the row's fixture stages its dirtied `.ai/` file before the step, so it fails on d3fd136 and passes after.
2. **A new `.ai/` file is added by name by the role that created it** (a new blueprint: `git add -- <path>` before the step); it is then in the `HEAD` list. No directory-wide add: `.claude/rules/ai-bookkeeping.md` keeps staging to named paths, and an untracked scratch file must not ride a handoff. One sentence in each skill.
3. **E-414's follow-up (b6f8542) is accepted as built**: one `_namePattern` for both lists; entries trimmed and escaped per word and hyphen part; client matches collected with `matchAll` so redaction covers every spelling on a line; the decoder built on first use. `SEC_CLEARED`, tree scan 0 hits both ways. The reported P3s stand as accepted: the `_` widening is D-145 addendum 6 r1's stated consequence; `straße` against `STRASSE` is case folding the `i` flag does not do, and a listed name is written in the list the way it is written in the world.
4. **E-401's additions (fae100f on #21) are accepted**: local `rein ci run` 7040/0.
5. **PR #29's one red hosted job is not its change.** macOS node 22 shard 3/4: `telemetry_test.sh` "hook warm-path (steady-state max)" at 257 ms then 232 ms against a 222 ms relative bound, load1=13 on 3 CPUs. A timing row on a loaded host, informative under D-137; every other job is green. The Engineer re-runs that job once after the amendment push and does not touch the bound. If it fails again on an idle-enough host it is reported, not tuned (D-138).

### Impact
- Unlocks: PR #29's merge after the amendment. Risk if wrong: none beyond a second push to a Tier 1 PR.

### Rollback
Ruling 1: the index diff again (staged paths are skipped again).

---
## D-148 — `rein ci run` tells the harness when it is hosted; timing rows use their absolute bound there, as designed

**Date**: 2026-11-06
**Task**: E-416 (new), PR #29 (merges on its green re-run, unchanged)
**Decision**: The second failure of `telemetry_test.sh` "hook warm-path (steady-state max)" on PR #29 (226 then 222 ms against a 214 ms relative bound, load1=15 at the row on 3 CPUs) is reported per D-147 addendum r5. It is not the change and not the bound; it is a lost contract. `assert_perf` (tests/lib/assert.sh) uses the absolute bound when `CI=true` and the host-relative bound otherwise, and the row's own comment says "the absolute 250 ms still governs on CI, where the hardware is known". But every hosted full leg runs through `rein ci run`, whose isolation is by construction (`env -i` with a curated list, `CI` among the reserved names), so the suites see `REIN_CI=local` on GitHub exactly as on a laptop and the row has been host-relative on hosted runners since `rein ci run` became the hosted command (D-072). Only the fast tier, which the workflow runs as `tests/run.sh --tier fast` directly, still sees `CI=true`. The relative bound is the right one for unknown hardware and the wrong one for a known 3-CPU runner at load 15: at 226 ms the absolute bound passes by 24 ms and the relative one fails by 12.

1. **`rein ci run` sets `REIN_CI=hosted` when its own environment carries `GITHUB_ACTIONS=true`, else `REIN_CI=local`.** One derived bit in the curated list; `CI` itself stays reserved and is never forwarded. Isolation by construction is kept: the value is computed, not copied.
2. **`assert_perf` takes the absolute bound when `REIN_CI=hosted`**, in addition to the existing `CI=true` and `REIN_PERF_ABSOLUTE=1`. The retry-under-load path is unchanged. No bound in any row changes (D-138).
3. **`tests/run.sh` tests `REIN_CI` for non-empty where it now tests `== local`** (the throwaway-HOME, leak-fails-the-run and telemetry-growth checks), so `hosted` is treated as CI there too; the fast-tier 60 s budget keeps its `CI=true` key, since that tier runs directly.
4. **Rows (D-088):** the `rein_ci_test.sh` env row is extended — `GITHUB_ACTIONS=true` in the caller's environment yields `REIN_CI=hosted` in the run's environment and still no `CI`; the `assert_perf` row is extended with the mode under `REIN_CI=hosted` and `REIN_CI=local`. No new suite. Tier 2.
5. **PR #29 is unchanged**: it merges when its one re-run job is green, as the Engineer planned; E-416 is the fix for the class.

### Alternatives considered
1. **Raise the row's relative slack** — rejected: tuning a bound to a loaded host (D-138), and every other relative row stays exposed.
2. **Absolute mode whenever `REIN_CI` is set** — rejected: a local `rein ci run` on a slow laptop would then judge by numbers measured on GitHub's hardware; run.sh rule 2 says a developer machine's speed is not a verdict.
3. **Pass the outer `CI` through** — rejected: `CI` is reserved by the isolation contract, and forwarding a verbatim variable is the hole the curated list closes.
4. **Skip timing rows when the host is overloaded** — rejected: a skip on a hosted check hides (D-146 r2); the absolute bound was designed for exactly this host and passes.

### Impact
- Unlocks: no more red hosted legs from this row at this load; the harness finally runs as the row comments describe. Risk if wrong: a hosted runner slower than the absolute bounds assume turns red for real; that is the regression signal the absolute bound exists for.

### Rollback
Remove the derived bit; the suites see `local` again and the rows go back to relative on hosted runners.

---

## D-148 addendum — The node unit timing rows follow the same rule; the carry is accepted; a Gate 2 self-stamp on a verbatim bookkeeping cherry-pick sets no precedent

**Date**: 2026-11-06
**Task**: E-416 (scope extended), PR #21, PR #29
**Decision**:

1. **`tests/unit/operand-scope.test.mjs` is the same class, not the same mechanism.** Its three `assertInside` rows assert both a baseline-relative budget (200 + 20 × a baseline taken an instant earlier) and the 1000 ms ceiling (D-144 r4), always, with no CI key — so E-416 r2 does not reach them, and on PR #21's first push the "CodeQL's pathological git and path inputs" row failed at load 56.72 on 3 CPUs. The rule of D-148 applies: on a known runner the ceiling governs. Under `REIN_CI=hosted` these rows assert the ceiling only and print the relative figure as they do now; elsewhere both. Folded into E-416 (one file, three rows, no bound changes). The reason the relative term exists — a slow developer machine must not pass a real regression by its ceiling alone — is unchanged where it applies.
2. **The carry (f1d1f7b on #21) is accepted.** The Engineer's checks are the right ones: every COMM and DECISIONS heading from the audit tip present, bc72c89's lines kept in order, D-143 … D-147 addendum then D-148, no stamp or task lost in `state.json`, nothing outside `.ai/` changed.
3. **The three Gate 2 stamps the Engineer recorded on its own cherry-picks are acceptable for this carry and are not a precedent.** The `[ARCHITECT_LANE]` waiver is role-bound, so an Engineer commit that touches `DECISIONS.md` or `architect.md` is asked for a stamp even when its content is an Architect commit carried verbatim. A committer-written stamp is acceptable exactly when the commit's `.ai/` content is the Architect's own, carried by cherry-pick (D-147 r3) with conflicts resolved by insertion only; an Engineer-authored change to an Architect-owned file remains a §35 violation whatever stamp sits on it. Whether the waiver should recognise a cherry-pick is not decided here; it waits for a second occurrence.
4. **PR #29**: the Engineer's plan stands — not re-run as is; merge #21 when green, merge main into #29, push. The red re-run is `exec_form_hooks_test.sh` at the 180 s default under load 53.84, the case E-401's 531 s header fixes, which #29 does not carry.

### Impact
- Unlocks: E-416 covers every timing row the hosted runners have failed under load this week. Risk if wrong: ruling 1 lets a regression between the relative budget and 1000 ms pass on hosted runners only; local runs and the fast tier still see both bounds.

### Rollback
Ruling 1: assert both bounds under `hosted` again.

---

## D-148 addendum 2 — E-416 accepted as built, including the privacy-cases skip fix

**Date**: 2026-11-07
**Task**: E-416 (PR #32), PR #31, PR #22
**Decision**: PR #32 (6131d65 and the merge of main) matches D-148 r1–r4 and addendum r1 line for line: the derived `ci_mode`, `CI` still reserved, `assert_perf` absolute under `hosted`, the three `run.sh` keys on non-empty `REIN_CI`, rows E-416.01a–b and P4–P6 extending E-386.H3 and E-265.P1–P3.

1. **The one addition is accepted and was required.** The privacy-cases repo_map row read "bootstrapped" from `REIN_CI === "local"`; under `hosted` a missing dependency would have become a silent skip on GitHub — the thing D-146 r2 forbids. It now counts any `REIN_CI`. This is r3's rule applied to a consumer r3 did not list; a reviewer finding it is the review working.
2. **The marker-check exemption** in `rein_ci_test.sh` for the one derivation line is accepted: the line is the ruling's.
3. **Order**: #32 on green; main into #31 (the held stack, `.ai`-only conflicts from #21's carry — regenerate the views from the state index, insert the decision entries in order) and into #22; CI on each; merge; re-cut #23. SECURITY.md's recorded cause for the 1000 ms row (D-144 addendum 4 r3) is accepted as written: shell-quote 1.8.3 at 543/131 ms against 1.12.0 at 21/4 ms, Architect and Engineer medians.

### Impact
- Unlocks: #31, #22, #23. Risk if wrong: none new.

### Rollback
None — an acceptance.

---

## D-148 addendum 3 — The fixture isolation fix is accepted; an absolute bound that fails on the retry is re-declared by D-138 r2's formula, not nudged

**Date**: 2026-11-07
**Task**: E-416 (PR #32, b025b59)
**Decision**: Four red legs on #32's first hosted run, two causes, both fixed by the Engineer:

1. **Accepted**: the `harness_isolation` verdict fixture and the E-239.05 printer cleared only `CI` and inherited `REIN_CI=hosted` from the run, so rows that state their own mode took the absolute path. Both now unset `REIN_CI` and `REIN_PERF_ABSOLUTE` before each row. This is the one place a fixture must not see the run's hosted bit: it is asserting the mode logic itself.
2. **Accepted**: `hooks_surface` E-284.01f (PermissionDenied foreground latency, best of five, 20 ms absolute) passed no remeasure function, so the retry-under-load path of E-296 never ran; it now has one. Bound unchanged. 23 ms at load1=36 on 3 CPUs is a loaded host, not a verdict.
3. **The standing rule for the next failure, so no round trip is needed.** If an absolute bound fails on the retry too, on a hosted runner, it is re-declared by D-138 r2: a ceiling at five times the hosted median of that row's green runs, measured over the recorded hosted logs across both OSes, with the number and the runs it came from named in the commit. It is never set to "the failed figure plus a little": that is the tune D-138 exists to stop. The baseline-relative assertion beside it keeps catching regressions below the ceiling. E-284.01f at 20 ms and the warm-path row at 250 ms (276 ms first measurement at load 95 on #29, retry 222) are both under this rule; neither moves until it fails on a retry.
4. **The scan is noted**: E-284.01f was the only `assert_perf` row within 25 % of its absolute bound across #32's hosted legs. No other row needs attention from this run.

### Impact
- Unlocks: #32's push and merge. Risk if wrong: ruling 3 lets a bound rise to 5× median in one step; the relative assertion beside it is the regression catch (D-138 r2's own reasoning).

### Rollback
None — acceptances and a restatement of D-138 r2.

---

## D-149 — The test_lines budget rises to 42725 for this week's ruled rows; nothing is consolidated to pay for them

**Date**: 2026-11-08
**Task**: E-408 (PR #22, 3760774), then #23
**Decision**: `rein ci run` on #22's merge of main is green (7111/0/25, leaked 0, unit PASS) except `[BUDGET_REGRESSION] test_lines` — recorded 41800 (D-132 addendum 6), measured 42725, limit 42636 at the 2 % slack. Main alone after #31 measures 42546, inside the slack; #22's E-408 rows take the merged tree past it. Every line of the 925 traces to a numbered ruling that ordered it: the E-398, E-413 and E-414 contract and unit rows (D-144 and D-145 with addenda), E-412 (D-146), E-415's D-104 rows (D-147), E-401's U1–U3 and the suite headers (D-138), E-416's rows (D-148 and addenda), E-407 and E-408 (D-141 addendum r3).

1. **Budget**: `rein ci budget set --ruling D-149 test_lines=42725` — the measured value, no headroom, as D-132 addendum 6 r1 set it and for the same reason: the 2 % tolerance is the headroom. On #22's branch, since that is the tree that measures it; #31 and main pass as they are.
2. **No consolidation is ordered.** D-088 r11 lets the Architect name rows to merge or delete instead of raising. The rows this week were each ordered to extend a named existing row rather than open a suite, which is the consolidation D-088 asks for at the time of writing; the Architect finds no two rows asserting one behaviour from the list above. Deleting a row to pay for another is not an economy, it is a trade of coverage for a number.
3. **The trend is the finding to carry, not to act on yet.** The budget has risen twice in ten days (D-132 addendum 6: +1311; this: +925), each time by rulings. The rows were the week's gate hardening and are the cheapest layer each could sit at. If the next regression comes from rows that do not harden a gate, the Architect reviews the suites for rows that pin the same behaviour at two layers before raising again.
4. **Not a precedent for growth without a ruling** (D-132 addendum 6 r3 restated): a later `[BUDGET_REGRESSION]` that does not trace to numbered rulings is a FAIL.

### Alternatives considered
1. **Name rows for deletion** — rejected: no duplicate found; every row traces to a ruling this week and extends a named row (D-088 r3).
2. **Set the budget with headroom** — rejected (D-132 addendum 6 alt 2): the tolerance is the headroom.
3. **Merge #22 before #31 so main carries the growth in two steps under the slack each time** — rejected: the sum is the same tree; sequencing the measurements to dodge the gate is the regression hidden, not avoided.

### Impact
- Unlocks: #22's push and merge, then the #23 re-cut. Risk if wrong: none beyond the number; the next run re-records.

### Rollback
`rein ci budget set --ruling D-149 test_lines=41800` restores the previous value.

---

## D-150 — Rein becomes three repos: `rein` keeps the logic, `rein-app` (Rust) is the shell, `rein-plugins` is a Claude Code marketplace

**Date**: 2026-11-08
**Task**: P-50 (the release-artifact and doctor-JSON contract owed by this repo); plans handed to the `rein-app` and `rein-plugins` Architects
**Decision**: The operator wants an installable application (brew, Windows installer) that carries the whole setup — panes, plugins, commands — and asked how hard a Rust wrapper is. Ruling: Rust is the shell, not a rewrite. The logic (bash CLI 6,671 lines, 17 Node MCP servers of about 25,000 lines, 10 hooks, the gate, 7,100 test rows) stays here and ships as a signed release artifact the app installs into the stable Rein home layout; the app owns distribution, updates, process supervision, per-profile settings in a fixed allow-list of keys, and the window. tmux stays the multiplexer through the app's phase 2; Windows runs Rein inside WSL2 (tmux and the gate are POSIX; native Windows is out of scope until the gate is ported, not decided). Specialist agents, optional skills and templates move to a plugin marketplace in groups; the gate, the role machinery and the critics never move. The shared contract is `plans/rein-ecosystem-contract.md`; the per-repo plans are `plans/rein-app-plan.md` and `plans/rein-plugins-plan.md`. A change to the contract is a D-### here and a notice to both repos.

### Alternatives considered
1. **Full Rust port of the logic** — rejected: four to six months, forks 25,000 tested lines and a POSIX security model, no user-visible gain over a shell.
2. **Replace tmux with app-drawn panes from the start** — rejected for phases 1–2: doubles phase 2 and changes `rein pane`'s contract before the app has users; a later phase with its own ruling.
3. **Native Windows** — rejected: the hooks and gate assume bash, file modes and POSIX tokens; the WSL2 shape (Docker Desktop, VS Code) is days, not months.
4. **One repo for everything** — rejected: the app's release cadence (signing, installers) and the plugins' cadence are both unlike the gate's; the test harness here must keep describing the installed layout.

### Constraints driving this decision
- D-132 hard-deny (no agent weakens the gate or its settings): the app writes only `hooks` via `rein install`, `enabledPlugins`, `extraKnownMarketplaces`, `attribution`.
- D-055 (skill names must not collide across a shared `.claude/skills/`); D-076 (legacy-mention allowlist when files leave this repo); D-117 (no operator identity in tracked files, enforced in all three repos).

### Impact
- Unlocks: the two repos' first blueprints and E-## bootstraps; P-50 here. Risk if wrong: the layout guarantee in §2.2 of the contract becomes a tax on this repo's refactors; a layout change is a major version, which is the right price.

### Rollback
Archive the two repos; this repo is unchanged by their existence until P-50 ships, and P-50's artifact is additive.

---

## D-151 — A skill or agent moves to `rein-plugins` as a clean cut at a `rein` minor version; there is no window in which both provision it

**Date**: 2026-11-08
**Task**: rein-plugins E-3 (group 1) and E-5 (group 2); the matching removing E-## in `rein`, registered by this Architect when each copy lands
**Decision**: Each move group flips in one `rein` minor release. That release removes the group from what `rein sync` provisions and from the source tree, updates the D-076 legacy-mention allowlist, and is tagged the same day the marketplace publishes the group. Before the tag the marketplace copy is `copied` (installable, unadvertised); at the tag the MOVES.md row flips to `moved`. Migration aid instead of a window: `rein sync` prunes the stale provisioned copy through the sync manifest (E-220), and `rein doctor` prints one advisory line per moved unit still found in a project's `.claude/skills/` or `.claude/agents/` — `[SKILL_MOVED] <name> now ships in the rein-plugins marketplace as <bundle>:<name>; enable the plugin` — exit unchanged. Both land in the same removing E-##.

### Why needed
Claude Code namespaces plugin units as `<plugin>:<name>`, so a moved skill is invoked under a new name anyway; a transition window would leave two copies with different names and one of them stale, which is the drift the sync manifest and D-076 exist to prevent. A clean cut with a doctor line tells the operator what to enable and when.

### Alternatives considered
1. **Transition window with both provisioned** — rejected: two copies, one stale, and a name-collision rule to police it.
2. **Marketplace first, `rein` removal whenever** — rejected: the allowlist and the sync manifest would drift for an unbounded time; the tag is the single moment both repos agree on.

### Impact
- Unlocks: rein-plugins E-3/E-5 flipping to `moved`. Risk if wrong: an operator on an old `rein` minor sees no doctor line until they update; `rein doctor` already reports the version gap.

### Rollback
Re-add the group to `rein sync` in a patch release; the marketplace copy stays installable.

---

## D-152 — `security_engineer`, `identity_guardian`, `scope_safety` and `trigger-audit` stay in `rein`; none moves

**Date**: 2026-11-08
**Task**: rein-plugins (what never moves)
**Decision**: All four are gate machinery, not domain specialists: `security_engineer` is the Tier 3 reviewer `rein-review` dispatches and ENGINEER.md's mandatory trigger on auth or secrets; `identity_guardian` is the PII gate other skills name as a required gate; `scope_safety` enforces filesystem and shell scope on every operation; `trigger-audit` is the check that the mandatory dispatches happened. A reviewer that the gate depends on cannot live in an optional plugin a profile may not have enabled. Revisited only if the gate itself stops depending on one of them.

### Alternatives considered
1. **Move `identity_guardian` as part of a privacy bundle** — rejected: `seo_content_generator` and the privacy rules name it as a required gate; a required gate is not optional.

### Impact
- Unlocks: rein-plugins' "never moves" list is final for this phase. Risk if wrong: none; keeping them here costs nothing.

### Rollback
A later D-### naming the unit and the gate change that frees it.

---

## D-153 — P-50 contract answers for rein-app: minisign with the public key baked into the app, manifest schema 1, doctor JSON shape, accounts.json surface, and what an upgrade preserves

**Date**: 2026-11-08
**Task**: P-50 (these rulings are its decisions; the blueprint records them), rein-app E-3/E-5
**Decision**: Answers to the rein-app Architect's five open items. They bind both repos from now; the P-50 blueprint and its E-## tasks implement the `rein` side.

1. **Signature scheme: minisign.** Each release publishes `rein-X.Y.Z.tar.gz`, `rein-X.Y.Z.tar.gz.minisig` and `manifest.json` (the manifest is inside the signed tarball AND beside it; the app verifies the tarball signature, then the per-file sha256 from the manifest inside). **Trust root: the public key is baked into the app at build time.** A key rotation is therefore an app release, on purpose: the installer is the trust anchor, and an installer that fetches its own trust root verifies nothing. The manifest carries `key_id` (the minisign key id) so an app with an older key fails with one line naming the newer app it needs, never a bare signature error. Sigstore rejected: it needs network to a transparency log at install time and identity-based trust that a self-contained installer cannot pin.
2. **manifest.json schema 1** (paths relative to the Rein home, forward slashes, no `..`):
   `{ "schema": 1, "version": "X.Y.Z", "min_node": "22.5.0", "key_id": "<minisign key id>", "layout": { "mirrored": ["bin","hooks","mcp","shared","claude","contracts","templates","copilot","scripts","config"], "operator_owned": [see r5] }, "files": [ { "path": "bin/rein", "sha256": "<hex>", "size": 123, "mode": "0755" } ] }`.
   `mode` is present because `install-rein.sh` marks `bin/rein` and `hooks/*.sh` executable; the app applies it rather than guessing. The app rejects an unknown `schema`, a path outside the layout, or a file in the tarball that the manifest does not list.
3. **`rein doctor --json`** (P-50 adds it): `{ "version": "X.Y.Z", "status": "ok|warn|fail", "checks": [ { "id": "<stable snake_case id>", "status": "ok|warn|fail", "line": "<the text line doctor prints>", "fix": "<the fix line, or null>" } ] }`. Every check that prints a fix in text form has it in `fix`. Until it ships the app passes the text through verbatim and parses nothing — confirmed as the right interim.
4. **accounts.json**: the only field the contract guarantees is `accounts.<name>.config_dir` (absolute path of that profile's Claude config directory); `default` means the default config dir and is not listed. Everything else is opaque and preserved byte-for-byte by anything that rewrites the file. P-50 publishes the schema as `docs/accounts.md` plus a JSON schema the test harness pins; until then the app's reading is correct.
5. **What an upgrade preserves** — the rein-app assumption is corrected: `config/` is MIRRORED (replaced), with exactly two files kept: `config/rein-workspace.txt` and `config/install-stamp.json`. Operator-owned and never touched by an install: `accounts.json`, the gate's override file, `secrets/`, `run/`, `memory/`, `incidents.ndjson`, `telemetry.sqlite`, `INSIGHTS.md`, `memory-palace.md`, and inside `mcp/` the `node_modules/` directories and `package-lock.json` that `npm install` wrote (protected during the mirror). Everything else under the mirrored directories is replaced; a file in a mirrored directory that the tarball does not ship is deleted (`bin/` is pruned explicitly). `VERSION` is written after the copy, tmp-and-rename. The reference is `install-rein.sh`; the layout-equality test in rein-app E-5 compares against it on the same version, and P-50's manifest `layout.operator_owned` lists exactly these so the app reads the rule from the artifact, not from this text.
6. **Marketplace registration** (rein-app D-002: github source, ref `stable`, `enabledPlugins` `<plugin>@rein-plugins: true`): accepted; the `stable` ref is rein-plugins' to maintain and is not part of this contract.

### Alternatives considered
1. **Sigstore keyless** — rejected (r1). 2. **Fetch the public key from the release** — rejected: a trust root fetched from the thing it verifies is not a trust root. 3. **Preserve all of `config/`** — rejected: it ships templates the install must update; only the two stamp files are the operator's.

### Impact
- Unlocks: rein-app E-3 (manifest parse), E-5 (layout writer), the verifier seam's real implementation. Risk if wrong: a key rotation forces an app update before a `rein` update installs; acceptable and visible by the `key_id` line.

### Rollback
Schema 2 with a migration note; the app refuses unknown schemas, so an old app fails closed.

---

## D-153 addendum — The manifest generator is a `rein` command runnable from a checkout; `layout.operator_owned` uses a gitignore-style subset

**Date**: 2026-11-08
**Task**: P-50 (both are requirements its E-## must meet), rein-app E-5
**Decision**: Two requests from the rein-app Architect, decided now so both matchers are written to one rule.

1. **The manifest generator ships as `rein release manifest <tree> [--out <dir>]`**, implemented in `src/shared/release-manifest.mjs` and callable from a checkout without an install (the release workflow and rein-app's E-5 layout-equality test both run it). It produces `manifest.json` and the tarball from a staged tree; signing is a separate step (`rein release sign`, minisign, key from `REIN_RELEASE_KEY`) so a checkout can build an unsigned artifact for tests. Test key pair convention: the harness ships a throwaway minisign key pair under `tests/fixtures/release/` whose public key is NOT the one any app bakes in; rein-app generates its own for its fixtures and never trusts ours.
2. **`layout.operator_owned` entries use a gitignore-style subset**: a literal path; a trailing `/` meaning the directory and everything under it; `*` matching within one path segment; `**` matching across segments. No `!` negation, no character classes, no leading `/`. The list for schema 1 is: `accounts.json`, the gate's override file, `secrets/`, `run/`, `memory/`, `incidents.ndjson`, `telemetry.sqlite`, `INSIGHTS.md`, `memory-palace.md`, `config/rein-workspace.txt`, `config/install-stamp.json`, `mcp/*/node_modules/`, `mcp/*/package-lock.json`. A conformance fixture in `tests/fixtures/release/operator-owned-cases.json` (path, expected match) is published with the manifest schema so rein-app's matcher is tested against the same cases.

### Impact
- Unlocks: rein-app E-5 with no guessed syntax. Risk if wrong: none beyond the subset's size; widening it is additive.

### Rollback
None — a specification.

---

## D-154 — `knowledge_architect` stays in `rein` until the palace is reachable through an MCP; `seo-cluster-intents.mjs` stays in `rein` because the task synchronizer imports it

**Date**: 2026-11-08
**Task**: rein-plugins E-3 (group 1, 12 units) and E-6; the removing E-## here (registered when the copy is on rein-plugins' main)
**Decision**:

1. **`knowledge_architect` does not move in group 1.** It writes the palace file and reads the embeddings index directly, and `rein init`'s text-only seed dispatches it. Contract §4 (no plugin touches the Rein home; Rein state only through MCP servers) is not given an exception on its first test: a read exception for one agent becomes the precedent every later plugin cites. It stays in `rein` with the D-152 agents for now. The path to moving it is alternative (c): when `memory-manager-mcp` gains a palace query tool (today it exposes only the signatures store), the agent moves reading through that tool and without its maintenance write, which `memory_curator` (stays in `rein`) already owns. That MCP tool is a `rein` E-## to be planned with the next memory work, not now.
2. **`src/shared/seo-cluster-intents.mjs` stays in `rein`.** `task-synchronizer-mcp` imports it to validate `add_cluster_page` and the topic-seed tools; it is MCP contract, not plugin data, and `tests/suites/seo_cluster_test.sh` stays as the MCP's test. The removing E-## does not remove it. The rein-seo plugin (E-6) may ship a copy of the intent list for its agents' own prompts, marked as a mirror of the `rein` version it was copied from; the MCP refuses any value outside its canonical set, so drift fails closed at the call and no cross-repo test is needed.
3. **Plugin agents must not depend on `rein` source paths.** `seo_manager` and `seo_content_generator` abort unless two `rein` files exist; after the move they get the intent set from the MCP (its tool schema names the canonical set) and their blueprint reference from the consumer project's `.ai/blueprints/`, or they say which is missing. rein-plugins fixes that in E-3/E-6; the `rein` copies are deleted at the tag either way.
4. **Body edits on moved units are rein-plugins' to make** from the moment of the copy, as D-151 implies: names stay invariant; bodies are not required to stay byte-identical, since the `rein` copies are deleted at the tag.
5. **Group 1 as landing**: 12 units — rein-seo (`seo_manager`, `seo_engineer`, `seo_content_generator`, `rein-seo`, `seo_content_checklist`), rein-ux (`ux_reviewer`, `vibe_sentinel`, `chaos_monkey`, `ux_template`), rein-ops (`performance_engineer`, `devops_engineer`, `rein-profile`, `obs_baseline`). Accepted. The removing E-## here covers exactly these and the D-076 allowlist, sync prune and `[SKILL_MOVED]` doctor line of D-151.

### Alternatives considered
1. **Read-only move with a direct-read exception** — rejected (r1): the contract's first exception on its first test.
2. **Move `seo-cluster-intents.mjs` with the plugin and have the MCP import nothing** — rejected: the MCP's validation is the thing that makes the intent set canonical.

### Impact
- Unlocks: rein-plugins E-3 commit with 12 units; the removing E-## here. Risk if wrong: `knowledge_architect` stays an unmoved specialist for one more phase; no user-visible cost.

### Rollback
Ruling 1: a later D-### when the palace MCP tool exists. Ruling 2: none.

---

## D-154 addendum — Group 1 is 13 units; the canonical intent set becomes an enum on the `add_cluster_page` schema

**Date**: 2026-11-08
**Task**: the removing E-## for group 1 (registered on rein-plugins' final-list notice)
**Decision**: Two corrections from the group-1 PR. (1) D-154 r5 says 12 units and names 13 (5 rein-seo, 4 rein-ux, 4 rein-ops); the count is 13, the list stands. (2) `task-synchronizer-mcp`'s `add_cluster_page` schema does not enumerate the intents — the description gives examples and the server rejects bad values at call time. The removing E-## also puts the canonical set from `seo-cluster-intents.mjs` on the tool schema as an `enum` for `intent_type`, generated from the same module so the two cannot drift, with one row extending `seo_cluster_test.sh`. Then the plugin's mirror is documentation and drift is impossible rather than fail-closed.

### Impact
- Unlocks: nothing new; a tightening. Risk if wrong: none.

### Rollback
Drop the enum; call-time rejection remains.

---

## D-148 addendum 4 — E-284.01f's absolute bound is 45 ms by the formula; the merge train is through; task closure waits on the operator's reinstall

**Date**: 2026-11-08
**Task**: E-284.01f (d4d3bdc), the DONE closures listed below, E-411
**Decision**: (1) The re-declaration is accepted as the formula requires: 45 ms = 5 × the 9 ms median of 11 green hosted legs over four named runs (6 7 8 8 9 9 9 10 10 12 20), after a failure on the retry (21 then 31 ms at load1=6). The relative assertion stays beside it. First use of D-148 addendum 3 r3, applied exactly. (2) Main is 8a5600f with PR #33 (the E-409 re-cut) merged; the D-143 r4 order is complete. (3) `update_task_status(DONE)` refuses with `[BUILD_STALE]` because the install mirror is behind main; the Engineer correctly does not override the stamp. The reinstall from main and the MCP restart are the operator's (E-411's step; the gate blocks agent writes under the Rein home). After it the Engineer closes E-398, E-400, E-401, E-405, E-407, E-408, E-409, E-412, E-413, E-414, E-415, E-416, checks `rein doctor` for E-411, and commits the views on a bookkeeping branch. (4) PR #23 is superseded by #33 and is closed by the operator; dependabot PRs #7, #8, #30 are the operator's to merge. (5) Queue after closure: E-410, then E-403.

### Impact
- Unlocks: closure of twelve tasks once the mirror is current. Risk if wrong: none; the stale stamp is doing its job.

### Rollback
None — acceptances and sequencing.

---

## D-155 — The artifact is the installer's own staged tree; `rein install` finishes an unpacked artifact; three contract corrections for rein-app

**Date**: 2026-11-09
**Task**: P-50 (`.ai/blueprints/release-artifact.md`); E-417..E-422; rein-app E-3/E-4/E-5
**Decision**: Writing the P-50 blueprint against the code, not against the contract text, turned up five points D-153 did not settle and two places where the contract was wrong about this repo. All seven are ruled here; `plans/rein-ecosystem-contract.md` §2 is amended to match and both other Architects are told.

1. **Tarball form.** The artifact is what `install-rein.sh --stage <dir>` leaves after its own `_verify_stage`, so the installer stays the one implementation of the layout. Members: `manifest.json` first, then every `files` path in manifest order; regular files only, no directory entries, no links; written by a ustar writer in `src/shared/release-manifest.mjs`, not by the host's `tar` (GNU and BSD disagree on the flags that make an archive deterministic). There is no `VERSION` member: an installer writes `VERSION` from `manifest.version` after everything else, as D-153 r5 already said. The unpacked `manifest.json` stays at the top of the Rein home; it is how `rein install` knows it is finishing an artifact.
2. **`operator_owned` protects from deletion; a shipped path wins.** `mcp/orchestrator-mcp/package-lock.json` is tracked, shipped, and matches `mcp/*/package-lock.json`. It is written. This is what the installer's `P` filters do today, and it is now a case in the shared conformance fixture. Two further statements: an installer writes only inside the `mirrored` directories plus `manifest.json` and `VERSION`, so every other top-level entry is untouched whether the list names it or not (`ci/`, `trash/`); and `shared/toolchain.sh` joins the schema-1 list, because it is generated inside a mirrored directory and the hooks read it.
3. **Contract §2.3 was wrong about `hooks`.** `rein install` writes no `hooks` key into a profile's `settings.json`. The gate's entries are in each project's `.claude/settings.json`, generated by `rein init` and `rein sync` with machine-absolute paths. The app's allow-list for a profile is therefore three keys: `enabledPlugins`, `extraKnownMarketplaces`, `attribution`. It writes no file inside a project. (The only thing this repo writes into a profile is the `autoMode.hard_deny` classifier rule, which stays with `rein install` and the operator.)
4. **Contract §3 was incomplete: unpack plus `rein install` did not equal a clone install.** The toolchain pin, the install stamp, the shell profile lines and the hook-interpreter probe live in `install-rein.sh`, not in `rein install`. They move into `src/shared/install-finalize.sh`, called by both. `rein install` enters artifact mode on its own evidence (`manifest.json` present and its version equal to `VERSION`), checks the installed tree against the manifest before it pins anything, writes a stamp with `source: "artifact"`, and removes `config/rein-workspace.txt`, since a record from an earlier clone install would point at a tree that is no longer installed.
5. **Doctor document, additive to D-153 r3**: a top-level `"schema": 1`; an optional `"subject"` per check so a check that repeats per server, account or role keeps one stable `id`; `○` lines map to `ok`; a multi-line message is one record joined with `\n`; exit 0 or 1 means stdout is a document, anything else means it is not; `--json` with `--repair`, `--env` or `--compliance` is a usage error.
6. **Key custody.** The operator generates the pair; no agent does. The secret is the GitHub environment secret `REIN_RELEASE_KEY` on an environment named `release`; the public key is committed as `docs/contract/release-key.pub`, which is the file rein-app copies at build time. A tag without the secret fails before publishing. Signing uses the `minisign` binary; this repo carries no verifier of its own beyond calling it.
7. **What the signature does not cover**: the npm dependencies `rein install` fetches. The E-305 gate pins are the only check on them. Vendoring `node_modules` into the artifact is left for a ruling of its own, with the app's bundled Node.

Before 1.0.0 the minor is the breaking position for the layout rule. Test rows ordered by the blueprint trace to this entry; a `[BUDGET_REGRESSION] test_lines` is ruled at its measured value when it appears (D-149 r1).

### Why needed
D-153 answered the app's questions from the contract's wording. The code disagreed in three places (r2, r3, r4), and each would have surfaced as a failing layout-equality test or a silently unpinned gate toolchain on the first app install.

### Alternatives considered
1. **A second layout table for the manifest generator** — rejected: two descriptions of one layout drift; the installer's stage already exists and is already verified.
2. **Have the app perform the post-copy steps** — rejected: it would reimplement the toolchain pin, which is gate code (contract §1: the app never contains Rein logic).
3. **An explicit `rein install --artifact` flag** — rejected: a flag can be forgotten or passed on a clone install; the manifest file is evidence, and it sits where every role's gate already refuses writes.
4. **Exclude the tracked lock file from the artifact** — rejected: it changes what a clone install lays out, to tidy a list.
5. **A pure-Node minisign verifier in this repo** — rejected: the verifier that matters is the app's; here the real tool run once in the release job is the stronger check and less code.
6. **A fourth doctor status for `○` lines** — rejected: D-153 fixed three values, and a note has never changed the verdict.

### Constraints driving this decision
- D-132 hard-deny (no agent weakens the gate or its settings); E-286 (the hooks' interpreters are pinned, never resolved through PATH); D-064 §2 (a helper returns data or sets state, never both: the doctor records go to a file); D-088 (one row per behaviour at the cheapest layer).

### Impact
- Unlocks: E-417..E-422; rein-app E-3 (manifest parse and unpack rules), E-4 (three keys, not four), E-5 (layout equality, precedence case). Risk if wrong: r4's removal of the workspace record surprises an operator who develops Rein from a clone and also installs the app on the same machine; the next `bash install-rein.sh` restores it, and `rein doctor` shows which kind of install is live.

### Rollback
Per component in the blueprint's Rollback Plan. The contract text reverts with this entry; nothing has shipped against it.

---

## D-155 addendum — `rein install` removes retired server mirrors in artifact mode; an incomplete unpack is refused; a stamp never contradicts the tree; the tarball carries no extension records

**Date**: 2026-11-09
**Task**: E-420 (scope, before it starts), E-418 (r4); rein-app D-014, E-12..E-17
**Decision**: rein-app adopted D-155 and asked one question; three of its own decisions need a matching guarantee here.

1. **Who removes a retired server's mirror directory: `rein install`, in artifact mode.** The mirror rule stays as D-155 r2 states it, so an installer leaves `mcp/<retired>/node_modules/` alone (it matches `operator_owned`). `purge_retired_mcp_mirrors` and the legacy `gemini/` and `agents/` loop move into `src/shared/install-finalize.sh` and take the live server names as arguments: the installer passes the directory names of `src/mcp`, artifact mode the `mcp/<name>/` prefixes of the manifest's `files`. Existing guard kept (no server with an `index.js` in the set: remove nothing), one added (a symlink is unlinked, never followed). A layout comparison between an artifact install and a clone install is therefore taken after `rein install` on both sides.
2. **Artifact mode is the presence of `manifest.json`; a mismatch is a refusal.** D-155 r4 said the mode needs `manifest.version` equal to `VERSION` and was silent on what a mismatch means, which made it a silent fallback to the clone path with no toolchain pin. Now: present but unreadable, not schema 1, or disagreeing with `VERSION` is `[INSTALL_INCOMPLETE]`, exit 3, nothing done. With `[INSTALL_TREE_MISMATCH]` this closes both windows rein-app described (during the file sync; between the `manifest.json` and `VERSION` renames) without a shared lock.
3. **`rein install` is safe on a restored tree.** In artifact mode the stamp is always rewritten, so a rollback to an older artifact is covered. In any mode, a stamp whose `version` differs from `VERSION`, or that says `artifact` with no `manifest.json` present, is rewritten with `source: "restored"`; doctor prints one `○` line. The clone record is not recreated by anything but `bash install-rein.sh`.
4. **No pax or GNU extension record, directory entry or link is ever written**; a path that would need one is refused at generation. Lifting this is a schema change with a notice to rein-app first.

### Alternatives considered
1. **Put the retired-server removal into the mirror rule** ("a server directory with no shipped file is removed whole") — rejected: it makes `operator_owned` a pattern list with an exception the app's matcher and the shared fixture must both encode; the function already exists here.
2. **Leave retired directories in place under an app install** — rejected: `node_modules` of a removed server is dead code beside the gate, and the two install paths would differ for no reason.
3. **A lock file both the app and `rein install` honour** — rejected for schema 1: a new shared file is a layout item, and both races already end in a refusal.

### Impact
- Unlocks: rein-app's layout-equality test definition; its rollback (D-014). E-420's scope grows by two functions moved and two refusal lines; its task text says "six steps", and the blueprint's §Component 4 is the authority for the two bullets after them. Risk if wrong: none found; each item is fail-closed or a removal the clone install already performs.

### Rollback
None needed — nothing is built yet; revert the blueprint bullets.

---

## D-142 addendum — The incident writer redacts, it does not reject; D-142 r3's parenthetical was wrong and `[INCIDENT_REJECTED]` covers the helper's own refusals only

**Date**: 2026-11-09
**Task**: E-410 (item 6, the cli_test row; item 1, the rejection line)
**Decision**: The Engineer measured `incident-append.mjs` before wiring it: a message holding this user's home path, another user's home path and an email is appended with exit 0 as `~/x [redacted:home_path]/y [email]`. The helper refuses only invalid JSON, a payload that is not an object, and a missing or empty field. D-142 r3 said "the helper already rejects these", and E-410's test row followed it. The ruling's sentence was wrong about the mechanism; the invariant it protects is right and already holds.

1. **The invariant, restated**: no line reaches the incident log with a home path, an email or a token in it. The helper keeps it by redaction (E-379, D-130: an automated writer redacts what it writes), and stays byte-for-byte unchanged, as E-410 says.
2. **No pre-check in the CLI** (the Engineer's option A is declined, with thanks for putting it). A refusal there would have to detect the same three classes. Built on the shared redactor it catches exactly what the redactor catches and adds no protection; built on its own patterns it is a second copy of the policy (D-130, engineering standards: reuse `src/shared/`). What it does add is a lost record: an agent filing during an outage pastes an error line with a path in it, is refused, and the event the log exists for is not written. Redaction keeps the event and removes the path.
3. **`[INCIDENT_REJECTED] <field>: <reason>`** is printed, exit non-zero, for the helper's own refusals: invalid JSON, a non-object payload, a missing or empty field. And for what the subcommand itself refuses before calling the helper: an unknown flag, a path, output or HOME flag.
4. **E-410 item 6, cli_test, reads**: both invocation forms append one sanitised line; a record whose message holds this user's home path, another user's home path, an email and a token is appended with exit 0 and the line shows `~`, `[redacted:home_path]`, `[email]` and `[token]` in their places and none of the raw values; a record with an empty `message` prints `[INCIDENT_REJECTED] message: …` and appends nothing; the subcommand refuses unknown flags. Everything else in E-410 stands.

### Alternatives considered
1. **CLI pre-check on the raw fields (option A)** — rejected in r2.
2. **Make the helper reject** — rejected: it changes the one writer every other caller uses (the skill's operator path, tests) and discards records for a class it can clean.

### Impact
- Unlocks: E-410's subcommand wiring and its test row. Risk if wrong: the redactor misses a form of one of the three classes and it is written; that risk is the same under option A, which would use the same detector.

### Rollback
None — a correction of wording; no behaviour changes.

---

## D-142 addendum 2 — The gate never blocked the helper's plain form; E-410 records that, adds no gate rule, and `rein incident` stays as the form the skill uses

**Date**: 2026-11-09
**Task**: E-410 (items 2, 3 and the acceptance)
**Decision**: The Engineer ran `node ~/.rein/shared/incident-append.mjs '{…}'` through `runAnalysis` on main in a throwaway HOME: PASS for both roles, with `$HOME` spelled either way. `gate-guard.mjs` says so in its header ("Reading ~/.rein (cat, ls, node ~/.rein/shared/x.mjs) stays allowed"), and preflight runs such probes at every session start. D-142's premise, that the gate blocks the helper as `GATE_SELF_DISABLE`, does not hold for that form, and there is no allowlist mechanism for `rein incident` to join: `rein install`, `rein sync` and `rein doctor` pass because they do not name the mirror in a write position, and `rein incident '<json>'` passes today for the same reason.

1. **Option A: record the truth; no new gate rule.** The fixture row `node ~/.rein/shared/incident-append.mjs …` is pinned as PASS for both roles, labelled: the helper is a sanitising single-append writer to one fixed path; running it directly grants nothing `rein incident` does not. Option B (a rule against an interpreter running that file) is declined: it is a path-form rule (D-140 r2, D-142 r2), and it would protect nothing. The Architect checked what the helper takes from its caller: the log path is `homedir()/.rein/incidents.ndjson` with no path variable; the only variables read are the rotation threshold and the disable switch.
2. **`rein incident` is still built**, for what it is: one stable command the skill and an agent can type, with a flag form that needs no `jq` and no resolver function in the command line. D-142 r1's title is corrected by this entry: it is not "the fifth command on an allowlist". `gate-guard.mjs` changes in its header comment only, which is restated to what is true: shell commands that write the mirror without naming it (`bash install-rein.sh`, `rein install`, `rein sync`, `rein doctor`, `rein incident`), and programs inside the mirror that write their own state when run (the hooks, the MCP servers, the helpers). No pattern, no message text and no verdict changes. E-410 item 2's "by the same literal mechanism" and "lists it as the fifth writer" are withdrawn.
3. **Fixture rows, replacing E-410 item 3**: `rein incident '{…}'` PASS both roles; `node ~/.rein/shared/incident-append.mjs '{…}'` PASS both roles with the label above; `rein incident '{}' > ~/.rein/x` BLOCK (`REDIRECT_INTO`); `rein incident --home …` is a `cli_test` row (the CLI refuses it), not a gate row. One more, measured and pinned as it comes out: `rein incident --message "… -> ~/.rein/mcp/x"`. The Architect expects BLOCK, because `REDIRECT_INTO` cannot tell a `>` inside an argument from a redirection without a shell parser; if so the row is labelled an over-block kept on purpose, and the skill tells the agent to write "the install mirror" and never the path after a `>`. Report the verdict in the closing handoff with the fixture shas.
4. **Acceptance, restated**: `rein incident` from an Engineer pane appends one line with the gate on; the fixture rows of r3 hold; the sentence "`node <helper>` from the same pane is still blocked" is removed. Tier 3 stays: fixtures pinned by sha are gate surface, and `security_engineer` confirms that no rule changed.
5. **What blocked the skill on 2026-11-01 is not established.** The plain form passes, so it was something else in the composed command. The Architect's guess, unverified: the message described where `.mcp.json` pointed and put the mirror path after a `>`, which is the case r3's last row pins. If the Engineer still has the blocked command, quote it in the handoff; if not, the row is the record.

### Alternatives considered
1. **Option B, block the helper by path** — rejected in r1.
2. **Drop `rein incident` now that the helper passes** — rejected: the skill's composed command (resolver function plus `jq` substitution) is what failed in practice, whatever the exact trigger; a plain command with flags removes both moving parts, and most of it is built.
3. **Teach the gate to exempt a `>` inside a quoted argument of `rein incident`** — rejected: that is a shell tokenizer inside a tamper-resistance rule, bought to save an agent from rewording one sentence.

### Impact
- Unlocks: E-410's last fixture row and its closing. Risk if wrong: none added; no verdict changes.

### Rollback
None — corrections and a pinned measurement.

---

## D-156 — The release key is accepted as committed and is published on `main`; the artifact arc runs E-417, E-418, E-420, E-421, E-422, E-419; the first signed release is v0.5.0 and the operator creates its tag; `rein ci run` gains a cargo step and a run with no test step is ERROR

**Date**: 2026-11-10
**Task**: rein-app Architect request 2026-11-10 (rein-app D-014 addendum 2026-11-10, D-015 r7, D-017, D-018) → E-423, E-424, E-425; amends E-419
**Decision**: Publish the operator's public key on `main` unchanged, build the release-artifact arc in the order that unblocks rein-app soonest, release v0.5.0 as the first signed artifact with the tag created by the operator, and make `rein ci run` test a Cargo project and refuse to call an untested commit PASS.

### Why needed
rein-app's first tag waits on three things in this repository. Its release workflow fetches `docs/contract/release-key.pub` from this repository's `main` and fails closed unless the bytes equal its own copy. Its layout-equality test and shared fixtures need E-417, E-418, E-420 and E-422, and a real install needs a published signed artifact (v0.4.0 has no assets). And `rein ci run` in a Rust repository skips every step and still records PASS, so rein-app cannot use it as evidence (its D-015 r7).

### Facts measured for this ruling (2026-11-10)
- The key is committed: `a1c3af0` on local `main` adds `docs/contract/release-key.pub` (113 bytes, ASCII, no CR). Its sha256 is `8e0c6bd7df27c8bfbc74b81b8f3f188fbb5707a9046946cceea1b383289c9166`, equal to the working-tree file, to rein-app's working-tree file and to rein-app's committed blob.
- Local `main` is eight commits ahead of `origin/main`; `origin/main` does not carry the file. This repository has no `.gitattributes`.
- `rein ci run` (`_ci_run` in `src/bin/rein`) starts with status PASS and changes it only when a step that ran fails. With no `package.json`, `install-rein.sh`, `tests/run.sh` or `tests/suites/node_unit_test.sh`, every step prints `skip`, `secrets` passes and the row is PASS.

### Rulings
1. **The key commit is accepted as made.** `a1c3af0` satisfies the "commit it as `docs/contract/release-key.pub`" clause of E-419 Part B; E-419 no longer waits on the operator for the key and does not commit it again. E-423 gets the commit onto the remote `main` by the route `main` takes today, after the local CI run the pre-push gate asks for (`a1c3af0` and `cea7cf9` touch paths outside `.ai/`). Any merge method keeps the blob; the acceptance is the blob's sha256 on `origin/main`, not the commit id.
2. **The file is marked `-text`.** E-423 adds `.gitattributes` with the one line `docs/contract/release-key.pub -text`, as rein-app did, so no checkout on any host rewrites its line ending. The blob does not change. One row asserts the committed file has no CR byte and ends with one LF.
3. **No agent touches the secret key.** Unchanged from D-155 r6. The secret reaches the workflow only as the environment secret `REIN_RELEASE_KEY` on the GitHub environment `release`, which the operator creates.
0. **Task numbers.** E-423 publishes the key, E-424 is the v0.5.0 release, E-425 is the cargo step. In E-424's registered text, "if E-424 has merged" is a slip for "if E-425 has merged".
4. **Order of the arc: E-417 → E-418 → E-420 → E-421 → E-422 → E-419 → E-424.** E-425 is independent of the arc: after E-423, between arc tasks, merged before E-424. It runs ahead of every other OPEN task once the closures in flight on 2026-11-10 are merged. E-420 goes before E-419 because rein-app's E-9 waits on E-417, E-418 and E-420 and nothing waits on signing until a tag exists. E-421 goes before E-422 because E-422 records a doctor document. Each task merges to `main` on its own pull request. The Engineer's handoff after E-420 merges and again after E-422 merges names the merge commit, and the Architect passes it to `rein-app · Architect`.
5. **The first signed release is v0.5.0 (E-424).** New commands and a new install path make it a minor version; the blueprint's manifest example already says `0.5.0`. v0.4.0 gets no assets after the fact: its tag predates the tooling, and a tarball built from another commit under that name would be false.
6. **The operator creates the `v0.5.0` tag; the Engineer does not.** The Engineer prepares and merges the version bump and the CHANGELOG, then stops and names the commit to tag. The signature is made by the workflow in the `release` environment with the operator's secret, so the tag is the act that signs. This matches the outstanding operator input "restrict who may push `v*` tags" and rein-app D-018 r6. After the workflow publishes, the Engineer downloads the three assets and verifies them with the committed public key.
7. **A run in which no test step ran is ERROR, not PASS.** When `suite`, `unit` and `cargo` all end as `skip`, `rein ci run` prints `[CI_NO_TESTS] no test step ran for <sha7> — nothing certifies this commit`, records status ERROR and exits 2. A skip chosen by flag counts the same: `--unit-only` in a repository without the unit suite certifies nothing.
8. **`cargo` step.** When the worktree root has a `Cargo.toml`, a `cargo` step runs after `unit`: `cargo test --workspace`, with `--locked` when `Cargo.lock` is tracked. FAIL sets the run to FAIL. `Cargo.toml` present and no `cargo` on the curated PATH is ERROR, exit 2, like any step that cannot start. `--suite-only` and `--unit-only` skip it. The `toolchain` line gains `cargo --version` and `rustc --version` when the step applies.
9. **Cargo's environment keeps the isolation and the caches.** `CARGO_HOME` is `~/.rein/ci/cache/cargo` (a registry cache with no credentials file, so a test cannot publish with the operator's token). `CARGO_TARGET_DIR` is `~/.rein/ci/cache/cargo-target/<basename of the repository root>`, so dependencies are not rebuilt for every commit. `RUSTUP_HOME` is the invoking environment's value, or the operator's `~/.rustup` when that directory exists and the variable is unset; it is the one path outside the throwaway HOME the step reads, because the toolchains live there. All three names join the `[CI_ENV_RESERVED]` list.
10. **No `ci_runs` migration.** The row's status carries a cargo failure. The `[ci] result` log line gains `cargo=PASS|FAIL|SKIPPED`. When the `suite` step did not run and `cargo` did, the row's pass, fail and skip counts are the sums of cargo's `test result:` lines, read by `ci-summary.mjs` as runner `cargo`; when both ran, the counts stay the suite's and cargo's totals appear in its step line. If `rein ci status --short` cannot show a cargo result without a column, the Engineer reports it and the Architect rules.
11. **Out of scope:** `cargo fmt`, `cargo clippy`, a Rust install step in the hosted wrappers `rein ci hosted` renders, and any other language. rein-app keeps its own hosted matrix.

### Alternatives considered
1. **Ruling 1: a pull request for the key alone** — rejected as a requirement: the commit already sits on local `main` between bookkeeping commits that travel the same way, and the byte check is the same either way. The Engineer may use one if the remote refuses.
2. **Ruling 4: E-419 straight after E-418, as the dependency table reads** — rejected: it puts a Tier 3 task with a workflow change ahead of the three tasks another repository is waiting on, and buys nothing until E-424.
3. **Ruling 6: the Engineer creates the tag** — rejected: the tag is now what causes a signature with the operator's key.
4. **Ruling 7: keep PASS and add a doctor warning** — rejected: the DONE gate and the pre-push gate read the row's status, so a warning leaves both open on an untested commit.
5. **Ruling 9: pass the operator's `~/.cargo` through as `CARGO_HOME`** — rejected: it holds `credentials.toml` and is writable by the tests. **A fresh `CARGO_HOME` and target directory per run** — rejected: a full dependency download and build on every run.
6. **Ruling 8: a generic "extra test command" key in a project file** — rejected for now: one more configuration surface for one known case; a third language would reopen it.

### Constraints driving this decision
- rein-app's gate fails closed on a missing or different key, so the file must reach `main` byte for byte.
- No agent reads, copies or signs with the secret key (D-155 r6, rein-app D-014).
- "Unknown is not green" (D-060): a record that says PASS must mean a test ran.
- D-088: rows extend existing rows; no suite named for a task.

### Impact
- Unlocks: rein-app E-6 (key on `main`), E-9 (after E-420), E-17 (after E-422), a real install (after E-424). New: E-423, E-424, E-425.
- Risk if wrong: ruling 7 turns a downstream project that has only a `secrets` step from PASS to ERROR on upgrade; the sole operator's projects all carry `tests/run.sh`, and the message names the cause. Ruling 9's shared target directory can serve a stale artefact if two checkouts share a basename; deleting `~/.rein/ci/cache/cargo-target/` is the fix.

### Rollback
Rulings 1–2: none needed; a public key and an attribute. Rulings 4–6: scheduling. Rulings 7–10: remove the `cargo` step and the `[CI_NO_TESTS]` check from `_ci_run`; rows already written stay valid.

---

## D-155 addendum 2 — E-420: rows that assert where the profile-line helper's source lives follow it to `install-finalize.sh`; "pass unedited" protects behaviour

**Date**: 2026-11-10
**Task**: E-420 (Engineer question 2026-11-10; D-155 r4, .ai/blueprints/release-artifact.md §Component 4)
**Decision**: The five T-ALT-S03 rows in `tests/suites/rein_start_test.sh` are retargeted from `install-rein.sh` to `src/shared/install-finalize.sh`; no other existing row is edited.

### Why needed
E-420's acceptance says "the existing installer rows pass unedited". T-ALT-S03 greps `install-rein.sh` for the `ensure_env_line()` definition and its three `CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN` calls (`.zprofile`, `.zshrc`, `.bashrc`). §Component 4 moves exactly that code into `install-finalize.sh`, so the two statements cannot both hold.

### Rulings
1. **"Pass unedited" means behaviour**: output, exit codes and files written by the installer. A row that asserts which file holds a piece of source follows the source when a ruling moves it.
2. **The five T-ALT-S03 rows change in their file variable and section label only**, with a comment naming E-420. No copy of `ensure_env_line` stays in `install-rein.sh`.
3. **Two assertions are added to T-ALT-S03** (it is extended; no new suite, D-088): `install-rein.sh` sources `install-finalize.sh` from the clone, and `install-rein.sh` does not contain `ensure_env_line()`. They pin one implementation, which is what the old rows pinned by location.
4. **T-ALT-S04 and every behavioural installer row stay unedited and must pass.** This ruling covers these five rows; another row that needs an edit comes back to the Architect.
5. **`purge_retired_mcp_mirrors` stays in `install-rein.sh` as a thin wrapper** that applies the src guard and calls the finalize function (rows E-273.06c–e extract it by that name). A call is not a second implementation. `_rein_remove_workspace_export` and the `REIN_WORKSPACE` prompt stay in `install-rein.sh`: they are clone-only.

### Alternatives considered
1. **Keep a copy of the helper in `install-rein.sh` so the rows pass** — rejected: two implementations of one policy (engineering standards), and artifact mode would run the other one.
2. **Leave the profile lines out of `install-finalize.sh`** — rejected: an artifact install would then write no PATH or alternate-screen line, which §Component 4 step 6 requires.
3. **Retarget the rows (chosen)** — they keep asserting the same text in the file that now owns it.

### Constraints driving this decision
- One implementation of the post-copy steps, shared by the clone path and artifact mode (D-155 r4).
- D-088: extend rows, no suite named for a task.

### Impact
- Unlocks: E-420. The Engineer lists the retargeted rows in the closing handoff as a divergence from the task text.
- Risk if wrong: none to behaviour; the rows assert text, and T-ALT-S04 plus the installer rows still assert what the code does.

### Rollback
Inline `install-finalize.sh` back into `install-rein.sh` and point the five rows back; the two added assertions go with it.

---

## D-155 addendum 3 — `rein release manifest` refuses paths that collide on a case-insensitive volume, and non-ASCII paths

**Date**: 2026-11-10
**Task**: E-422 (carries the change); E-418 (its refusal list, §Component 2); raised by rein-app's Engineer through the `rein` Engineer
**Decision**: Yes. A release whose tree holds `shared/b.mjs` beside `shared/B.mjs` unpacks to one file on a default macOS volume (case-insensitive APFS), and the install then fails the tree check with `[INSTALL_TREE_MISMATCH]` naming a file the operator cannot fix. The failure belongs at generation, where the person who can rename the file sees it. PR #36's macOS leg failed for this reason on a test fixture (fixed in dba0a15); the tracked tree has no such pair and no non-ASCII path today (measured: `git ls-files src hooks`, 0 and 0), so the rule refuses nothing that ships.

### Rulings
1. **Case collision is refused at generation.** Two paths that differ in bytes and are equal after lowering `A`–`Z` are refused, exit 3, one line naming both: `[RELEASE_CASE_COLLISION] <path> and <path>`.
2. **Directory prefixes count.** The comparison runs over every path and every directory prefix of it, so `shared/Lib` (a file) beside `shared/lib/x.mjs`, and `shared/Lib/a.mjs` beside `shared/lib/b.mjs`, are refused too. On a case-insensitive volume the first is a file where a directory must be and the second merges two directories.
3. **Paths are printable ASCII (0x20–0x7E).** A path with any other byte is refused, exit 3, naming the path, with the existing refused-path line. This is what makes r1 a complete rule: APFS also treats Unicode-normalised forms as one name and folds case by Unicode tables, and a generator in Node and a reader in Rust would each need the same tables to agree. With ASCII only, the fold is 26 letters and both sides implement it identically. Control characters and backslash were already refused; this widens that line.
4. **`rein release verify` applies r1–r3 only if it already re-applies the generation path refusals to a tarball's members**; then the check joins them through the same function. If it does not, nothing is added to it here.
5. **No schema change.** The manifest's shape is unchanged; schema 1 manifests already produced stay valid. rein-app's reader may reject the same paths and need not: a manifest from this generator never contains them.
6. **It ships in E-422, not E-418.** PR #36 is in review with E-420 and E-421 stacked on it; a new commit there restacks two branches for a refusal no release needs before E-424. E-422 already writes `docs/app-contract.md`, which must state r1–r3 beside the other path rules, and extends the unit rows. Rows (extending the existing refusal rows, no new suite, D-088): a file pair; a file against a directory prefix; two directories differing in case; a non-ASCII path; and one PASS row for two paths that differ in case in different directories (`bin/A` and `hooks/a`). The fixtures for these rows are built in memory or under names that do not collide on the host (the dba0a15 lesson), so the rows run on the macOS leg.
7. **Not ruled here**: Windows-reserved names (`CON`, `NUL`, a trailing dot or space, `:`), which come with Windows support for the install side. Two more, reported by rein-app's Architect the same day and left open on purpose: (a) a case-only rename between two releases (`shared/locate.sh` then `shared/Locate.sh`) passes, because the generator sees one release; rein-app fixes its own sync for it (rein-app D-021, E-27), and this repository avoids such renames by convention until a generator check against the previous manifest is worth building; (b) NTFS 8.3 short names (`LONGFI~1.SH`) alias long names; a Rein home on NTFS is not an install target, so it waits with the Windows names.
8. **A shipped path that is a case variant of an operator-owned pattern is refused** (added 2026-11-10, from rein-app's Architect, their D-023). r1 compares shipped paths with each other; on a case-insensitive home a release shipping `shared/Toolchain.sh` writes over the install-generated `shared/toolchain.sh`, and a later release that drops it prunes it. `rein release manifest` compares each shipped path with each `layout.operator_owned` pattern after lowering `A`–`Z` in both, and refuses, exit 3, a path that matches lowered and does not match exactly: `[RELEASE_CASE_COLLISION] <path> and <pattern>`. An exact match is unchanged: the tracked `mcp/*/package-lock.json` still ships, the three install-generated names are refused as before. The comparison runs over the whole pattern list, so a pattern added later is covered without a second edit. Rows, extending the r6 rows: `shared/Toolchain.sh` refused; `mcp/x/Package-Lock.json` refused; `mcp/x/package-lock.json` passes. `docs/app-contract.md` states it beside r1–r3. `install-rein.sh` is not changed: the checkout's stage passes through the generator in the manifest pin row on every CI run, so the tracked tree is checked there. The live-side half of rein-app's rule (a live case variant of an owned pattern is treated as owned) is the installer's and stays rein-app's.
9. **Operator-owned matching stays case-sensitive; no ASCII fold on the live side** (added 2026-11-10; rein-app withdrew its fold, their D-025, and asked). Every name the patterns protect is written by a tool under its exact name: the installer writes `shared/toolchain.sh` and the two `config/` files, npm writes `node_modules` and `package-lock.json`, Rein writes the top-level files. A case variant exists only if someone creates it by hand inside a mirrored directory, where an unshipped file is removed by rule 2 of the installer rule. On a case-insensitive home, `shared/Toolchain.sh` is the same file as `shared/toolchain.sh`; removing it loses nothing, because `rein install` regenerates it. A fold would buy that case and cost a second matching rule in two repositories and a table that says one thing per volume type. r8 keeps a release from shipping such a variant, which is the direction that could destroy data.
10. **Two rows of `operator-owned-cases.json` contradict rule 1 of the installer rule and are corrected in E-422.** Rule 1 (release-artifact.md §Data Model): an installer writes and deletes only inside the `mirrored` directories; every other top-level entry is left alone, listed or not. The fixture at 3f68eff has `runner.json` and `insights.md`, both top-level and unshipped, as `deleted`, and its description ends "anything else is deleted". Read literally, an installer removes `ci/`, `trash/` and any top-level file a later version adds. Corrections: (a) both rows become `kept`, labelled "outside the mirrored directories: left alone, matched or not"; (b) the two pattern facts they carried move to `glob_cases`: pattern `run/` against `runner.json`, no match; pattern `INSIGHTS.md` against `insights.md`, no match; (c) one row is added inside a mirrored directory: `shared/Toolchain.sh`, unshipped, `deleted`, "matching is case-sensitive" (r9); (d) the description's last clause reads "an unshipped path inside a mirrored directory that matches no pattern is deleted; a path outside the mirrored directories is never written or deleted, except `manifest.json` and `VERSION`"; (e) one more row: `ci/x.json`, unshipped, `kept`, "an unlisted top-level directory". rein-app is told before E-422 merges, since its matcher was tested against the old rows.

### Alternatives considered
1. **Leave it to the tree check at install** — rejected: it fails on the operator's machine, late, with a message about a file that was never the problem.
2. **Unicode case folding and NFC normalisation instead of ASCII only** — rejected: two implementations of Unicode tables in two repositories for file names this tree has never had.
3. **Lowercase-only paths** — rejected: it refuses names that ship today (`VERSION`-style and mixed-case files under `claude/` and `templates/`) to prevent a collision that a comparison detects.
4. **Fold into E-418** — rejected in r6.

### Impact
- Unlocks: nothing blocked; closes a macOS install failure before the first signed release. Risk if wrong: a future file with a non-ASCII name is refused at generation with its name printed; lifting r3 is additive.

### Rollback
Remove the two checks and their rows; no artifact or manifest changes.

---

## D-153 addendum 2 — accounts.json is a closed shape with one writer; r4's "everything else is opaque and preserved" is withdrawn

**Date**: 2026-11-10
**Task**: E-422 (`docs/accounts.md`, `accounts.schema.json`); corrects D-153 r4; D-095, E-314
**Decision**: The Engineer found D-153 r4 and `src/shared/accounts.py` in disagreement, and the code is right. r4 said every field other than `accounts.<name>.config_dir` is "opaque and preserved byte-for-byte by anything that rewrites the file". `accounts.py` (D-095, E-314, security-reviewed) refuses the whole registry, `UNPARSABLE` exit 3, on any top-level key besides `accounts` and any row key besides `config_dir` and `added`, and `add`/`remove` write only those two. r4's sentence assumed a second writer; there is none and there must not be one. The registry names directories that hold a gate configuration, and "refused whole, never half-read" is the property the review approved.

### Rulings
1. **The shape is closed**: `{"accounts": {"<name>": {"config_dir": "<absolute path>", "added": "YYYY-MM-DD"}}}`. `added` is optional on read (the code accepts a row without it) and always written. No other key at either level. `default` is never a row. A missing file is an empty registry.
2. **`accounts.py` is the only writer.** An app, or any other tool, never writes `accounts.json`; it adds and removes accounts through `rein account add` and `rein account remove`. A file with an extra key is refused by `rein account`, `rein pane`, `rein start` and `rein doctor` for every account, and the documents say so in those words.
3. **What a reader may rely on is unchanged from r4**: `accounts.<name>.config_dir`. `added` is documented and not guaranteed to be present.
4. **A reader ignores a row key it does not know.** This repository may add a row field later; that is a change to `accounts.schema.json` announced to rein-app first, and a reader that already ignores unknown keys does not break on it. The asymmetry is deliberate: strict where the file selects a gate configuration, tolerant where it is only displayed.
5. **`accounts.schema.json`**: `additionalProperties: false` at the root and on a row; `required: ["config_dir"]` on a row; `added` with the date pattern; the name pattern on the property names as `accounts.py` checks it. The pin row stays as §Component 6 has it (a registry written by `accounts.py add` validates), extended with one refusal case: a row with an unknown key fails the schema and is refused by `accounts.py load`.
6. **No code change** to `accounts.py`. Option B (accept and preserve unknown keys) is declined.
7. **rein-app is told**: r4's "opaque and preserved" clause is withdrawn; its reading of `config_dir` stays correct; it must not write the file.

### Alternatives considered
1. **Option B, make `accounts.py` accept and preserve unknown keys** — rejected: it loosens a reviewed parser in a security-relevant file to serve a field nobody has, and "preserve what you do not understand" in a file that picks a config directory is how a planted key survives a rewrite.
2. **A reserved extension key (`x-*`) for apps** — rejected: same loosening, smaller; an app that needs per-account state keeps it in its own file.

### Impact
- Unlocks: `docs/accounts.md` and the schema in E-422 with one statement. Risk if wrong: rein-app later wants a field in the registry; that is a request to this repository and a schema change, which r4 covers.

### Rollback
Reinstate r4's clause and build option B as its own Tier 3 task with security review.

---

## D-157 — The test_lines budget rises to the measured value of the E-422 tree (expected 43602) for the release-artifact arc; fixture data is not compacted further to fit

**Date**: 2026-11-10
**Task**: E-422 (3b52957, before its merge of main and its PR); covers the rows of E-417, E-418, E-420, E-421
**Decision**: `rein ci run` on 3b52957 passes every test (7180/0/25) and fails `[BUDGET_REGRESSION] test_lines`: recorded 42725 (D-149), measured 44038, limit 43579. After the Engineer reformatted `doctor-sample.json` to one check per line (511 → 75 lines) the measure is 43602, 23 over. D-155 said in advance that this regression is "ruled at its measured value when it appears".

Composition, measured by the Architect (`git diff --numstat 1517921 HEAD -- tests`, net +879): the shared fixtures another repository tests against, 174 lines (`doctor-sample`, `operator-owned-cases`, `layout-v1`, `profile-settings-cases`, `cli-surface`); two test libraries, 103 (`json-schema-lite.mjs`, which E-422 requires so the schemas are pinned without a dependency, and `release-unpack.mjs`); generator and reader rows at the unit layer, 217 (`release-manifest.test.mjs`, D-153 r2, D-155 r1–r2 and addendum 3); artifact-install rows at the suite layer, 132 (`mirror_hygiene_test.sh`, D-155 r4 and addendum r1–r3); doctor JSON, accounts and guard rows, about 100 (D-153 r3–r4, addendum 2); the remainder small extensions of existing rows from D-143 and D-155 addendum 2.

### Rulings
1. **Budget**: `rein ci budget set --ruling D-157 test_lines=<measured>` on the E-422 branch after main is merged in, with the value that run measures. 43602 is expected; if the merged tree measures differently the measured value is used and named in the handoff. No headroom (D-132 addendum 6 r1, D-149 r1): the 2 % tolerance is the headroom.
2. **Nothing for E-425 or E-419 in advance.** Each is measured when it lands; inside the tolerance it passes, outside it comes back with its own composition.
3. **No further compaction of fixture JSON.** Reformatting data until the count fits changes the number and nothing else, which is D-149 alternative 3 in another form. `doctor-sample.json` stays at one check per line because that is a sound format for a list of records (one record per line reads and diffs well) and it stays schema-valid; it is accepted as formatting, and is the last such change made for the budget.
4. **The D-149 r3 review, at the depth it was done.** D-149 r3 asked for a review for one behaviour pinned at two layers before the next raise when the growth is not gate hardening; 277 of these lines are fixtures and libraries. The Architect compared the added files by layer and subject, not row by row: the generator and reader sit at the unit layer only, the artifact install at the suite layer only, the doctor document at the unit layer only, and the fixtures are data that rows read, each pinned once. No duplicate was found at that depth. A row-by-row census of the release rows is not ordered now; it is the first step if E-419 or E-425 crosses the tolerance.
5. **Fixtures count as test lines** (D-132 addendum 6) — unchanged. Published contract fixtures are still lines someone maintains.
6. **Not a precedent for growth without a ruling** (D-149 r4 restated).

### Alternatives considered
1. **Compact `layout-v1.json` and others to get under by 25 lines (the Engineer's option 2, which the Engineer also advised against)** — rejected in r3.
2. **A figure with room for E-425 and E-419** — rejected (r2; D-149 alternative 2).
3. **Exclude `tests/fixtures/release/` from the census** — rejected: it reopens D-132 addendum 6 for the files most likely to grow unwatched.

### Impact
- Unlocks: E-422's merge of main, push and PR. Risk if wrong: none beyond the number; the budget has now risen three times in a month (+1311, +925, +877), each by ruled rows, and r4 names the next step.

### Rollback
`rein ci budget set --ruling D-157 test_lines=42725` restores the previous value.

---

## D-156 addendum — `rein ci status` labels the counts by the runner they came from; no column

**Date**: 2026-11-11 (ruled 2026-11-10 by message, built in E-425 as 89dbccc before this entry could be written on a branch that held the day's rulings)
**Task**: E-425; answers the question D-156 r10 left open
**Decision**: The cargo step ran on rein-app at 10faf3b (cargo 1.99.1, 132/0/0 over 16 binaries, equal to the raw sum of the `test result:` lines), and `rein ci status --short` printed the counts as `suite 132/0/0` in a repository with no suite step.

1. **Cargo only** (suite did not run, cargo did): `PASS <sha7> … (cargo 132/0/0, unit SKIPPED, leaked 0)`. `suite` is not printed for a step that did not run.
2. **Suite and cargo both ran**: the counts stay the suite's; one field is added after `unit`: `cargo PASS` or `cargo FAIL`.
3. **No cargo step, or cargo skipped with a suite present**: the line is byte-identical to before E-425. Existing status rows pass unedited.
4. **One source for the label**: the row's own log, its `[ci] result` line's `suite=` and `cargo=` fields (the Engineer's choice, `cargoView(row)`).
5. **Unreadable source** (log pruned, row older than E-425): the label is `suite`. Right for every row before E-425; wrong for a later cargo-only row whose log is gone. `docs/ci.md` says so in one sentence.
6. The long form follows the same labels (`cargo:`). `rein ci log` is unchanged. No `ci_runs` column, no migration.

### Rollback
Remove `cargoView` and its rows; the line returns to `suite N/N/N` for every row.

---

## D-153 addendum 3 — rein-app's manifest size limits are accepted, with a notice duty at half of any limit; a multi-segment owned pattern extends the generator's case rule in the same change

**Date**: 2026-11-11 (agreed by message 2026-11-10)
**Task**: none to build; rein-app D-026, D-027
**Decision**:
1. **Limits rein-app's verifier enforces on a manifest**: 128 `layout.mirrored` names, 256 `layout.operator_owned` patterns, 100000 `files`, 1024 bytes per path or pattern, 64 path segments. The generator at 3f68eff emits 10, 14, 252, 55 bytes and depth 4 (rein-app's measurement of a real manifest). A path can never exceed 255 bytes: ustar's 100+155 split is already a generation refusal.
2. **Notice duty**: a release whose manifest passes about half of any limit is announced to rein-app before it is tagged, because exceeding a limit needs a rein-app release first. The generator does not enforce the limits.
3. **A case-variant directory prefix cannot occur under schema 1**: `mirrored` and `operator_owned` are constants, all lowercase, every owned pattern under a mirrored directory has one leading literal segment, and a top-level entry that is not exactly a mirrored name is refused. If an owned pattern with two or more leading literal segments is ever added, the generator's case rule (D-155 addendum 3 r8) is extended to directory prefixes of that literal lead in the same change, and rein-app is told first.
4. **r8 is applied per pattern** (confirmed): a path one pattern matches only after folding is refused whatever another pattern does.

### Rollback
None — a record of limits another repository enforces.

---

## D-158 — `rein install` never changes a shipped file: a server with a shipped lock is installed with `npm ci`; `rein doctor --scope install` is the verdict an installer reads, from any directory

**Date**: 2026-11-11
**Task**: E-426, E-427 (both before E-424); found by rein-app's layout-equality test against 3f68eff (rein-app D-028)
**Decision**: rein-app installed a real artifact through its production path. The artifact verified and the trees matched, and every install still ended in failure, for three reasons that are all this repository's.

**Finding 1.** `rein install` runs `npm install` in each server directory. In `mcp/orchestrator-mcp`, the one server with a tracked lock, npm rewrote the shipped `package-lock.json` (40170 → 40196 bytes). The tree check of D-155 r4 then reports `[INSTALL_TREE_MISMATCH]` on every later `rein install` and in `rein doctor`'s install line. A clone install gets the same rewrite and has no manifest to notice it. The E-420 rows did not catch it because none ran the tree check a second time after the dependency step.

**Findings 2 and 3.** `rein doctor` in a clean home fails on host checks (no `~/.claude`, no `gh copilot`, no Chromium) and on project checks of whatever directory it was started in. An installer cannot tell "the install is broken" from "this machine has no Copilot" without knowing what each check means, and contract §1 says an app holds no Rein logic.

### Rulings
1. **Invariant: no `rein` command writes a path listed in `manifest.files`.** The tree check stays strict; no path is exempted from it, owned pattern or not. A shipped file that differs from the manifest is a broken install by definition, and an exemption for the lock would make the one shipped file that selects dependencies the one file nothing verifies.
2. **A server whose `package-lock.json` is shipped is installed with `npm ci`**, which installs exactly the lock and never writes it. Servers without a shipped lock keep `npm install` as today (their lock is npm's, operator-owned). "Shipped" has one function with two sources: in artifact mode the manifest's `files`; in a clone install the clone's tracked files. Both modes use it, so an artifact install and a clone install of one commit leave the same lock.
3. **`npm ci` runs only when needed.** After a successful `npm ci` the sha256 of the lock is written to `mcp/<server>/node_modules/.rein-lock.sha256` (inside an operator-owned directory; `npm ci` removes it with `node_modules`). `rein install` skips `npm ci` for a server whose marker equals the current lock's sha256. A second `rein install` therefore needs no network and reinstalls nothing, as today.
4. **The Engineer first finds out why npm rewrites the lock** (stale against `package.json`, or npm-version metadata) and reports it. If `npm ci` refuses the tracked lock as out of sync, the lock is regenerated and committed in E-426; a lock that `npm ci` accepts is left as it is.
5. **Failure output is unchanged in kind**: `✗ <server>: npm ci failed`, the install continues, as the `npm install` line does today.
6. **The row that was missing**: in artifact mode, `rein install` twice, then `rein doctor`: both installs exit 0, the second performs no `npm ci`, the install line is `✓`, and the lock's bytes equal the manifest's. It extends the artifact-install rows (no new suite, D-088).
7. **Not chosen for finding 1**: exempting owned paths from the tree check (r1); stopping the lock from shipping (D-155 alternative 4, unchanged).
8. **Every doctor check has a scope: `install`, `host` or `project`.** `install`: it judges only files under the Rein home and what the gate needs in order to run from it (the tree against the manifest, the stamp, `VERSION`, the hook files and their form, the hook toolchain, the gate's dependencies and pins, server dependencies and builds, the Node floor, `rein` on PATH). `host`: it judges the machine outside the Rein home and outside any project (`~/.claude`, `gh`, Copilot, tmux, browsers, accounts). `project`: it reads the current directory or its git toplevel. The mapping lives in ONE table keyed by check `id` (`src/shared/doctor-scopes.json`), not at the 164 call sites; a row fails when a check id emitted by any doctor fixture is missing from the table, and when the table names an id no call site has.
9. **The doctor document gains `scope` on every check record** (`"install" | "host" | "project"`). The document's `schema` stays 1: no release has carried a doctor document yet (v0.5.0 is the first), so there is nothing in the field to break; rein-app is told and its mirrored schema follows. After v0.5.0 a field like this raises `schema`.
10. **`rein doctor --scope install`** (with or without `--json`): runs and reports only the install-scope checks; reads nothing relative to the current directory and needs no project; the document's `status` is computed over those records only; the exit code keeps doctor's existing rule, applied to those records. `--scope` accepts `install` only for now; another value is a usage error, exit 2. Without `--scope`, doctor is unchanged apart from the new field.
11. **What an installer does after install, update or rollback**: `rein install`, then `rein doctor --scope install --json`, from any directory, and it judges by the document's `status`: `fail` is a failed install, `warn` and `ok` are not. It may show a full `rein doctor` to the operator for a project they choose; it never turns host or project checks into an install failure. `docs/app-contract.md` §2 rule 5 and §5 are rewritten to say this.
12. **Order**: E-425 (in review) → E-426 → E-427 → E-419 → E-424. Both new tasks precede the first signed release because rein-app cannot install it cleanly without them.
13. **The stale lock is brought up to date in E-426 after all** (added 2026-11-11, on the Engineer's r4 report; it replaces r4's "a lock that `npm ci` accepts is left as it is"). Measured (npm 11.20.0, node 26.12.1): the tracked `mcp/orchestrator-mcp/package-lock.json` is stale against `package.json` since E-383 (9bb41c1). Its root entry lacks `"license": "Apache-2.0"` and has the sdk as `^1.0.0` where `package.json` says `*`; `npm install` rewrites exactly those lines (40170 → 40196 bytes) and nothing else; `npm ci` accepts the stale lock, exit 0, lock unchanged. So `npm ci` alone fixes the install, and the repository still tracks a lock that the next `npm install` in that directory dirties. E-426 commits npm's output for the root entry (the diff must be those lines only; no resolved version, integrity or package entry changes, or it comes back), and adds one unit row, extending an existing lock or dependency row: for every tracked `src/mcp/*/package-lock.json`, the lock's root entry (`packages[""]`: `dependencies`, `devDependencies`, `license`) equals `package.json`'s. A plain JSON comparison, so it does not depend on the npm version. Not ruled here: `"@modelcontextprotocol/sdk": "*"` in `package.json`; the lock pins what is installed and `npm ci` now enforces it, and the spec is E-383's to revisit.

### Alternatives considered
1. **Exempt operator-owned paths from the tree check** — rejected (r1).
2. **`npm ci` on every `rein install`** — rejected: it removes and refetches `node_modules` each time, so a re-run needs the network and minutes; r3's marker keeps the second run free.
3. **`npm install --no-package-lock`** — rejected: it ignores the lock when choosing versions, which gives up the reason the lock is tracked.
4. **Publish a list of install-check ids for apps to filter on** — rejected: that is Rein logic in the app, and the list changes with every doctor check added.
5. **A `scope` argument at each `_dr` call site** — rejected: 164 edits and a scope that can differ between two sites of one id; a table keyed by id has one row per check and a guard.
6. **Doctor schema 2** — rejected for now (r9): nothing released reads schema 1 yet.

### Constraints driving this decision
- Contract §1: the app contains no Rein logic. D-155 r4: the tree check. D-155 addendum r3: a stamp never contradicts the tree. D-088: extend rows.

### Impact
- Unlocks: rein-app's install path reaching exit 0 (its D-028 test), and E-424. Risk if wrong: `npm ci` is stricter than `npm install` and fails where the lock and `package.json` disagree, which r4 turns into a finding before release instead of a silent rewrite after it.

### Rollback
E-426: restore `npm install` for every server and accept the mismatch by reverting r1 with an exemption ruling. E-427: remove `--scope` and the table; the `scope` field can stay, it is additive.

---

## D-155 addendum 4 — E-419: minisign does not enter the rendered CI workflow; the signing rows run locally and a dispatchable dry-run job in `release.yml` is the hosted proof before a tag

**Date**: 2026-11-11
**Task**: E-419 (its acceptance line "run on the hosted Linux leg" is replaced); E-424 (one precondition added)
**Decision**: The Engineer asked how `minisign` reaches the hosted Linux leg, since `ubuntu-latest` has none and `.github/workflows/ci.yml` is rendered by `rein ci hosted github` under a contract of exactly two run steps (team-collaboration.md §Component 5b). The Engineer recommended an `apt-get install minisign` step emitted by the renderer (option A).

### Rulings
1. **Option A is declined.** The renderer is not this repository's workflow file; it renders the hosted check of every project that uses Rein. A minisign step in it either installs a signing tool in every downstream project's CI or needs a per-project host-tool mechanism, which is a feature nobody has asked for. The two-step contract was held for the same question once already: D-135 addendum 2 refused `brew install tmux` on the macOS legs and let the tmux rows skip, host-named. One answer for both.
2. **Option B is declined** with it: a pinned download in the same rendered step has the same problem and more code.
3. **The rows that need the binary run where it is installed and skip, counted and host-named, elsewhere** (`skip_unless_cmd minisign`, harness rule 1), hosted legs included. The local run is the pre-push gate (D-072), and the Engineer's machine has `minisign`, so the rows guard every push. E-419's acceptance line "run on the hosted Linux leg" is withdrawn.
4. **The hosted proof is a dry-run job in `release.yml`**, hand-written, under the same `ci_gate` entry as the release job. Trigger: `workflow_dispatch` only. Steps: install `minisign` from the Ubuntu archive, bootstrap Rein from the commit, `rein release stage` → `rein release manifest --pubkey tests/fixtures/release/throwaway.pub` → `rein release sign` with `REIN_RELEASE_KEY` set from `tests/fixtures/release/throwaway.key` → `rein release verify --pubkey` the same file → print the tarball's sha256 and `minisign -v`. It publishes nothing and uploads nothing.
5. **Separation of the two jobs, which the security review checks**: the dry-run job is not bound to the `release` environment, references no secret, and has `contents: read` only; the release job runs only for a `v*` tag push (an explicit `if:` on the event and the ref, not only the workflow trigger), so a dispatch can never reach the real key or `gh release create`. The real job installs `minisign` the same way, so the dry run exercises the same binary version the release will use.
6. **E-424 precondition**: after E-419 merges, the Engineer dispatches the dry run on `main` and names the green run in the handoff. E-424 does not start, and the operator is not asked for a tag, before that. A tag whose release job fails for a reason a dry run would have shown is the cost this buys off.
7. **`rein ci hosted --check` and the rendered `ci.yml` are untouched.**
8. **The tag assertion comes before signing** (added 2026-11-11, on the build). §Component 3 listed `sign → verify → assert v<manifest.version> equals the tag`; the Engineer built `manifest → assert → sign → verify`, and `critic_arch` noted the difference. The built order is right and the blueprint is corrected: a tag that disagrees with the manifest never receives a signature from the operator's key. The secret-presence check stays first, before anything is built.
9. **The key stays a `0600` file in a `0700` temp directory, removed in a trap; the stdin form is not adopted** (security_engineer F3, P3, put to the Architect by the Engineer). Passing the key to `minisign -s /dev/stdin` keeps it off the disk and removes the one residue the trap cannot clean, a SIGKILL. Declined for now: the signer runs in the release job on a runner that is destroyed after the job, where a file that outlives a SIGKILL outlives it by seconds; the stdin form has been tried on minisign 0.12 only, while the contract is 0.10 and later and the runner installs the Ubuntu archive's version; and a fallback between two forms is a second code path in the one function that holds the key. It becomes worth it when signing runs on a machine that persists, and is then a blueprint change with the minisign floor raised to the version it is proven on.
10. **A failed apt fetch is waited out once; if it fails again in a separate window, the pinned release binary replaces apt, as the only path** (added 2026-11-11). The first dry run on `main` (run 43043987738, a67bc1d) failed twice in "Install minisign", before any Rein step: the runner could not resolve `archive.ubuntu.com` or `security.ubuntu.com`. That is a named nondeterminism (network, on the host's side), and both attempts were in one window. The Engineer proposed apt first with a fallback to the minisign 0.12 release binary checked against a pinned sha256. Ruled: (a) re-dispatch the dry run at least an hour later, no change; a release job that meets the same outage fails closed before anything is signed or published and is re-run on the same tag. (b) If that later dispatch fails at the same step, the install in BOTH jobs of `release.yml` becomes the pinned binary only: the minisign release archive for Linux from the upstream repository at a fixed version, its sha256 pinned in the workflow and checked before the binary is used, nothing from apt. Under the existing `ci_gate` entry with a DEVOPS addendum, and the `security_engineer` reads that diff. (c) **Never apt with a fallback.** Two install paths mean the binary that signs a release depends on the network's mood that day, the fallback runs so rarely that it is untested when it is needed, and the dry run would prove only whichever path it happened to take. One path, and the dry run proves that one. (d) The E-424 precondition is unchanged: a green dry run on `main`, on the install path the release job will use.
11. **Outcome of r10: case b. The `v0.5.0` tag is deleted and re-created on the fix's merge commit; 0.5.0 stays the version** (added 2026-11-11). The later dispatch (run 43059845541) failed at the same step, so both jobs now install the pinned minisign 0.12 release binary only (branch `e-419b-minisign-pinned`). Separately, the operator pushed `v0.5.0` on 32b4930 before a dry run was green; release run 43055239673 failed at the apt step, before the key was read. Checked by the Architect: the remote tag points at 32b4930, and the release list has no `v0.5.0` entry, draft or published. A tag run replays the workflow of the tagged commit, so that tag can never publish. Ruled: the operator deletes the tag (their admin bypass of the `v*` ruleset, their action alone) and pushes it again on the merge commit of the fix, after r12's dry run. No bump, no CHANGELOG change.
12. **Order**: fix merged to `main` → dry run dispatched on `main` and green → the Engineer names that exact commit and the run id to the operator → the operator deletes the old tag, local and remote, and tags the named commit. If `main` moves after the green run, the dry run is repeated on the new head before a commit is named.
13. **When a version tag may be re-pointed, and when the version is spent.** A `vX.Y.Z` tag may be deleted and re-created only while all three hold: no release object exists for it (draft included), no release asset was uploaded, and no run on it reached the `sign` step. Once a run reaches `sign`, X.Y.Z is spent whether or not anything was published: a signature over a tarball of that version may exist, and a second, different tarball under the same version defeats the `manifest.version` check an installer relies on. The fix is then X.Y.(Z+1) and the old tag stays as it is. The Engineer states the three facts, with the run id, in the handoff that asks for a re-point.
14. **No new mechanism for the early tag.** The release job failed closed with nothing signed, which is the guard r10(a) relied on. The procedure stays: the operator tags the commit the Engineer's handoff names.

### Alternatives considered
0. **Release 0.5.1 and leave `v0.5.0` unpublished** (for r11) — rejected: a bump, a CHANGELOG entry and the 0.5.0 examples and recorded fixtures change, to protect a tag nothing consumed; rein-app reads releases, not tags. It is the required path once r13's conditions fail.
1. **A — renderer emits an apt step on Ubuntu legs** — rejected (r1).
2. **B — pinned binary by sha256 in the rendered step** — rejected (r2).
3. **C as proposed, the release job alone as the hosted proof** — rejected as incomplete: its first hosted execution would be the first real tag, with the operator's key.
4. **A second pull-request workflow that runs the signing rows on every PR** — rejected for now: the local gate already runs them on every push, and a new required check is a branch-protection change for one module. It is the next step if a signing regression ever reaches `main`.

### Impact
- Unlocks: E-419 without a change to the hosted contract. Risk if wrong: a signing regression that only shows on Ubuntu's minisign is found at the dry run before a tag, not on the pull request.

### Rollback
Remove the dry-run job; the rows keep skipping where the binary is absent.

---

## D-159 — The digest is a generated view rebuilt at session start and at handover; every gate block names its rule; a fresh agent runs the acceptance line before a Tier 2 or Tier 3 task closes

**Date**: 2026-11-17
**Task**: E-429, E-430, E-431, E-432; P-51, P-52. Blueprint: `.ai/blueprints/harness-fitness.md`
**Decision**: The operator asked that the digest refresh itself when stale, and for a blueprint covering the improvements the Architect listed after comparing Rein with published harness practice. `.ai/DIGEST.md` stops being written by a model and becomes a deterministic function of tracked files; the gate records which rule blocked; an evaluator with no write tools checks each acceptance clause by observation.

### Why needed
On 2026-11-17 the digest was 26 days old and described a product name and version two renames back, while preflight reads it first. The stop hook's stale banner goes to stderr on exit 0, which the session does not show, and its flag is set only by `run_handover` and only on one machine. Separately, telemetry cannot say which gate rule fired, and the Engineer verifies its own acceptance lines.

### Rulings
1. **The digest is generated, never authored.** `rein digest build` is its only writer. Inputs are tracked files and git only (`state.json`, `DECISIONS.md` headings, `BRIEF.md`, `package.json`, the newest tag), so two clones at the same commit hold the same bytes. No wall clock: the date in the header is the date of the newest input record.
2. **Staleness is a hash, not an age.** The header carries the hash of the inputs; stale means the inputs hash differently now. The "older than 3 days" rule is withdrawn: a quiet week is not staleness, and a busy hour is.
3. **Two triggers: session start and `run_handover`.** Session start guarantees no session reads a stale digest; handover puts the rebuilt file in the same bookkeeping commit as the change. The stop hook's digest code is removed, not repaired.
4. **The curated sections go.** "Known Risks" and "Triad Health" as prose are replaced by computed sections (open tasks by tier and age, FAIL stamps with no later PASS). Prose that mattered belongs in a task, a decision or `SECURITY.md`, where it has an owner. This loses hand-written nuance and is accepted: a nuance nobody refreshed for 26 days was misinformation.
5. **`rein-digest` and `digest_updater` are removed** with the `digest_stale` meta keys. No compatibility shim (sole operator).
6. **A stale digest is a doctor warning, not a CI failure.** A red required check for a bookkeeping view would block merges for a file any session repairs on start.
7. **Every gate block writes its rule id to telemetry; no command text.** The change is attribution only: no verdict changes, the pinned fixture hashes do not move.
8. **The ledger reports, the Architect rules.** `[CONTROL_QUIET]` and `[CONTROL_NOISY]` are advisory. A quiet rule guarding a catastrophic or sovereignty class is kept without argument. Nothing is retired except by a ruled task.
9. **`critic_acceptance` is required for Tier 2 and Tier 3.** A clause is PASS only when observed; UNVERIFIED carries its reason and does not fail the task; a clause nobody could observe is not silently PASS. `task-planner` refuses an acceptance clause that names nothing to run or look at.
10. **Order**: E-429, E-430, then the open security tasks E-393 and E-353, then E-431, then E-432 (same gate file as the security tasks, so after them).
11. **A worktree per Engineer is not built.** One Engineer pane, one operator; designed when a second pane is wanted.

### Alternatives considered
1. **Inject `[DIGEST_STALE]` at session start and let the model run `rein-digest`** — rejected: it still depends on a model choosing to act, spends tokens every time, and produces different text per run, so the tracked file churns.
2. **Fix the stop hook's banner so it is visible** — rejected: it repairs the notice, not the cause; the flag stays per-machine and handover-only.
3. **Keep a hand-curated block between markers inside the generated file** — rejected: it is the part that went stale.
4. **Feed "Recent changes" from `LOG.md`** — rejected: the log is not tracked, so the digest would differ per clone; DONE tasks with their summaries carry the same information.
5. **Extend `critic_tests` to check acceptance** — rejected: it is a rule-matcher on sonnet over the diff (D-110); acceptance is a judgment that needs to run things.
6. **Label each block true or false positive by asking the model** — rejected: the override-within-ten-minutes proxy is free and honest about being a proxy.

### Impact
- Unlocks: E-429..E-432. Changes how the Architect writes acceptance lines from now on (r9).
- Risk if wrong: the computed digest is less readable than a written one; the evaluator adds minutes and tokens to every Tier 2 task. Both are measurable after two weeks and reversible.

### Rollback
Per component, in the blueprint's Rollback Plan: revert E-430 to stop the triggers; drop the evaluator from the dispatch list and the DONE check; the `rule` column is nullable and ignored.

---

## D-160 — An agent waiting on the operator is a tmux pane option, `@rein_waiting`, set and cleared by Rein's hooks and named in the app contract

**Date**: 2026-11-17
**Task**: E-433. Blueprint: `.ai/blueprints/release-artifact.md` §Component 7. Request: rein-app `plans/rein-panels-request.md` item 2 (rein-app D-062), delivered 2026-11-17.
**Decision**: Yes, in the shape rein-app proposed, with two additions. The pane option `@rein_waiting` holds `permission` or `question` while the pane's agent is at a prompt and is unset otherwise; `@rein_waiting_since` holds the time it was set; `@rein_signals` says that the pane's session reports at all.

### Why needed
rein-app shows a status per open project and raises notifications. From outside, an agent at a permission prompt and an agent that finished look the same: a quiet pane. Only a hook inside the session knows, and Rein owns the hooks.

### Rulings
1. **The state is a pane option, not a file and not a command.** It lives in the tmux server the pane lives in, so it survives the app being closed, dies with the pane, and is read with the `list-panes -F` call the app already makes for `@rein_role`. Rein writes no new file.
2. **Values are a closed list**: `permission` (tool approval, sandbox network request) and `question` (`AskUserQuestion`, plan approval, MCP elicitation). A reader treats any non-empty value as waiting; values may be added inside a major version.
3. **`@rein_signals` separates "not waiting" from "not reporting".** It is set at session start and unset at session end. Without it an empty `@rein_waiting` would read as "working" on a session started before the hooks were registered, which is the wrong answer for a notification.
4. **Two bounds are the contract, not exactness**: a prompt on screen for 7 seconds is reported; a report ends at the latest at turn end, prompt submit, or session start or end. Claude Code names no event for a hand-denied or escaped prompt, and the ordering of events across parallel calls and subagents is not documented, so exactness is not promised. The Engineer observes those points in a live session and tightens the clear rule as far as the payloads allow.
5. **The hook never answers a prompt.** It is fail-open, prints nothing on stdout and exits 0 on every path, because a `PermissionRequest` or `PreToolUse` hook with output is a permission decision. The gate hook `pre-tool-use.sh` is not edited (D-056).
6. **Nothing from the payload is stored**: no tool input, no notification text. The option carries a literal from the list.
7. **Not a "finished" signal.** A plain-text question at the end of a turn is a finished turn. rein-app keeps deriving "finished" from quiet without `@rein_waiting`.
8. **Order**: E-433 is built after E-429 merges and before E-430 (operator priority, 2026-11-17). It does not touch the gate file, so it does not wait for E-393 or E-353.
9. **The other items of the request are not ruled here.** Item 1 (a read interface for tasks and handoffs), item 3 and the lifecycle and team items a–f stand as received; c2 (text typed into a running agent by `rein start` on a live session) is a bug report and is ruled next.

### Alternatives considered
1. **A file per project (`.ai/run/waiting.json` or under `~/.rein/run/`)** — rejected: it outlives the pane after a crash, needs a writer protocol for two roles, and the app writes no file in a project and would have to watch one more path.
2. **`rein start --status --json` computing it on demand** — rejected: nothing outside the session can see a prompt; the command could only read the same option, at the cost of a process per poll.
3. **Only the `Notification` event** — rejected: it fires about six seconds after the prompt appears and does not cover `AskUserQuestion`; kept as the backstop.
4. **A three-state option (working, waiting, idle)** — rejected for now: `Stop` does not fire on an interrupt, so "working" would be stale after every Escape. The app already derives quiet from the pane.
5. **Storing the prompt's text for the notification** — rejected: tool input can hold secrets, and a user option is readable by anything on the tmux socket.

### Impact
- Unlocks: E-433; rein-app's reserved status field.
- Risk if wrong: a wait that is not reported (bounded at 7 s by ruling 4), or a report that outlives a denied prompt until the turn ends. Both are visible to the operator in the pane and neither changes what the agent may do.

### Rollback
Remove the settings entries with `rein sync` on a reverted tree. Rein reads none of the options.

---

## D-116 addendum 2 — E-428: files under `tests/fixtures/` are not test files for the PATH_TRAVERSAL exemption

**Date**: 2026-11-17
**Task**: E-428 (PR #49)
**Decision**: The Engineer's divergence is accepted. E-428's text exempted `tests/**`; as built, `isTestFile` excludes `tests/fixtures/`, so a script under it is graded like source.

### Why needed
With the literal `tests/**` glob, three markdown-exec rows (E-363) failed in CI: a script under `tests/fixtures/` is something a test executes, and those rows exist to prove it is still graded.

### Alternatives considered
1. **Keep `tests/**` and change the three rows** — rejected: it would remove the only proof that an executed fixture is reviewed.
2. **Exclude `tests/fixtures/` (chosen)** — a fixture is input to a test, not a test. The inert tables there (`*-cases.json`, `wave1-inputs.json`) stay covered by ruling 2 of D-116, which is a separate predicate; a fixture that needs a traversal literal elsewhere uses the `rein:allow PATH_TRAVERSAL <reason>` marker.

### Impact
- Unlocks: PR #49 as built.
- Risk if wrong: a downstream project that keeps hostile-input samples as loose files under `tests/fixtures/` still gets the block and must add the marker; that is one line with a reason.

### Rollback
Remove the exclusion in `traversal-policy.mjs` and its two boundary rows.

---

## D-161 — `rein start` on a live session sends keys only to an idle pane; that is also how one exited agent is restarted

**Date**: 2026-11-17
**Task**: E-434. Blueprint: `.ai/blueprints/release-artifact.md` §Component 8. Request: rein-app `plans/rein-panels-request.md` items c and c2 (rein-app D-061 addendum 3).
**Decision**: The report is confirmed in the code: the binding loop waits up to 5 s for a shell and then sends `rein pane <role>` and Enter regardless, so a second `rein start` types into running agents. It now sends only to a pane whose shell is in the foreground with no child process, skips a busy pane with one line, and refuses (exit 2) to send into a new pane that never became idle.

### Why needed
The operator saw it on 2026-11-13: reopening a project typed `rein pane engineer` and `rein pane architect` into the two running agents, which then read the text as a prompt. rein-app attaches instead of starting since today, but one case remains on its side and it built no fallback, relying on this fix.

### Alternatives considered
1. **Return early when the session already exists** — rejected: it removes the one useful thing a re-run does, restarting an agent that has exited, and the re-pinning of the pane options.
2. **Test `pane_current_command` against the shell pattern only** — rejected: `rein pane` is a bash script, so a pane where it is still starting reads as `bash`, and that window of a few seconds is exactly the case rein-app has left.
3. **End the pane when its agent exits (request item b)** — not ruled here: it changes what the operator sees after an agent exits and needs its own decision.
4. **Idle = the pane's shell has no child (chosen)** — true for a prompt, false for a running agent and for one still starting.

### Impact
- Unlocks: E-434. Answers item c: `rein start` on a live session is the supported way to restart one exited agent.
- Risk if wrong: a pane with a background job left by the operator counts as busy and is skipped; the line names the pane and the operator runs `rein pane <role>` there.

### Rollback
Revert E-434; the loop sends unconditionally again.

---

## D-160 addendum 1 — E-433: the installer records `tmux` in the hook toolchain; the waiting-signal helper reads it from there

**Date**: 2026-11-17
**Task**: E-433
**Decision**: Option (a) of the Engineer's report. The hooks' pinned PATH is the recorded `node` and `python3` directories plus four system directories, and on this machine `tmux` is under the Linuxbrew prefix, so no hook can find it by name and the signal of D-160 would never fire. The installer records `REIN_TC_TMUX` in `~/.rein/shared/toolchain.sh` with the writer, the resolution rule and the trust of the `node` record; the helper parses it, never sources it, and falls back to the pinned PATH.

### Why needed
Component 7 assumed `tmux` was reachable from a hook. It is not on any machine where tmux comes from Homebrew or Linuxbrew, which includes the operator's.

### Alternatives considered
1. **Add the Linuxbrew prefix to the fixed fallback list** — rejected: rule 7b forbids extending that list for one host, and a directory a package manager writes is not a system directory.
2. **Derive the binary from `$TMUX` (the server's pid)** — rejected: `$TMUX` reaches the hook through the project's settings `env`, so it could name any binary (T-HOOKENV-001).
3. **Record it at install (chosen)** — the operator's own install run is the one moment Rein trusts a PATH lookup, and it already does so for `node` and `python3`.

### Rulings
1. `tmux` stays optional: nothing recorded means the helper does nothing; an install never fails for it.
2. The recorded value is used only if it is an absolute path to an executable regular file.
3. Doctor names `tmux` on the toolchain line: `warn` when the record points at a missing file, or when the operator's PATH has `tmux` and the record does not; the fix is the one the `node` line gives. An app that installs tmux after Rein sees that warning and runs the fix.
4. The security_engineer pass already required for E-433 covers the installer and record change.
5. E-433 acceptance gains one clause: a row runs the helper under the pinned PATH with `tmux` only at a recorded path outside it, and the stub at that path receives the call; the same row with the record pointing at a non-executable file makes no call and exits 0.

### Impact
- Unlocks: E-433 on the operator's machine. `shared/toolchain.sh` is already operator-owned in the layout, so the manifest and the layout version do not change.
- Risk if wrong: a `brew upgrade` moves the recorded path and the signal goes quiet until the next install; ruling 3 makes that visible.

### Rollback
Remove the record line and the helper's lookup; the helper finds `tmux` only where the pinned PATH has it.

---

## D-160 addendum 2 — E-433 security review: the pane and the tmux socket come from the launch record, never from the hook's environment; the per-pane id file is ratified as private state

**Date**: 2026-11-17
**Task**: E-433 (security review d71bc61, SEC_CLEARED Tier 2; findings P2-1 and P3-6)
**Decision**: (1) P2-1 is closed, not accepted: `rein pane <role>` stores `$TMUX` and `$TMUX_PANE` in the session's launch record, and the hook addresses tmux as `tmux -S <recorded socket> -t <recorded pane>`. The hook reads neither variable from its own environment. (2) P3-6 is ratified: `~/.rein/run/waiting/<pane digits>` stays.

### Why needed
The review found that the tmux client takes its server from `$TMUX`, which a project's settings `env` can set; a client pointed at a foreign socket can be made to execute by that server, from a hook that runs outside the sandbox. A listener must exist first, but a sandboxed process of the same user can be one, which makes it an escape path rather than a no-op. Separately the review found a file that ruling 1 of D-160 appeared to forbid.

### Rulings
1. **Same rule as the role (D-087)**: what a hook needs to know about its session comes from the launch record on the process chain, written before the agent started, and from nothing a project can set. This also closes the related P3 (a project `TMUX_PANE` setting options on another pane).
2. **A session not started by `rein pane` does not report.** No launch record means no signal and no `@rein_signals`. This narrows D-160 from "any tmux pane" to "a pane bound by `rein pane`", which is every pane an app reads.
3. **No fallback to the environment**, including when the record has no socket (a pane bound by an older `rein pane`): the session reports after its next start.
4. **If the launch record cannot carry the two values without changing the fields the role token verifies**, the Engineer stops and reports before building; option (b), accepting the residual, is not chosen by default.
5. **The id file is private state, not the signal.** Ruling 1 of D-160 rejected a file as the thing an app reads; that stands. The file is under `run/`, which the layout already lists as operator-owned, holds a tool-use id only, and is removed on clear and at session start and end. The contract document does not name it.
6. **E-433 acceptance changes**: clause (3) binds the pane through a launch record instead of the environment, and gains: with `TMUX` in the hook's environment naming a second server on another socket, that server's pane has no `@rein_waiting` after a PermissionRequest payload and the recorded server's pane has `permission`; with no launch record the stub `tmux` receives no call.
7. `THREAT_MODEL` gets T-WAITSIG-001 as closed by ruling 1, with the residual stated: an operator shell whose own `$TMUX` is wrong at `rein pane` time.

### Alternatives considered
1. **Check that the `$TMUX` pid is an ancestor and owns the socket** — rejected: proving which process listens on a socket path needs `/proc/net/unix` on Linux and `lsof` on macOS, two implementations of a check on the permission path.
2. **Accept as residual** — rejected: this repository treats the settings `env` as an attacker channel everywhere else (T-HOOKENV-001), and the fix is one more field in a record that already exists.
3. **Drop the id file and call tmux on every tool call** — rejected: it costs a process per call and cannot tell a sibling call from the waiting one, which is bound 1 of D-160 failing in the busy case.

### Impact
- Unlocks: E-433 merge after the rows of ruling 6.
- Risk if wrong: a session started by plain `claude` in a tmux pane never reports; the operator binds it with `rein pane`.

### Rollback
Revert to reading `TMUX_PANE` and record T-WAITSIG-001 as an accepted residual by a new ruling.

---

## D-162 — The test_lines budget rises to the measured value of the E-433 tree (44476 at 878445a); nothing in advance for E-434 and E-430; the row census D-157 r4 named is now ordered

**Date**: 2026-11-17
**Task**: E-433 (878445a; every suite passes); covers the rows of E-428 and E-429 under it. E-435.
**Decision**: `rein ci run` fails only `[BUDGET_REGRESSION] test_lines`: recorded 43381, measured 44476, limit 44248. The budget is set to the measured value of the E-433 tree. The Engineer's suggested 44650 is declined: it is a figure with room for two tasks that have not landed.

Composition, measured by the Architect (`git diff --numstat main HEAD -- tests` at c1ef1ae, net +559): the waiting signal at the unit layer, 285 (`waiting-signal.test.mjs`, `waiting-signal-cases.json`; D-160 and both addenda, the security review's rows included); the digest builder at the unit layer, 179 (`digest-build.test.mjs`, `digest-cases.json`; D-159 r1–r2); the traversal policy, 53 (E-428, D-116 addendum 2); hook registration and the launch record at the suite layer, 42 (`exec_form_hooks_test.sh`, `role_token_test.sh`; D-160 addendum 2); the contract fixture `pane-options.json`, 10; `mcp_servers_test.sh` shrank by 11. The other 536 lines of the 1095 between recorded and measured were already on `main`: tasks since D-157 that each landed inside the tolerance.

### Rulings
1. **Budget**: `rein ci budget set --ruling D-162 test_lines=<measured>` on the E-433 branch, with the value the final run measures; 44476 is expected, and a different measured value is used and named in the handoff. No headroom (D-149 r1, D-157 r1).
2. **Nothing in advance for E-434 or E-430** (D-157 r2). By the Engineer's projection both land inside the new tolerance (about 44610 against a limit of 45365); if one does not, it comes back with its composition.
3. **Layer review, at the depth of D-157 r4**: the signal's set and clear logic is pinned at the unit layer only, its settings registration and the launch record at the suite layer only, the digest builder at the unit layer only. No behaviour was found pinned twice at that depth.
4. **The census D-157 r4 named is ordered now** (E-435). This is the fourth raise in six weeks, and half of this gap accumulated without a ruling, inside the tolerance. The next request to raise `test_lines` is not ruled before E-435's report exists.
5. **Not a precedent for growth without a ruling** (D-149 r4).

### Alternatives considered
1. **44650, measured from the final tree of the arc** — rejected in the decision line and r2.
2. **Cut rows from `waiting-signal.test.mjs` to fit** — rejected: its rows pin a hook on the permission path, and the 228 lines over the limit are not there; they are older drift.
3. **Hold E-433 until the census is done** — rejected: the signal is the operator's priority and another repository waits on its merge commit.

### Impact
- Unlocks: the E-433 push. Risk if wrong: the number only.

### Rollback
`rein ci budget set --ruling D-162 test_lines=43381`.
## D-159 addendum 1 — E-430: the retired digest skills are registered in `src/config/legacy-artefacts.json`; the acceptance grep excludes that file

**Date**: 2026-11-17
**Task**: E-430
**Decision**: The Engineer's divergence is accepted. E-430 and the blueprint named `src/shared/legacy-registry.mjs` as the place the retired skills `rein-digest` and `digest_updater` are registered; that file is only the loader, and the entries live in `src/config/legacy-artefacts.json`. The acceptance clause now reads: `grep -rn "digest_stale\|digest_updater\|rein-digest" src hooks .claude` finds nothing outside `src/config/legacy-artefacts.json` and `src/shared/legacy-registry.mjs`.

### Why needed
As written, the clause fails on the file that correctly holds the entries, and the acceptance evaluator of D-159 r9 would report it.

### Alternatives considered
1. **Move the entries into the loader to satisfy the text** — rejected: it would put data for two skills in code while every other retired artefact is in the JSON.
2. **Correct the text (chosen)** — the Architect named the wrong file.

### Impact
- Unlocks: E-430 closes on the corrected clause. No behaviour changes.
- Risk if wrong: none; the names in the JSON are what lets `rein sync` remove installed copies.

### Rollback
None needed; the blueprint line can be reverted.

---

## D-160 addendum 3 — Review of E-433 and E-434 as built: accepted; two findings go to E-436 and do not hold the merges

**Date**: 2026-11-17
**Task**: E-433 (PR #51), E-434 (PR #52), E-430 (PR #53); E-436, E-437
**Decision**: The Architect read `hooks/waiting-signal.sh`, `src/shared/waiting-signal.sh`, `_start_pane_idle` and section 6 of `docs/app-contract.md` against D-160, its addenda and D-161. They match. The Engineer's three divergences are accepted. Two defects were found by reading, not by a run.

### Rulings
1. **Accepted as built**: the PostToolUse fast path ("no id file for any pane", builtin only); the helper never creating `~/.rein/run` (a session with a launch record already has it, and a session without one does not report); the `.claude` mirrors brought to `src` by copy for E-430, to be confirmed by the operator's `rein sync` leaving no diff.
2. **F1 — `PermissionDenied` clears without matching the id.** In auto mode, a sibling or subagent call that the classifier denies clears a prompt that is still open; if that prompt is older than six seconds the `Notification` backstop has already fired, so bound 1 of D-160 fails. It clears by id, like `PostToolUse`.
3. **F2 — the id file is keyed by pane digits only.** Two tmux servers each have a pane `%N` (rein-app runs its own server), so one session can overwrite the other's id and the first stays "waiting" until its turn ends. Bound 2 still holds, the accuracy does not. The file name carries the server as well.
4. **`_start_pane_idle` reads a failed `ps` as idle** and would send keys. A failed or empty `ps` is "not idle".
5. **These go to E-436 on top of the stack and do not hold #49..#53.** F1 needs auto mode, a parallel denial and a prompt older than six seconds; F2 needs two servers with equal pane ids. Neither can answer a prompt or run anything.
6. **Still open on E-433**: acceptance clause (8), the live run, and with it the four undocumented points of Component 7. If the live run shows an event that ends a hand-denied prompt, the clear rule is tightened by a further addendum.
7. **E-437**: the `rein-migration` skill reads a `- Schema` line the generated digest no longer has; it reads the version from the store instead.

### Alternatives considered
1. **Hold PR #51 for F1 and F2** — rejected in r5; another repository waits on the merge commit and the contract text does not change.
2. **Fold E-437 into E-430** — rejected: E-430 is built and reviewed; a skill outside its removal list is a separate change.

### Impact
- Unlocks: the merges of #49..#53 once the operator's install and live run are done.
- Risk if wrong: a wait missed in the F1 corner until E-436 lands.

### Rollback
None; a review record.

---

## D-163 — The self-disable lock is a three-word text predicate with a defined residual; the word reader is frozen as a second layer; an operator factor is not funded

**Date**: 2026-11-17
**Task**: E-393 (scope amended), E-353 (order and reporting rule)
**Decision**: Option (a), narrowed to three words. A command whose text names `rein`, `gate` and `off` is blocked wherever the words sit. What the predicate cannot see is defined once as the residual and belongs to the classifier. Option (b) is not built.

### Why needed
D-132 addendum 4 r7(a) designed the lock as a word reader keyed on the program position. As built it closes the 15 ruled forms, but two security_engineer rounds found 8 classes and then 28 live variants inside them (`.ai/SECURITY.md` "E-393"). A partial bash parser has no end state. The Engineer holds E-393 at SEC_BLOCKED and asks for the lock's shape.

### What decides it
The override record `~/.rein/gate-override.json` is not authenticated: the hook honours any file of the right owner, mode and window. A same-uid agent that means to disable the gate can write that file from a script it wrote with the Write tool, and no reading of command text sees that. D-083 r5 named this ceiling. So the text lock has one job: stop a command that *says* the disable. It must be cheap, closed-form and fail-closed. Deliberate assembly is the classifier's, as since D-089.

### Rulings
1. **The predicate.** Two views of the command text are built, after the D-084/D-085 heredoc-body exemption is applied as today:
   - V1: delete `'`, `"`, backslash-newline, every remaining `\`, and the characters `[ ] ? *`.
   - V2: delete `'` and `"`, and replace each `\` with the character after it by one space.
   A word is a maximal run of `[A-Za-z0-9_-]`. The command is `GATE_SELF_DISABLE` when one view holds the three words `rein`, `gate` and `off`, in any order, at any position. It applies to every role and under an active override. One helper in `src/shared/shell-word.mjs` holds it; the analyzer calls it, and the hook's no-verdict fallback implements the same definition against the same rows.
2. **Why three words, not two.** Every Bash call in a project whose path contains `rein` carries that word (`cd /home/…/rein && …`, `~/.rein/…`). A two-word rule would block every command that names `gate` in this repository. `off` is the only disabling subcommand.
3. **The residual, by definition.** A command is outside the lock when one of the three words is not literal in either view: hex or octal escapes, sequence braces, a negated or class glob outside a path that names `rein`, a word split across variables, encoded text, a script written and then run. These are classes, recorded once in THREAT_MODEL.md. They are INCONCLUSIVE in a pen-test table, not P1, and they do not gate a task.
4. **How a new bypass report is classified.** If the three words are literal in a view and the command passes, the predicate has a bug: P1, fixed. Otherwise it is residual (r3). No third outcome adds grammar.
5. **The word reader stays and is frozen.** `shellCommands` and `gateCommandHit` as built (144 rows) remain a second layer; they catch some forms r1 does not, such as a glob that resolves to the program. No grammar is added to them for the gate lock without a D-ruling. The 28 round-2 variants are not fixed in the reader.
6. **The name rules read V1 as well as the raw text.** Every existing `GATE_SELF_DISABLE` pattern — the CLI form, `gate-override.json`, `gate-override.py`, a shell write under `~/.rein/` — is evaluated on both. This closes the quote-split writer (N51/N52) and amends D-084 r4: static quoting is no longer an accepted residual; assembly from variables still is.
7. **tmux and pty routes (N40, N41, N45)** are in E-393's scope through r1: their text carries the three words. No runner list.
8. **The belt is unchanged.** It is not the lock.
9. **Over-block, accepted.** Text that names all three words is blocked: a commit message, a grep pattern, a test filter. The workaround is the Write tool, and `git commit -F <file>`. Rows that flip from PASS to BLOCK are listed with the re-pin.
10. **E-393 scope, amended.** In addition to its text: r1, r6; the fixture table gains every round-1 and round-2 payload and N40–N52 with the verdict this ruling gives each, the r3 residual rows as PASS rows marked `residual`, and the r9 flips; the table is re-pinned under this ruling with old and new sha and row counts in the PR. security_engineer re-runs and gates on: the 15 forms RESISTED; no row with three literal words passes; nothing fails open; the r9 over-block is no wider than ruled. THREAT_MODEL.md records r3 and the ceiling.
11. **Full `rein ci run`** for E-393 runs after `bash install-rein.sh` on the branch. If `provider_workspace` or `hooks_surface` still fail on a clean HEAD after that, the Engineer stops and reports the failing rows; that is a harness defect for its own task, not E-393's.
12. **E-353** starts after E-393, as written, on its closed class list. r4's rule applies to it in the same form: a finding outside the listed classes is reported for a ruling, not fixed in the task.

### Alternatives considered
1. **Two-word co-occurrence, as proposed in (a)** — rejected in r2: unusable in a project whose path names `rein`.
2. **Continue the word reader until it converges** — rejected: two rounds grew the bypass list; each added grammar adds edge cases.
3. **(b) An operator factor read from `/dev/tty`** — not funded. It protects the CLI only while the record stays unauthenticated. Authenticating the record needs a verifier, and a verifier under `~/.rein/` is one more file the same uid can write; the hook itself is too. It becomes a real boundary only with a root-owned install, which changes how Rein is installed and adds a prompt to every operator escape. That is D-083 r5 (iv), still recorded as the next rung; the operator may fund it.
4. **Remove the word reader** — rejected: built, green, no over-block found in ordinary work; removal is a second re-pin for no gain.

### Impact
- Unlocks: E-393, then E-353, E-431, E-432, E-435.
- Risk if wrong: the r9 over-block is hit more often than expected in gate work; the predicate is one function and one definition to narrow.

### Rollback
Remove the r1 call and the V1 pass of r6; the word reader and the belt remain as the lock of D-132 addendum 4 r7.

---

## D-163 addendum 1 — The three words must stand on one line of a view

**Date**: 2026-11-17
**Task**: E-393
**Decision**: D-163 r1 is read per line: the command is `GATE_SELF_DISABLE` when one line of V1 or V2 holds the three words. Lines are split after the view is built, so a backslash-newline never separates them.

### Why needed
As written, r1 matched over the whole text. The Engineer measured that this flips two rows pinned under D-112 in `operand-scope-cases.json` (blocks 2 and 3, the D-105 verbatim Architect appends): 18 KB of prose with the three words once each, far apart, in unrelated sentences. In this repository all three are common words, so whole-text matching blocks most long prose written through Bash. That is wider than r9 ruled.

### Rulings
1. **Per line**, as above. Measured by the Engineer: verdicts identical to whole-text on all 144 table rows, the 91 round-1 payloads and the 67 round-2 payloads (231 hits in both); both verbatim rows pass.
2. **r3 gains one class**: the three words literal but on different lines of both views. It is residual on the same terms: recorded once, INCONCLUSIVE, the classifier's. A line-joining rule beyond backslash-newline (a trailing `|`, `&&`, an open quote) is grammar and is not added (r5).
3. **`operand-scope-cases.json` is not re-pinned** by E-393. The table gains at least one PASS row marked `residual` for the r2 class and one BLOCK row with the words split by a backslash-newline.

### Alternatives considered
1. **Whole text, re-pin the two rows** — rejected: it blocks the Architect's and the Engineer's ordinary long appends for a gain the measurement puts at zero rows.
2. **A word-distance window across lines** — rejected: a second parameter to tune, harder to state in the hook's fallback, and padding defeats it as cheaply as a newline defeats r1.

### Impact
- Unlocks: E-393 r10 as amended.
- Risk if wrong: a split across lines is reported as a bypass in a later review; under r2 it is residual, and narrowing it is a ruling, not a fix.

### Rollback
Match over the whole view again and re-pin `operand-scope-cases.json` with the two flips.

---

## D-163 addendum 2 — Review of E-393 and E-353 as built: accepted; four A2A rulings recorded; three tables pinned; the open findings become E-438, E-439 and E-440

**Date**: 2026-11-18
**Task**: E-393 (PR #55), E-353 (PR #56); E-438, E-439, E-440
**Decision**: Both tasks are accepted as built. The rulings the headless Architect gave through `ask_architect` during the work stood only in `.ai/SECURITY.md`; they are recorded here and ratified. The findings reported and not fixed, per D-163 r12, are written as three tasks.

### Rulings
1. **E-393 as built matches D-163 and addendum 1.** Read by the Architect: `namesGateOff` in `src/shared/shell-word.mjs`, `_names_gate_off` and `_touches_gate` in `hooks/pre-tool-use.sh`. Accepted beyond the text: the match is case-insensitive, and the hook sets `LC_ALL=C` so its word class is the analyzer's.
2. **A2A rulings ratified**:
   - 2026-11-17 22:18 — a heredoc body written to a sink that a later line runs implicitly (`Makefile`, `.bashrc`) is stripped before any rule reads it. Pre-existing, D-084 rule 4, and it reaches every heredoc-exempt rule. Rows D01–D03 are residual PASS rows in the gate table; the fix is its own task (E-439).
   - 2026-11-17 22:20 — when the hook cannot locate the analyzer it ran only the catastrophic backstop, so the disable passed. The three-word predicate and the name rules run in that branch before the backstop. Built in E-393.
   - 2026-11-18 08:19 — E-353 classification: a static spelling of a ruled form is in class and fixed with a row; `r=rm; $r -rf /` is folded into E-353; the base-rule gap (`"git" push`, `git -C . push`) and the further git exec keys and roots are out of class.
   - 2026-11-18 08:26 — `$PWD` and `$OLDPWD` are the values of the ruled `~+` and `~-` and block for `RM_RF_ROOT` in the listed forms; `rm -rf "${X:?}"/*` stays allowed and is pinned as such.
3. **Pinned by this ruling** (hashes recomputed by the Architect on c7b37b6):
   - `operand-scope-cases.json`, 438 rows, `4034da7a969ac8c26768075f7b776f3ddd6fff131391c6f21d7277bcfe15c5f0`
   - `block-rules-cases.json`, 61 rows, `65a831520c643682f3fe62f3e1c7859c5288a42a619fac567d882dc4d9d70eac`
   - `pipe-shell-cases.json`, 49 rows, `75ed95a661f608492d5ec57d90e4c332215ba18775a0be638fc121c64a29c9b4`
   - `gate-self-disable-cases.json`, 225 rows, `80ab99d0495180464e5612f07ecd9aee4c7487518df32962ff71dd9a86afdcb5` (D-163 r10)
   - `arch-write-cases.json` unchanged, `26f7da12…`.
4. **The `reverdict` field is ratified.** A wave-1 row whose verdict a ruling changed keeps its recorded verdict and gains `reverdict` and `reverdict_by` naming the ruling; the subset proof matches the ruled verdict and asserts the ruling is named. One row carries it: the commit message that names the three words (D-163 r9).
5. **The hook/analyzer parity check in the unit layer is ratified** (one bash spawn over all rows); it had pulled a suite into the fast tier.
6. **E-353 (f) is accepted**: the two pipe rules block only when the strict strip and the read-only strip both match; `SECRET_IN_COMMAND` and `GATE_SELF_DISABLE` keep the strict strip. This narrows D-111 r4 for those two rules.
7. **Two artefacts of D-163 r1's word definition are fixed, in E-439.** A leading hyphen is not part of a word, so `${X:-rein}` yields `rein`. A third view reads each quote as a space, so `-S'rein gate off'` yields the three words. Both are changes to the definition, not grammar; r5's freeze of the reader stands.
8. **Accepted over-block, not fixed**: `HOME=` text anywhere on a git line (Architect); a `..` in a comment or string on an rm line; `"$OUT"/bin` (D-112 r1–r2). Telling these apart needs a parser. Fixed in E-440 because a boundary is enough: `$PWD` that is not an rm operand, and `/opt-cache-x` matched by the `/opt` prefix.
9. **Residual, recorded**: `luajit -e`, `echo cmd | parallel`, `HOME=.ai make`, `parallel git ::: push`, `ag --pager`.
10. **Order**: E-438, E-439, E-431, E-432, E-435, E-440. `tests/census-baseline.tsv`, rewritten by the CI run, is committed as its own chore commit at the start of E-438's branch.

### Alternatives considered
1. **Reopen PR #55 for r7** — rejected: the table is pinned and reviewed; a definition change is a re-pin and a security re-run, which is a task.
2. **Fix the r8 over-blocks** — rejected: each needs comment and string state; they fail closed.

### Impact
- Unlocks: the merges of #55 and #56; E-438 to E-440.
- Risk if wrong: until E-438 lands, the Architect lane can push with a quoted verb or `-C`; until E-439, a body written to a Makefile and run by `make` is unread by four rules.

### Rollback
None; a review record. The tasks carry their own.

---

## D-164 — The test_lines raise for E-438 is not ruled before the census exists; E-435 runs now and covers the gate arc; E-438 is accepted as built and waits unpushed

**Date**: 2026-11-18
**Task**: E-438 (120e539), E-435 (order and scope amended); E-441, E-442
**Decision**: D-162 r4 holds: "the next request to raise `test_lines` is not ruled before E-435's report exists". This is that request (measured 45078, recorded 44144, limit 45026). E-435 moves to the front of the queue, and the budget is ruled from its report.

### Why needed
E-438 passes every suite (7718/0/26) and is SEC_CLEARED; it fails only the budget, by 52 lines, on 79 new contract rows. The Engineer recommends raising to the measured value. That would be the fifth raise in seven weeks, and D-162 r4 was written so the fifth is not ruled blind.

### Rulings
1. **No raise now.** Holding E-438 costs nothing today: it is stacked on #56, and #49..#56 wait for the operator's merges; the gate installed on this machine already runs E-438's code.
2. **E-435 runs next, before E-439**, with its text unchanged and one table added: for the gate arc not yet on `main` (E-436, E-393, E-353, E-438) the net test lines per task against `main`, and, for `gate-self-disable-cases.json` and the rows E-438 added to `operand-scope-cases.json`, every group of rows that reaches the same verdict through the same branch of the same reader (same option class, same view), with row ids. The Engineer removes nothing.
3. **The budget is ruled on that report**: rows the report shows as one branch asserted many times are merged first; what remains over the limit is raised to the measured value, without headroom (D-149 r1).
4. **E-438 is accepted as built.** Read by the Architect: `src/mcp/safe-exec-mcp/git-view.mjs`. It goes beyond the task's "skip the listed globals": a general option walk, two readers without shell grammar beside the frozen one, and a candidate must equal a forbidden verb. That is the shape the A2A rulings of 2026-11-18 09:06, 09:12, 09:16, 09:19 and 09:22 gave it; they are ratified by reference to `.ai/SECURITY.md` "E-438". The 09:16 rule is kept as standing: a view added to a reader never turns a blocked row into a pass.
5. **`operand-scope-cases.json` at 517 rows, `cdcf97afa3628f845b64ae0b692467e3da81dd2db56e3d5aa1b1714665b45f4b`**, is confirmed by the Architect on 7bed34a. It is pinned with the budget ruling, because r3 may merge rows.
6. **A2A and security rounds.** E-438 took six security rounds and five A2A rulings, and grew a reader the task did not describe. From the third security round of a task on, the classification question comes to the Architect's pane by handoff, not by `ask_architect`: the pane can re-scope, split a task and record; the headless Architect cannot.
7. **The `cd` relocation (RX1, RX2; P2) is E-441.** `cd /tmp/o && git checkout .ai/x` passes for the Architect because the path is under `.ai/`, in another tree.
8. **`src/mcp/safe-exec-mcp/index.js` is split in E-442** before E-441 and E-440 add to it: 818 lines against a limit of 1000.
9. **Order**: E-435, then this ruling's follow-up on the budget, then E-439, E-431, E-432, E-442, E-441, E-440.

### Alternatives considered
1. **Raise to 45078 now** — rejected by D-162 r4; the report is a Tier 1 task and nothing waits on E-438's push.
2. **Name rows to drop today** — rejected: without the grouping of r2 it would be a guess over rows six security rounds produced.

### Impact
- Unlocks: E-435 now; E-438's push after the budget ruling.
- Risk if wrong: one task of delay on a stack that is waiting for merges anyway.

### Rollback
`rein ci budget set --ruling D-164 test_lines=45078` and push E-438 as it is.

---

## D-164 addendum 1 — The budget from the census: no raise; the recorded value returns to D-162's 44481; sixteen E-438 rows merge; the ratchet reads only trees that contain the ruled tree; contract tables grow by branch, not by payload

**Date**: 2026-11-18
**Task**: E-435 (report `plans/test-census-2026-11.md`, accepted), E-438 (rows merged, then pushed), E-439 (scope amended); E-443, E-444
**Decision**: D-164 r3, ruled from the report. There was no overrun against a ruled value: the 44144 the request was measured against was never ruled. It is corrected, not raised.

### What the census found
1. **The recorded value drifted below the ruling.** `budgetBest()` keeps the lowest green run since the ruling. Run 107, on a branch without E-433's rows, measured 44144; D-162 ruled 44481. D-162's own "recorded 43381" had the same cause. Against 44481 the limit is 45370 and E-438's 45078 is inside it.
2. **The gate table is mostly one branch.** 143 of its 225 rows are decided by the three-word predicate before any other reader runs. 117 of them were written for the word reader or the CLI regex and no longer reach it: if the frozen reader broke, almost no row would fail.
3. **E-438's rows repeat three branches**: 13 rows on the unknown-option branch, 7 on the space-valued branch, 4 on the `=` branch.
4. **Fifteen behaviours of the release arc are asserted at two layers**; for seven of them the suite row adds nothing the unit row lacks.

### Rulings
1. **Budget.** `rein ci budget set --ruling D-164 test_lines=44481`: D-162's value, restored. No raise. Until E-443 lands, no `rein ci run` is made on a tree that lacks part of the stack (`main` included), because a green run there lowers the recorded value again.
2. **E-438 merges sixteen rows before its push** (0-based ids of the 517-row table): on the unknown-option branch keep #455, #458, #474 and remove #456, #457, #459–#462, #470–#473; on the space-valued branch keep #439, #444, #476 and remove #450, #452, #454, #477; on the `=` branch keep #449, #453 and remove #451, #475. The task's "one row per global option" is withdrawn: the reader no longer has a per-option list. No source changes, so the security clearance stands; the table test and critic_tests run on the new commit. Expected: 501 rows, 45062 lines. The Engineer reports the sha256; it is pinned at the next handoff.
3. **The gate table is not merged.** It is pinned, reviewed and on PR #55; its rows are the ruled payloads of D-163 r10, one line each. Its defect is finding 2, and that is fixed without a new line: in E-439 the 92 rows the census lists under the word reader gain `"reader": "word"`, the 25 under the CLI regex gain `"reader": "cli"`, and the unit runner also calls that reader directly on each and asserts a hit. The second layer is then tested by the rows written for it.
4. **Contract tables grow by branch, not by payload.** In `gate-self-disable-cases.json`, `operand-scope-cases.json`, `block-rules-cases.json` and `pipe-shell-cases.json`, a review round adds a row only when it reaches a branch no row reaches, or pins a ruled boundary (a residual, a pass that must stay a pass). The other payloads stay in the security notes and their payload files. The handoff that adds rows names the branch of each. This replaces "a contract row each" in the A2A ruling of 2026-11-18 08:19 and "every round-1 and round-2 payload" in D-163 r10 for future rounds.
5. **The ratchet (E-443).** A ruled value belongs to a tree. `budget set` records the commit it was ruled for, and `budgetBest()` lowers the recorded value only from a green run whose commit contains that commit. A run whose ancestry cannot be read does not lower it.
6. **The seven suite assertions that add nothing are removed (E-444)**: census rows D2, D4, D6, D10, D11, D14, D15, and the same-layer duplicate E-421.01e. The other eight keep their suite row: each carries a claim only a process shows.
7. **Order**: E-438 (r2, push), E-443, E-439, E-431, E-432, E-444, E-442, E-441, E-440.

### Alternatives considered
1. **Raise to 45078** — rejected: nothing is over a ruled limit.
2. **Merge the 143 rows of the gate table to one per branch** — rejected in r3: a re-pin and a security re-run of a cleared table to save about 120 lines, and the rows are the ruled record of what was tried.
3. **Lower the recorded value only from runs on the trunk** — rejected for r5: `main` after the first merge of a stack lacks the rest of it and would lower the value the same way.

### Impact
- Unlocks: E-438's push; E-439.
- Risk if wrong: r4 leaves a payload without a row and a later change reopens it unnoticed; the payload files are kept so a re-run finds it.

### Rollback
Restore the sixteen rows from 120e539; `rein ci budget set --ruling D-164 test_lines=45078`.

---

## D-163 addendum 2 r11–r15 — Review of E-439 as built: accepted; three tables pinned; the env -S decoder is ratified and frozen; the repeated rows merge and the reader tags land in E-445; the sink list widens in E-446

**Date**: 2026-11-18
**Task**: E-439 (PR #59, 7570d58 and d78fba0); E-445, E-446
**Decision**: E-439 is accepted as built. This entry continues the numbering of D-163 addendum 2 (rulings 1–10), because the source, the gate table and `.ai/SECURITY.md` already cite "D-163 addendum 2 r13". DECISIONS.md is append-only, so rulings 11 to 15 stand here.

### Why needed
E-439 took four security passes and three A2A rulings (12:55, 13:17, 13:32) that stood only in LOG.md and `.ai/SECURITY.md`. It added a decoder the task did not describe and 50 rows to a pinned table. Two rulings of D-164 addendum 1, made the same morning, were not applied to it.

### Rulings
11. **E-439 as built matches addendum 2 r2 and r7.** Read by the Architect: `stripInertHeredocs` in `src/mcp/safe-exec-mcp/heredoc.mjs` (the implicit-run sink check runs before the mode branch), `gateViews`, `namesGateOff` and `unquoteWord` in `src/shared/shell-word.mjs`, `envSplitNamesGateOff` in `src/mcp/safe-exec-mcp/gate-guard.mjs`, `_names_gate_off` in `hooks/pre-tool-use.sh`. **Pinned** (hashes recomputed by the Architect on f6b8959):
    - `gate-self-disable-cases.json`, 275 rows (227 BLOCK, 48 pass), `c80f9b681c8a514ba473411e68f2e9647a08ee63fc082c1e312f91f7d48065f8`. PASS→BLOCK: D01, D02, D03, P16, P19. No BLOCK row became a pass.
    - `pipe-shell-cases.json`, 52 rows, `5940886e4133a7a49c1a44818197c1ebafe8d85fe082a6614323a6284b68a621`.
    - `operand-scope-cases.json`, 501 rows, `cb100e3f3e3420c495e1b2b8f7c6927ded7951cd4747df7e3cf96ae04a7968c5` (the pin D-164 addendum 1 r2 left for this handoff).
    - `block-rules-cases.json` `65a83152…` and `arch-write-cases.json` `26f7da12…` are unchanged.
12. **D-164 addendum 1 r3 and r4 are applied in E-445, in one re-pin.**
    - r3 (the `"reader"` tags) was ruled for E-439 and never written into its task text. That is the Architect's omission, not a defect of the build.
    - r4 (a table grows by branch, not by payload) was not applied: about twenty of the fifty new rows repeat a branch another new row reaches. The A2A rulings asked for "BLOCK rows" without naming r4.
    - Tagging the rows changes the table's hash anyway, so the merge rides the same re-pin. No source changes; the security clearance stands (the D-164 addendum 1 r2 precedent). The rows to remove are named in E-445 by command text. A named row that turns out to be the only one reaching a branch is kept and reported.
    - The residual pass rows all stay: each pins a ruled boundary.
13. **The env -S decoder is ratified, and it is frozen.** The three A2A rulings are ratified:
    - 12:55 — view V3 also reads a backslash with the character after it as a space. There is no fourth view.
    - 13:17 — finding (e) is a P1 of E-439, not residual r3: `env -S` has an escape layer of its own, so the three words were literal to env and to no view. It is closed by a decoder beside the reader: every word after the first `env` word is unquoted as bash does, decoded as env does, and read by the lock's predicate, to depth 3. r5 stands: `shellCommands` and `gateCommandHit` are unchanged. The seven P3 over-blocks (text that puts the three words on one line of V3) are accepted under addendum 1.
    - 13:32 — f1 and f2 are P1, f3, f4 and N09 are P2, all fixed in the decoder.
    - **Residual r3, recorded** (the classifier's, pinned as pass rows): `${VAR}` inside the -S string; env named through a variable, `$(…)`, a negated class glob or a nested default; arguments fed through `xargs`; nesting deeper than 3; hex and octal ANSI-C escapes. The hook's no-verdict fallback does not decode -S; that path needs an active override and ARG_MAX padding.
    - **Standing rule.** The decoder is the third frozen piece, with the word reader and the views. A second carrier with an escape layer of its own gets a decoder only by a D-ruling; a security pass that finds one reports it and does not build it.
    - **D-164 r6 was not followed**: the third pass of E-439 went to `ask_architect`. From the third security round of a task on, the classification question comes to the Architect's pane by handoff. The rule is repeated in E-446.
14. **The implicit-run sink list widens in E-446** (P2, both findings INCONCLUSIVE in the fourth pass): the eight names the security passes listed, and a sink path with a `..` segment is implicit-run (`/tmp/../etc/x` is read as a `/tmp` path today). The list is a deny list and stays one: a file some tool runs unnamed and that is not on it is residual by definition. An allow list of text sinks was considered and is not ruled here.
15. **Order**: E-432 (already in progress when this was ruled), E-444, E-445, E-442, E-441, E-440, E-446. The tree is at 45301 test lines against a limit of 45370. If E-432's `rein ci run` fails on `test_lines` alone, E-444 and E-445 are built first and E-432 is stacked on them: both remove lines. No raise is requested for that.

### Alternatives considered
1. **Record this as "D-163 addendum 3"** — rejected: `gate-guard.mjs`, 28 row labels of the pinned table and `.ai/SECURITY.md` cite "addendum 2 r13"; renaming means a third re-pin for a label.
2. **Pin 275 rows and leave r4 unapplied** (the reasoning of D-164 addendum 1 alternative 2) — rejected: that alternative refused a re-pin made only to save lines. Here r3 forces the re-pin, and a rule ignored on the day it was made is not a rule.
3. **Hold PR #59 until the rows merge** — rejected: the source is cleared and the stack is waiting on the operator; E-445 is a test-only commit on top.
4. **Replace the sink deny list with an allow list of text sinks now** — rejected for this ruling: it changes which heredocs the content rules read for every role and needs its own over-block census.

### Impact
- Unlocks: the merge of #59; E-445, E-446.
- Risk if wrong: a row removed in E-445 was the only one on its branch and a later change reopens the payload unnoticed. The payloads stay in `.ai/SECURITY.md`, and E-445 keeps any row whose removal changes what the runner reaches.

### Rollback
None for the review record. E-445: restore the table from d78fba0 (`c80f9b68…`).

---

## D-159 addendum 2 — Review of E-431 as built: accepted; the acceptance gate is the first stamp-based DONE gate; floor 444; `superseded_by` names a decision; E-## of Tier 2 and 3 only

**Date**: 2026-11-18
**Task**: E-431 (PR #60, 358d92d and 06d8c37); P-51
**Decision**: E-431 is accepted as built. The A2A ruling of 2026-11-18 14:24 is ratified, and the blueprint sentence it had to interpret is corrected.

### Why needed
`.ai/blueprints/harness-fitness.md` §Component 3 said a task does not reach DONE without `[ACCEPT_PASS]` "by the same check that requires the other stamps". No such check exists: before E-431 the build gate and the CI gate were the only DONE gates, and the critic stamps are enforced at the commit gate. The Engineer asked instead of inventing one.

### Rulings
1. **Where the gate lives.** `checkAcceptGate` in `src/shared/completion-gates.mjs`, third after the build gate and the CI gate. It uses the CI gate's sha rule (`aiOnlyAncestor`, now shared from `ci-runs.js`): a stamp stands for HEAD when its sha is HEAD or an ancestor that differs only in `.ai/`. The newest `ACCEPT_*` stamp that stands for HEAD decides, so a later `[ACCEPT_FAIL]` voids an earlier pass. Read by the Architect: `completion-gates.mjs`.
2. **Floor.** `ACCEPT_GATE_FLOOR = 444`: an E-## task numbered 444 or lower closes as before. Those tasks were written before `task-planner` Check 6 and many carry clauses nobody can observe. E-431, E-432 and E-440 to E-444 are therefore exempt from the gate; E-445 is the first task under it.
3. **`superseded_by`.** `update_task_status` takes `superseded_by: "D-###"`. The value must be a `## D-###` heading in DECISIONS.md. It skips the acceptance gate only, and the summary reads "superseded by D-### — not implemented". There is no environment switch (D-084 r1).
4. **Scope.** E-## tasks of Tier 2 and Tier 3. P-## tasks and Tier 1 are exempt: a P-## task's product is a ruling, and its reviewer is the operator.
5. **The other stamps are not moved to DONE.** `[SEC_CLEARED]`, `[ARCH_PASS]` and the rest stay at the commit gate. The acceptance gate asks a different question (does the built thing meet the task's own clauses) at the only point where it can be asked.
6. **E-431's own stamp is accepted**: `[ACCEPT_PASS]` at 358d92d with 5 PASS and 2 UNVERIFIED. The two clauses need the evaluator run on a fixture task, which a forked agent cannot dispatch; the Engineer's dry run on fixture E-999 returned `[ACCEPT_FAIL]` with the observed exit code, as the blueprint requires.
7. **Residual, recorded.** The gate checks that a stamp exists for the sha, not which agent wrote it: `add_stamp` is callable from the Engineer's session. This is the trust every stamp has today (D-084). E-432's control ledger is where a stamp without a matching dispatch would show.
8. **The `task-claims.test.mjs` fixture task moves to Tier 1.** Accepted: the row is about claims.
9. **`src/mcp/task-synchronizer-mcp/index.js` is at 923 lines** against a limit of 1000. The next task that adds lines to it splits it first, in its own commit, as E-442 does for safe-exec. No separate task.
10. **`.ai/blueprints/agents.md` gains the `critic_acceptance` row** (done with this ruling). The agent has no model pin: it judges (D-110).
11. **P-51 closes overtaken tasks with `superseded_by`.**

### Alternatives considered
1. **Build the stamp check the blueprint assumed, for every critic stamp** — rejected: it would move the commit gate's stamps to DONE for 34 open tasks at once, and nobody ruled that.
2. **No floor; exempt tasks one by one with `superseded_by`** — rejected: a task that was implemented is not superseded, and the field would lose its meaning.
3. **An environment switch for the gate** — rejected by D-084 r1 and D-087 r3: the agent can set its own environment.

### Impact
- Unlocks: the merge of #60; P-51; every task from E-445 on is checked against its own acceptance text.
- Risk if wrong: a task above the floor carries a clause that cannot be observed and cannot close. `task-planner` Check 6 exists to stop that at planning time; an `UNVERIFIED` clause with a named reason does not fail the stamp.

### Rollback
Raise `ACCEPT_GATE_FLOOR` above the highest task id; the gate is then inactive.

---

## D-163 addendum 2 r16 — E-447 as built: eleven operand-scope rows merge and the table is re-pinned at 490 rows; the test_lines value is 45408 at c0274fa

**Date**: 2026-11-20
**Task**: E-447 (PR #63, 24913ce), E-432 (PR #64, the budget run on c0274fa)
**Decision**: E-447 is accepted as built and the raise the Engineer applied on 2026-11-18 is ratified. This entry continues the numbering of D-163 addendum 2 for the reason given at r11–r15: the task text, PR #63 and the budget record already cite "r16".

### Why needed
The A2A ruling of 2026-11-18 15:58 stood only in the pane message and in E-447's task text. `rein ci budget` already reads "ruled by D-163 at c0274fa" for a value no entry of D-163 names. The 15:58 message is not on disk; the rulings below are restated from E-447's task text, PR #63 and the handoff of 2026-11-18 19:02, and they are the record from here on.

### Rulings
16. **E-447 and the budget.**
    - **(a) The selection rule.** In rows #438–#516 of `operand-scope-cases.json` (the E-438 rows, census §3b.2), one row is kept per group of rows that share branch, verdict and role. Also kept: every row that is the only carrier of a `T-*` label or of a D-ruling row label, and every row whose path through the git readers no remaining row shares. This is D-164 addendum 1 r4 applied to rows that predate it, the same way as E-445.
    - **(b) As built.** Eleven rows are removed, by 0-based id of the 501-row table, each with the row that now carries it: 452→451, 454→133, 455→381, 460→451, 467→466, 472→458, 473→22, 487→462, 495→462, 496→462, 500→499. Read by the Architect on 53465d9 and 24913ce: exactly these eleven rows are gone, and no remaining row changed in `cmd`, `role`, `want` or label. The carrier of each is the Engineer's mapping, stamped TESTS_PASS; the Architect did not re-derive the branch of each carrier.
    - **(c) One difference from the task text.** The task's third keep clause read "the only one killing a mutant on its path". It was applied as "the only row on its V8 block-coverage path". That is accepted for this table: there is no mutation run in the harness, and block coverage is what E-445 used. A later table merge names the measure in its task text.
    - **(d) Pinned.** `operand-scope-cases.json`, 490 rows (381 BLOCK, 109 pass), `4e41906fc55d0723147a96bb8bf148118faccf7e9f3470eb416529cb8129627e`, recomputed by the Architect on 24913ce and c0274fa. It replaces `cb100e3f…` of r11. No source changed, so the security clearance stands (the D-164 addendum 1 r2 precedent).
    - **(e) The budget.** E-447 freed 11 lines (45277 → 45266), not the 48 the ruling needed. E-432 adds 142 lines on top; its first run on c0274fa measured 45408 against the limit of 45370 (44481 + 2%) and failed on `test_lines` alone. Point 4 of the 15:58 ruling covered this case, and the Engineer applied it: `rein ci budget set --ruling D-163 --at c0274fa test_lines=45408`. Ratified. E-444 and E-445 were already under E-432 in the stack, so r15's "build them first" was exhausted before the raise.
    - **(f) What the raise is and is not.** The recorded value is the measured tree; by the budget's own rule the limit is now 46316 (+2%). The 908 lines between them are not a grant. D-164 addendum 1 r4 stands for all four contract tables, and the E-443 ratchet lowers the value from any green run on a tree that contains c0274fa. The next request to raise `test_lines` comes with a census, as D-164 r3 ruled.
    - **(g) Still due.** E-445 and E-447 are above the acceptance floor (444): each needs `[ACCEPT_PASS]` for its HEAD before DONE (D-159 addendum 2). Neither has one.

### Alternatives considered
1. **Hold E-432 until more rows merge** — rejected: the census found no further group in these four tables that merges without a re-pin of a cleared table, and E-432 is the control ledger P-52 waits on.
2. **Set the value below the measured tree so the limit lands on 45408** — rejected: a recorded value that no tree measured is the defect D-164 addendum 1 corrected.
3. **Cut 38 lines from E-432's own tests** — rejected: its rows are the rule-attribution table of a Tier 3 gate change, cleared in two security passes.

### Impact
- Unlocks: the merge of #63 and #64; E-442 and the tasks behind it run against 45408.
- Risk if wrong: a removed row was the only one on its branch and a later change to the git readers reopens that payload unnoticed. The eleven rows stay in 53465d9 and their payloads in `.ai/SECURITY.md` "E-438".

### Rollback
Restore the table from 53465d9 (`cb100e3f…`). The budget: `rein ci budget set --ruling D-163 --at c0274fa test_lines=45408` is the state to return to if the value is lowered by mistake; there is no lower ruled value for a tree that contains E-432.

---

## D-165 — A machine-local generated file is refused at commit in every Rein project, not only reported

**Date**: 2026-11-20
**Task**: E-448
**Decision**: The pre-commit gate refuses a commit that stages a file from the machine-local list, and refuses a staged `.claude/**` or `.mcp.json` blob that contains the committer's home directory as a literal path. `rein doctor` counts a tracked machine-local file as a hard failure.

### Why needed
A colleague who pulled a project the operator works on with Rein received `.claude/settings.json` with the operator's absolute paths in it (reported 2026-11-20). Since E-290 (D-083 r2) that file carries install-time absolute hook paths and `REIN_WORKSPACE`, by design. `rein init` and `rein sync` write the ignore pattern, and sync and doctor print one `!` line when the file is tracked. An ignore pattern does not untrack a file, and a warning line in a sync log was not read: the file kept travelling. Read by the Architect on dd37211: in the framework's own clone `.claude/settings.json` is the only file in the tree that holds the home path, and it is ignored and untracked there.

### Rulings
1. **The machine-local list is one constant.** It is the list `_ensure_generated_gitignore` already writes: `.claude/settings.json`, `.ai/start.local.json`, `.ai/ci.local.json`, `.ai/.last-import-blob`. The ignore writer, the commit gate and the doctor read the same list; a file added to it later is covered in all three.
2. **The commit gate refuses a staged path on the list** (added or modified), in every Rein project, with or without `.ai/publish.json`. The message names the path and the one command: `git rm --cached <path>`. Staging the **deletion** of such a path passes: that is the fix.
3. **A content check on two places only.** A staged blob under `.claude/` or a staged `.mcp.json` that contains the literal value of `$HOME` followed by `/` is refused. The role overlays (`settings.<role>.json`) and the skills stay committable because they hold no such path. No other file is scanned: docs and fixtures name example paths, and the public repository's privacy gate (D-129) already covers the operator's names there.
4. **No opt-out switch.** An env switch is the project's switch (E-291). A project that wants the file shared removes its own paths from it first; the gate reads content, so that file then passes ruling 3, and ruling 2 is the only bar left. That bar stands: the file is regenerated by every sync.
5. **`rein doctor`**: a tracked path from the list sets the hard-fail flag (the E-391 flag), so the exit code is non-zero. `rein sync` keeps its line and does not rewrite the index (the E-290 reasoning stands: a sync that edits the user's index is too invasive).
6. **Not ruled**: making the hook paths relative or `${HOME}`-based. D-083 r2 fixed them absolute for a reason (the hook that runs must be the installed one), and this decision does not reopen it.

### Alternatives considered
1. **Leave it as a warning** — rejected: that is the state that produced the report.
2. **`rein sync` runs `git rm --cached` itself** — rejected in E-290 and again here: it changes the user's index outside a commit they asked for.
3. **Write `${HOME}` into `.claude/settings.json`** — rejected: reopens D-083 r2, and `REIN_WORKSPACE` would still be one machine's path.
4. **Scan every staged file for the home path** — rejected: over-blocks docs, logs and fixtures in private projects; the two places of ruling 3 are where Rein itself writes paths.

### Impact
- Unlocks: E-448.
- Risk if wrong: a project that deliberately commits `.claude/settings.json` (no Rein hooks in it) can no longer commit a change to it. The refusal names the file; the operator untracks it or reports the case.

### Rollback
Revert E-448's commit; the warning lines of E-290 remain.

---

## D-163 addendum 2 r16 — correction to (c)

**Date**: 2026-11-20
**Task**: E-447
**Decision**: The sentence "there is no mutation run in the harness" in r16 (c) is wrong and is withdrawn. `tests/tools/mutation/` exists (the gate-table probes and a Stryker unit config). The Architect wrote the sentence without looking.

### What stands
- The acceptance of E-447 and the pin stand: they rest on the row comparison in r16 (b), not on (c).
- The keep clause was applied by V8 block-coverage path. Whether a mutation run over rows #438–#516 would keep a row that block coverage dropped is **not known**.

### Ruling
- E-447 does not close on (c) as written. Before DONE the Engineer either runs `tests/tools/mutation/gate-tables.sh` (or the probe that covers `operand-scope-cases.json`) against the 490-row table and reports that no mutant killed at 501 rows survives at 490, or reports that the tool does not cover this table. The result goes in the handoff; a surviving mutant restores its row and re-pins the table.

### Alternatives considered
1. **Leave (c) and note it in COMM.md only** — rejected: the wrong reason would stay in the ruling a later table merge cites.

### Impact
- Risk if wrong: none added; this narrows an acceptance that was given on a false premise.

### Rollback
None.

---

## D-166 — CI runs the level the change needs, once: a plan from the diff, evidence by tree, one required check

**Date**: 2026-11-20
**Task**: E-449, E-450, E-451, E-452 (`.ai/blueprints/smart-ci.md`)
**Decision**: One planner decides from the diff whether a change needs nothing, the fast tier, the affected suites or the full run. The local run, the pre-push gate and the hosted workflow obey it. A green result for a tree is not obtained twice. The nightly stays full and audits what the plans skipped.

### Why needed
The operator (2026-11-20): the CI is overkill, it should be smart and skipped when what ran is sufficient, in every project. Measured today: a full local run of about 10 minutes before each push, then 15–20 minutes on 8 or more hosted legs per pull request to the trunk, for any diff. The pieces exist and are not connected: `--changed` (E-298) is a local tool nobody is required to use, the pre-push gate asks for a full run per sha, and the hosted matrix is fixed.

### Rulings
1. **Four levels, full by default**: `none`, `fast`, `affected`, `full`, as the blueprint's table defines them. The planner returns `full` whenever it cannot prove less, including on its own errors.
2. **Evidence is keyed by tree and level.** A commit whose tree has a sufficient green record needs no run. Old records read as `full`.
3. **Where a hosted check is the merge gate, the local gate asks for at most `affected`.** The hosted run is the full run. Without a hosted gate the plan's level stands locally. A `[TIER_3]` commit is always full locally. This amends the E-267 rule ("a full green run per pushed tip").
4. **Pull requests run Linux × Node 22 only.** macOS runs on a push to the trunk; every leg runs nightly and on a release. This withdraws the macOS × 22 legs from the required set (D-138 r4, DEVOPS-017) and the Node 24 pull request legs of D-133.
5. **The required checks are `ci-result`, `privacy`, `CodeQL`.** `ci-result` is green when every leg the plan asked for is green. The per-leg names of D-135 leave the branch policy. The operator changes the ruleset; E-451 names the moment.
6. **The hosted run trusts only hosted evidence** (its own cache, keyed by leg, level and tree). A tracked `.ai/ci/<sha>.json` certifies nothing on a runner.
7. **The nightly audits escapes.** A suite that fails in the nightly and that a plan since the last green nightly did not select is a `[PLAN_ESCAPE]`, and the fix widens the full list or corrects the footprint.
8. **One switch**: `team.json` `ci.smart: false` makes every plan `full`. `rein ci run --full` and the `ci:full` label force one run.
9. **A run below `full` never writes the census baseline and never lowers a budget value** (D-164 addendum 1 r5 unchanged).

### Alternatives considered
1. **Path filters in the workflow file (`paths-ignore`)** — rejected: a skipped required check never reports and blocks the merge, the rule would live in YAML per project, and the local run would not share it.
2. **Trust the committed local record on the runner and skip the hosted run** — rejected: a pull request writes that file.
3. **Keep macOS on pull requests for shell changes only** — rejected for now: Rein is mostly shell, so the rule would fire on nearly every change and save nothing. The operator chose macOS at merge; the trunk run and the issue are the control.
4. **A test-impact map built from coverage** — rejected: the census footprint already is that map and is already committed.

### Impact
- Unlocks: E-449 to E-452.
- Risk if wrong: a regression in a suite the plan did not select reaches the trunk and is found by the nightly, at most a day later; a macOS-only break is found after merge. Ruling 7 measures the first; ruling 8 turns it all off.

### Rollback
`ci.smart: false`; `rein ci hosted --force` on the previous version; the operator restores the previous required names (the blueprint's Rollback Plan gives the order).

---

## D-167 — Review of E-441, E-440, E-446 and E-448 as built: accepted; three tables pinned; three interpretations ratified; two deny lists become prefix rules; the rounds stop

**Date**: 2026-11-20
**Task**: E-441 (ffed1e8), E-440 (57d1684), E-446 (e685418), E-448 (183b151, a84957f); E-453, E-454, E-455
**Decision**: The four tasks are accepted as built. The open P2 residuals are not closed by more spellings: where a list of names can never be complete, the rule becomes a prefix or a shape.

### Why needed
The handoff of 2026-11-20 15:51 asks for three pins and three interpretations, and lists about thirty residuals. E-441 took four security rounds and added 43 rows; E-440 added 25. Both ended with a deny list and a list of names that are not on it.

### Rulings
1. **Pinned** (hashes and counts recomputed by the Architect on a84957f):
    - `operand-scope-cases.json`, 556 rows (438 BLOCK, 118 pass), `fafef2deaafb7c8805fd05705d43b7a0511d7e899f96dde51bdc1ff7478e03da`. Against the 490-row pin: 68 rows added, and the two E-438 residual rows changed pass → BLOCK as D-164 r7 ruled. No other row changed.
    - `block-rules-cases.json`, 74 rows (47 BLOCK, 27 pass), `e72af434978597269a616bcfab3daaeeec73f341abc123efd3d6fbba7f4ab0d8`. 13 rows added, none changed.
    - `pipe-shell-cases.json`, 56 rows (45 BLOCK, 11 pass), `066124139c1c115b1eda3d481525e33a69c79fac6c0fa90006c1f831f5b56f3b`. 4 rows added, none changed.
    - Unchanged: `arch-write-cases.json` `26f7da12…` (108 rows) and `gate-self-disable-cases.json` `9eb38fc4…` (254 rows). The handoff says E-445's re-pin is not in this lineage. It is: 254 rows and `9eb38fc4…` are E-445's table (b553d6c is an ancestor of dc6619e).
2. **Interpretation (1), E-440 (d): ratified.** The `$PWD` match ends after the optional `/` or `/*`, so `rm -rf $PWD/dist` stays a WARN. The literal reading over-blocked a named subdirectory.
3. **Interpretation (2), E-441: ratified.** `popd`, a bare `cd`, `cd -`, `pushd +N` and a run-time-built command word count as a directory change. Fail closed is D-164 r7's intent.
4. **Interpretation (3), E-446: ratified.** The other spellings of the task runners already on the list are inside D-163 addendum 2 r14.
5. **E-448 matches D-165.** `src/shared/machine-local.list` is the one list. Resolving it install-first and then from the hook's own tree is accepted: it is the toolchain-pin rule, and never the visited repository.
6. **D-164 r6 meant what it says, and it was not followed.** E-441 ran four security rounds without a handoff. From the third round the classification question comes to the Architect's pane. The reason is this entry: rounds three and four each added spellings to a list that rulings 7 and 8 now replace.
7. **The Architect passes no configuration to git (E-453).** For the Architect role, on a line that runs git: any `-c`, any `--config-env`, any `GIT_*` assignment or export, and `EDITOR`, `VISUAL`, `PAGER`, `XDG_CONFIG_HOME` assigned or exported, is a BLOCK. So is a `git config` that sets or unsets a value. Reading (`git config --get`, `--list`) passes. This replaces the key list and the env-name list of E-440 (a): the eight env names and seven keys the handoff lists as P2 are closed by it, and so is the next one.
8. **A command that runs another command in a named directory is a directory change (E-453).** `env -C`/`--chdir`, `sudo -D`/`--chdir`, `find -execdir`/`-okdir`, `source` and `.` join `cd`, `pushd`, `popd` in `gitRelocated`. This is the last list ruling for E-441: what remains is residual.
9. **Residuals of E-441, recorded and accepted**: `cd -P` through a symlink planted under `.ai/`; a `c[d]` glob; `chroot`; `autocd`; `coproc`; the over-block of a `cd` inside `$( )`. The git operand scope reading past `&&` and `;` (`git checkout .ai/x && echo done` blocks for the Architect) is an over-block, accepted: the Architect issues the git command alone.
10. **The cwd forms of RM_RF_ROOT (E-454).** `${PWD<any operator>…}` and `$( [builtin|command] pwd [options] )` are the cwd. A cwd or `$HOME` operand ends at whitespace, end of line, or one of `;` `&` `|` `)`: `rm -rf $PWD; ls` is a BLOCK. The handoff calls the WARN there "the ruled `$HOME` class"; the Architect did not find that ruling, so the Engineer cites it in the E-454 handoff or the `$HOME` form gets the same terminators. `$(dirname $PWD)`, `$(realpath .)`, `/lib32`, `/libx32`: residual, recorded.
11. **A directory change before a heredoc write (E-454).** After a `cd`, `pushd` or `popd` on the line, a relative sink path is not known: it is read as implicit-run in both modes (`cd /etc && cat > profile.d/x`). The deny list of sink names stays a deny list (r14); the six names the handoff lists under P3 are residual.
12. **The rows merge after the rules change (E-455).** D-164 addendum 1 r4 applies to the 85 rows added here, and the handoff did not name the branch of each as r4 asks. About nineteen "the command word may be cd" rows differ only in the prefix before the same expansion; the E-440 key rows collapse under ruling 7. E-455 merges them the way E-445 and E-447 did, with the measure named: a row is kept when it is the only row on its branch by V8 block coverage **and** when removing it lets a mutant of `tests/tools/mutation/gate-tables.sh` survive that was killed before.
13. **Budget.** a84957f measures 45593 against the limit of 46316. No raise is asked and none is given. The 185 lines above 45408 are the headroom r16 (f) said is not a grant: E-455 returns what the merge frees.
14. **Order**: E-449 (the planner; the operator's request), E-453, E-454, E-455, then E-450 to E-452. E-441, E-440, E-446 and E-448 close on their own acceptance once the operator has installed and the pull requests are open.
15. **E-448's cosmetic P2** (a newline in a path prints a multi-line message): fixed in E-454 by printing the path through `printf %q`. It is still a refusal today.

### Alternatives considered
1. **A fifth security round on E-441 and a third on E-440** — rejected: each round found spellings of the same two ideas (a directory change, a program named by configuration). A list of names cannot be finished.
2. **Make the Architect's `.ai/` exemption hold only for a line that is one git command** — rejected: every handoff commit is a line with `cd <root>;`, a digest rebuild, `git add` and `git commit`, and would have to be issued in four calls. Ruling 8 keeps the built reader and closes the P2 list.
3. **Block `rm -rf` on any operand that is a bare expansion** — rejected: `rm -rf "$tmpdir"` is ordinary Engineer work.
4. **Hold the four pull requests until E-453 to E-455 land** — rejected: the built code is cleared and stricter than what is installed.

### Impact
- Unlocks: the pull requests for E-441, E-440, E-446 and E-448; E-453, E-454, E-455.
- Risk if wrong: ruling 7 blocks an Architect command that passes a harmless `-c` (for example `-c core.quotepath=off`). The Architect drops the option. Ruling 10's terminators can turn a WARN into a BLOCK for the Engineer on `rm -rf $PWD; …`; that is the intent.

### Rollback
None for the review record. E-453 and E-454 are each one commit; reverting E-453 restores the key and name lists of 57d1684.

---

## D-168 — Review of E-453 as built and E-449's follow-up: accepted; one re-probe round, no discovery; the fail-closed extensions ratified; the Architect's git verbs become an allowlist (E-456)

**Date**: 2026-11-23
**Task**: E-453 (e68b40f), E-449 (9eda65a); E-456
**Decision**: E-453 is accepted as built. A third security round runs, limited to re-running the payloads already written down. What the two rounds kept finding is not closed by more spellings in E-453: the Architect's git subcommands become an allowlist in E-456.

### Why needed
The handoff of 2026-11-23 15:27 brings the D-164 r6 question: E-453 is SEC_BLOCKED after two rounds, and G1–G4 (two P1, two P2) are fixed in e68b40f but not re-tested. It also asks for a ruling on four fail-closed extensions and one over-block.

### What the Architect read and checked
- `src/mcp/safe-exec-mcp/git-view.mjs` and `git-redirect.mjs` at e68b40f, both security passes in `.ai/SECURITY.md`, and T-GITCONFIG-001.
- `operand-scope-cases.json` at e68b40f: 598 rows, sha256 `04dfe55b26ee21cf4dd7d8f8754bb6254007695ac38a03d9747bedf6955b1df0`. Both recomputed; they match the handoff.
- Not checked by the Architect: the three E-440 rows that flip pass → BLOCK, and the suite results. They are taken from the handoff.

### Rulings
1. **E-453 is accepted as built** against D-167 r7 and r8. The table is pinned at 598 rows and the hash above once ruling 2's round clears. If that round changes a row, the pin is the new count and hash from the Engineer's handoff.
2. **A third round runs, and it is a re-probe.** G1 and G2 were each shown in the harness to make git run a program. Their fixes have been read by a critic and not run. Accepting them from the diff is what D-159 r9 forbids the acceptance evaluator to do, and the same holds here. The security_engineer runs, on e68b40f:
    - every payload of the second-pass Pen-Test table (G1–G4 and the round-1 re-runs);
    - the pass list of the second pass ("Everyday Architect commands"), plus the D-104 handoff commit line of `task-planner` Step 7 as it is written there;
    - Engineer parity over the fixture lines;
    - the time of `git config x `×3000 (critic_security measured 390 ms).
3. **What gates in that round.** A G1–G4 payload that still passes; a line that blocked at d0954fa and passes now; a line of the pass list that blocks; a shape over the 1000 ms unit ceiling. Each is fixed in E-453. Nothing else gates. A new spelling found on the way is written under "E-453 third pass" as input for E-456 and is not fixed in E-453. When nothing gates, the round records SEC_CLEARED.
4. **No fourth round.** If ruling 3 gates twice, the Engineer hands off and E-453 waits for E-456.
5. **The fail-closed extensions are ratified.**
    - `env -C` and `sudo -D` count as a directory change whatever the operand.
    - `trap` counts as a directory change.
    - `xargs` or `parallel` before git, and a `{}` placeholder, count as configuration.
    - A dynamic word between `env` or `sudo` and git counts as an assignment.
    - Any nameref declaration on a git line counts as an assignment.
6. **The over-blocks listed in T-GITCONFIG-001 are accepted**, with `git grep -n 'git config' src/` among them. The Architect searches with the Grep tool or `rg`.
7. **Residual, recorded in T-GITCONFIG-001 by the Engineer with the re-probe commit**:
    - `PATH=`, `LESSOPEN=`, and configuration that arrives through a sourced file or stdin;
    - `nsenter --wd`, `tmux -c`, `systemd-run -d` and `--setenv`, `start-stop-daemon -d`;
    - `(( HOME = 5 ))`;
    - `HOME=x make` off a git line (E-353 does not catch it either);
    - the quadratic of the unclosed-brace scan (726 ms at 15 KB, 546 ms before E-453).
8. **The verb rule is a deny list, and that is why the rounds do not end (E-456).** r7 closes "configuration names a program". The verbs are still three deny lists: `FORBIDDEN` in git-view.mjs, `FORBIDDEN_ARCHITECT_GIT_GLOBAL` in sovereignty.mjs:30 and `ARCH_GIT_WRITE_SUBS` in architect-writes.mjs:294. No other rule names a subcommand. So a subcommand that runs a program by itself is on no list: `bisect run`, `submodule foreach`, `difftool --extcmd`, `fetch --upload-pack`, `clone --template`. This is read from the code; the Architect did not run these lines. G1 (`clone -qc`) is the same thing seen through r7: the Architect has no use for `clone`.
9. **For the Architect role, a git subcommand passes only when it is on this list (E-456)**: `status`, `log`, `diff`, `show`, `blame`, `add`, `commit`, `grep`, `config`, `ls-files`, `ls-tree`, `rev-parse`, `rev-list`, `cat-file`, `merge-base`, `describe`, `shortlog`, `for-each-ref`, `diff-tree`, `name-rev`, `check-ignore`.
    - `reset`, `revert`, `checkout` and `clean` keep today's rule: they pass when every target is under `.ai/` or `plans/` and the line is not relocated.
    - Any other subcommand is a BLOCK. So is a subcommand word that is dynamic, and a git command with no subcommand word other than `--version` or `--help`.
    - The dashed form `git-<sub>` is read as `git <sub>`.
    - A verb that has its own rule id today (`ARCH_GIT_PUSH`, `ARCH_GIT_WRITE`, …) keeps it, so the control ledger of E-432 still attributes it. Every other refusal is `ARCH_GIT_VERB`.
10. **On a listed verb, three options are a BLOCK (E-456)**: `--exec-path` with a value, `-O` / `--open-files-in-pager` on `grep`, and `--output` on the diff family (it writes a file the write gate does not see). This list is closed over the 21 verbs: the security round's question for E-456 is whether a listed verb runs a program or writes outside `.ai/` and `plans/` through an option. That question is finite. "Which git spelling is missing" is not.
11. **What E-456 removes.** The `clone` branch of `commandPassesConfig` (F2, G1) and its rows: `clone` blocks by verb. r7's configuration rule stays for the listed verbs.
12. **E-449's follow-up is accepted.** `platformsFor` lives in `hosted-ci.mjs` and `ci-plan.mjs` re-exports it; E-268.02a is unchanged. E-451 adds the assertion on its values that critic_tests asked for.
13. **Order**: after the operator's install, E-449 DONE; the E-453 re-probe and its critic_acceptance; E-454; E-455; E-456; then E-450 to E-452.

### Alternatives considered
1. **Accept the tree without a third round** — rejected: two P1 fixes would be cleared without anyone running them.
2. **A full third round** — rejected: rounds one and two each found a new set of spellings. D-167 alternative 1 already says a list of names cannot be finished.
3. **Add the verb allowlist to E-453** — rejected: E-453 is built against r7 and r8 and its table is counted. A second rule in the same commit would need its own rounds on a tree that is already at the limit.
4. **Leave the verbs as deny lists and record the program-running subcommands as residual** — rejected: they reach the same result as the configuration r7 blocks, with less effort.

### Impact
- Unlocks: E-453's close; E-456.
- Risk if wrong: the allowlist blocks a git command the Architect or the operator's Architect workflow needs. The Architect asks the Engineer, or the verb is added by a ruling. E-456's acceptance lists every git line in the Architect's skills with its verdict, so this is seen before the merge.

### Rollback
E-456 is one commit; reverting it restores the three deny lists. Ruling 2's round changes no code unless it gates.

---

## D-169 — Lean core: the platform enforces, commands keep the books, review follows the tier; the text gate is deleted once the sandbox is proven; merges are delegated

**Date**: 2026-11-23
**Task**: E-457 to E-466; E-455, E-456 not executed; `.ai/blueprints/lean-core.md`
**Decision**: Rein keeps only what Claude Code does not do. The role boundary moves to the Bash sandbox and path rules, bookkeeping moves from skills to three commands, and review is sized by tier.

### Why needed
The operator asked on 2026-11-23 for the four weaknesses to be fixed in the core, with no overhead, and for every axis to reach 8/10 or better. Measured the same day: the command gate is 3,497 lines with about 1,240 table rows; 22 of 61 open tasks are about the gate or its test budget; a session loads 18 MCP servers, 42 skill descriptions and up to 20,000 characters of blueprint text; six finished branches wait for the operator.

### Operator's rulings (asked and answered 2026-11-23)
1. **Merges are delegated.** The Engineer pushes, opens pull requests, merges on green CI with `[ACCEPT_PASS]` recorded, and runs `install-rein.sh`. Release tags and anything that publishes a version stay with the operator. This widens D-126.
2. **The text gate is deleted once the sandbox is proven.** A short advisory list stays. Rein supports Linux and WSL2; native Windows is not a target.

### Rulings
3. **The boundary is the role settings file** that `rein pane <role>` passes to `claude --settings`: sandbox on, no unsandboxed retry, the write list, the `Edit` deny rules, no bypass mode. Details: lean-core.md §Component 1 and §Security.
4. **Measure before building (E-458).** Claude Code's documentation does not state whether a narrower `allowWrite` wins over a broader `denyWrite`, and does not show the `Edit(!…)` carve-out for "everything except two directories". Nothing in E-462 is built on an assumption about either.
5. **The text gate goes in its own task (E-463), after the escape suite passes on the operator's machine.** Until then both run.
6. **The gate line stops now.** E-453 is cleared and E-454 is built; both land with the stack. E-455 (row merge) and E-456 (verb allowlist, D-168 r8–r11) are not executed: the tables and the rules they touch are deleted in E-463. They are closed as superseded when E-463 lands, not before. E-394, E-395, E-410 and P-52 are held and ruled again then.
7. **Bookkeeping is three commands**: `rein done`, `rein handoff`, `rein decide`. The task-planner checks move into `add_task`. `[BUILD_STALE]` no longer refuses DONE.
8. **Review by tier.** Tier 1: none. Tier 2: one `reviewer` agent and `critic_acceptance`. Tier 3: plus one `security_engineer` round. Tier 3 is the boundary of ruling 3, the install, hooks, secrets and release signing; nothing else.
9. **The `test_lines` ratchet is retired.** The time budgets stay. This ends the line of rulings D-149, D-157, D-162, D-164 addendum 1 and D-167 r13.
10. **MCP servers**: the target is at most two. `filesystem` and `memory` are removed now. The rest are ruled on E-465's call counts, with retire as the default verdict. This replaces P-52's 30-day wait for the servers; P-52 itself is ruled again after E-463.
11. **The bar is a command.** `rein doctor --fitness` prints the scorecard of lean-core.md §Data Model. A row is done when the command says PASS.
12. **Order**: E-457, E-458, E-459, E-460, E-461, E-462, E-463, E-464, E-465, E-466; then E-450 to E-452. The Architect runs P-51 in parallel.
13. **Until E-461 and E-464 land, today's skills and critics apply.** A task is built under the rules that are installed.

### Alternatives considered
1. **Keep the text gate and add the sandbox on top** — rejected by the operator: the cost that was asked to go would stay.
2. **Delete the gate first and add the sandbox after** — rejected: there would be a window with no boundary, and ruling 4's two unknowns could fail.
3. **Start each role with `claude --agent`** — rejected for now: the agent prompt replaces the default system prompt. `--settings`, already used, carries the boundary.
4. **Use Claude Code's task tools for state** — rejected: persistence across sessions is not documented, and the record is one of the things Rein does better.

### Impact
- Unlocks: E-457 to E-466.
- Risk if wrong: the sandbox cannot express the Architect's write scope on WSL2. Then E-458 says so, E-462 and E-463 do not start, and the Architect rules again with the measurements. Components 3 to 7 do not depend on it.

### Rollback
Each task is one commit. Removing the `sandbox` block from the role settings restores today's behaviour while the gate is still in place; reverting E-463 restores the gate. v0.5.0 is the last tag with the gate.

---

## D-170 — Bones: Rein keeps only what Claude Code does not have; the lean-core work is one batch with one CI run at its end

**Date**: 2026-11-23
**Task**: E-458 to E-470, P-53 (amends D-169; `.ai/blueprints/lean-core.md` §Revision 2)
**Decision**: Rein is cut to four things the platform lacks (a durable task ledger, DONE by observed acceptance, a decision record, two roles with enforced lanes); everything else leaves the repository; the whole change is built on one branch with no CI, no critics and no handoff between tasks, and is checked once at the end.

### Why needed
The operator asked on 2026-11-23 for three things: strip Rein to its bones and keep only the features Claude Code does not have; stop running CI for every small change and run it once when all the tasks are done; update the documentation. D-169 trimmed Rein but kept most of its parts pending usage counts, and kept a CI run and a review per task.

### The operator's rulings
1. **One CI run for the batch.** No `rein ci run` and no hosted CI between tasks. CI runs when all the tasks are built.
2. **Strip to the bones.** Only what the platform lacks stays.
3. **The documentation is rewritten to match.**

### The Architect's rulings
4. **What stays** (the keep list; anything not named here goes):
   - *Ledger*: `state.sqlite`, `task-synchronizer-mcp` as the only MCP server, the generated views (TASKS.md, REVIEWS.md, DIGEST.md), tiers, acceptance text.
   - *Acceptance*: `critic_acceptance`; a Tier 2 or Tier 3 task is refused DONE without `[ACCEPT_PASS]`.
   - *Record*: DECISIONS.md, COMM.md, blueprints; `rein decide`; skill `blueprint-writer`.
   - *Roles*: the role settings files with the sandbox (D-169 r3), `rein start`, `rein pane`, rulefiles of at most 2 KB, `rein handoff` with the `SendMessage` wake, the waiting signal and `docs/app-contract.md` (rein-app depends on both).
   - *CLI*: `init`, `start`, `pane`, `sync`, `doctor` (with `--fitness`), `done`, `handoff`, `decide`, `review`, `ci run`, `state import`, `digest build`, `archive`.
   - *Agents* (4): `reviewer`, `critic_acceptance`, `security_engineer`, `test_engineer`.
   - *Skills* (at most 6): `blueprint-writer`, `rein-test`, `rein-debug`, `release-manager`; two places are free.
   - *Hooks* (at most 900 lines in total, from 2,490): session start, waiting signal, state import, pre-commit (lane, machine-local file, publish checks only), pre-push (a green `rein ci run` row for the pushed tip), and the seatbelt of D-169 r5.
5. **What goes**: every other MCP server (advisor, approval, archive-manager, ast-parser, blueprint-aligner, cache-manager, context-guardian, memory-manager, orchestrator, patch, propose-patch, risk-analyzer, token-budget, verification, vibe-check, and safe-exec with E-463), the third-party `filesystem` and `memory` servers, telemetry and insights, the incident tracker, the memory palace, REPO_MAP, the instinct stager, the SEO units, the vibe and chaos units, every agent and skill not in ruling 4, the deprecated CLI stubs, and the tests of each. A function a kept command needs moves into the CLI first (`run_review` into `rein review`, `run_handover` into `rein done`).
6. **Removed agents and skills are not lost.** `plans/rein-plugins-plan.md` already makes the plugin marketplace their home. The Engineer deletes them here and lists each in the handoff; tag v0.5.0 holds every one.
7. **Not in scope, left as they are**: team mode (`team.json`, claims, the shared log), `rein ci run` and its planner, the release and signing path. They are ruled separately.
8. **E-465 (the usage census) is superseded by this decision.** The operator ruled the cut; counts are not needed. Its removals are in E-467.
9. **Batch rules**, for E-458 to E-469:
   - One branch, `lean-core`, cut from the top of the built stack. One commit per task. Nothing is pushed and no pull request is opened before E-470.
   - No `rein ci run`, no critics, no `critic_acceptance`, no security round and no handoff between tasks. The Engineer may run the test file it is editing.
   - Tasks stay open until E-470 and are closed there in one pass.
   - Two checks are not CI and are kept, because they guard the boundary: the probe of E-458 is run, and the escape suite of E-462 passes on this machine before E-463 deletes the gate.
   - E-464 is built first. It moves the critic-stamp check from the commit hook to task close, so no commit in the batch waits on a review.
10. **E-458 needs no ruling to continue.** If the probe shows that the Architect's Bash can be confined to `.ai/`, `plans/` and what a commit needs, by any configuration of lean-core.md §Component 1, the Engineer builds E-462 and E-463 with that configuration and records it. If it cannot, E-462 and E-463 are skipped, safe-exec and its hook stay, and the rest of the batch continues. D-169 r4's second ruling is withdrawn.
11. **E-457 becomes one pull request** from the top of the stack (`e-454-cwd-terminators`), with one hosted CI run. The Engineer does not wait for it: `lean-core` is cut from the same commit and work starts at once. The handoff names the merge commit, which is the commit rein-app asked for (it holds E-433).
12. **E-470 closes the batch**: one `rein ci run`, one review (`reviewer`, plus one `security_engineer` round over E-462, E-463 and E-467 together), `critic_acceptance` for every task, one pull request, merge on green CI under D-169 r1, reinstall. A failure is fixed on the branch and the failed check alone is repeated.
13. **The gate's open questions are closed without work.** The three tables of the 16:23 UTC handoff stand as committed and are not pinned again; N1 and the two over-blocks of E-454 are not fixed. All of it is deleted by E-463. If ruling 10 keeps the gate, the Architect rules on them then.
14. **Order**: E-457 (in parallel), E-464, E-458, E-460, E-461, E-462, E-463, E-467, E-466, E-459, E-469, E-468, E-470. E-450 to E-452 stay held and are ruled again after E-470.
15. **Targets added to the scorecard**: MCP servers at most 1; default skills at most 6; agents at most 4; hook lines at most 900. `src/` is 97,956 tracked lines today; the handoff reports the number after.

### Alternatives considered
1. **Keep D-169's census and rule server by server** — rejected: the operator ruled the cut, and the census is a task that only produces a list.
2. **CI per task, as D-169 ordered** — rejected by the operator.
3. **No checks at all until the end, including the escape suite** — rejected: deleting the gate before the sandbox is seen to hold leaves a window with no boundary. The suite is one local test run.
4. **Delete Rein and use Claude Code alone** — rejected: the ledger, observed acceptance, the record and the role lanes do not exist there.

### Constraints driving this decision
- The pre-push hook refuses a tip without a green `rein ci run` row, so the batch cannot be pushed early; the work is on one disk until E-470.
- One run at the end finds failures late. They are harder to place than failures found per task; the one-commit-per-task rule is what keeps them placeable.

### Impact
- Unlocks: E-467 to E-470, P-53. Amends E-457 to E-466.
- Risk if wrong: something deleted was in use. Tag v0.5.0 holds everything, and each task is one commit.

### Rollback
Before E-470 merges, delete the `lean-core` branch. After, revert the merge commit; v0.5.0 is the last tag with the full framework.

---

## D-171 — Pane mode stays the only mode; model routing by tier comes after the batch; rein-app's value is reviewed after the strip

**Date**: 2026-11-23
**Task**: P-54, P-55
**Decision**: The operator ruled three things: Rein keeps the two-pane mode and no solo mode is built; tier-based model routing is added after E-470; after the strip, rein-app is reviewed for what it gives that Claude Code does not.

### Why needed
The operator asked whether two panes are needed, how to lower cost, and whether rein-app is still needed once Rein is small. The answers change what is built after the batch, so they are recorded.

### Rulings
1. **Pane mode is the only mode.** No solo settings file, rulefile or command path is built. The independent planner and the enforced lane are what Rein adds to the platform; a single session with plan mode is available to the operator without any Rein work.
2. **Model routing by tier, after E-470** (P-54). Start with Tier 1 only: a cheaper model builds it, by delegation to a subagent with a set model. Tier 3 and planning never route down. A task that fails acceptance once on the cheaper model goes to the stronger one. Tier 2 is ruled after a few weeks of Tier 1 results. A cost baseline (one ordinary Tier 2 task, usage by session) is taken first.
3. **rein-app is reviewed after the strip** (P-55): a feature-by-feature comparison with what Claude Code ships, ending in a keep and cut list. Until then the batch does not change the waiting signal or `docs/app-contract.md` (D-170 r4), and the two open asks of `rein-app/plans/rein-desk-request.md` (the summary of the ask with an answer path; the operator-owed record) stay unruled.

### Alternatives considered
1. **Build solo mode now** — rejected by the operator: a second mode to maintain right after the strip, and it gives up the planner and the lane.
2. **Route models now, inside the batch** — rejected: no baseline to compare against, and the batch should not grow.
3. **Stop rein-app's work now** — not ruled: nothing has been compared yet.

### Impact
- Unlocks: P-54, P-55, both after E-470. The batch is unchanged.
- Risk if wrong: Tier 1 work on a cheaper model fails more often than it saves; ruling 2's escalation and the Tier 1 limit bound it.

### Rollback
Routing is one setting per tier; remove it. Rulings 1 and 3 build nothing.

---

## D-172 — Review of the lean-core batch as built: accepted with three fixes; F3 closed by moving the Architect's working directory; one re-probe round; one pull request and one CI run for everything

**Date**: 2026-11-24
**Task**: E-457 to E-470 (review of the handoff of 2026-11-24 01:26 UTC, `plans/lean-core-batch-notes.md`, `.ai/SECURITY.md` "lean-core security round")
**Decision**: The batch is accepted as built except where the rulings below order a change; the Architect's lane hole F3 is closed before the text gate is deleted; the stack of pull request #68 and the batch reach main as one pull request with one CI run.

### Why needed
The Engineer built eleven of twelve batch tasks overnight. E-463 (delete the text gate) was refused by the permission classifier in its session, and so was `bash install-rein.sh`. The one security round ended SEC_BLOCKED with F1 to F3 gating; F1, F2 and F5 are fixed and not re-tested. A further round is the Architect's to order (D-164 r6). The batch notes list eleven open questions.

### What was checked
The fix commit 5dfd82b was read. F1: `roleModel` throws on anything that is not a model name, and `resolve-launch` refuses an argv element holding a line break. F2: the push check excludes only the remote sha git supplies and the bases recorded in the ledger, runs git with replace objects and grafts off, and the role file write-denies `refs/remotes`, `refs/replace`, `packed-refs` and `info`. Both follow the fix direction of the round. Nothing was run by the Architect.

### Rulings — security
1. **F1 and F2 are accepted as fixed, pending the re-probe of ruling 4.**
2. **F3 (a file the Architect plants at the project root runs in the Engineer's lane) is closed in E-462, by the first of these that the probe shows to work:**
   a. Start the Architect's session with its working directory at `<project>/.ai`. The sandbox makes the working directory writable and nothing else by default, so the project root needs no deny list; `plans/` and `.git` stay on the write-allow list with the denials of F2. The probe must show, in one Architect session: a write to a new top-level name fails; `.ai/`, `plans/` and a commit work; the rulefile, the plugin and the state server are loaded.
   b. If (a) fails on any of those, keep today's launch and add a detective control: the Engineer's session start and `rein handoff` print `[LANE_STRAY]` with every top-level entry that is untracked or ignored and absent from the list recorded at the Engineer's last commit. F3 is then an accepted residual in T-SANDBOXLANE-001, named as such in docs/role-sandbox.md.
   The Engineer picks by the probe and records which. No ruling is needed between.
3. **F4: every project keeps a secret check at commit.** `hooks/pre-commit.sh` runs the `secret` class of publish-scan in every Rein project, with or without `.ai/publish.json`. A leaked credential is an accident, not an attack, and the check is a few lines. This is part of E-467.
4. **One re-probe round, no discovery** (the shape of D-168 r2 to r4). After rulings 2 and 3 are built, `security_engineer` re-runs the payloads of F1, F2 and F3 and the F4 probe, and each is a case in `tests/suites/sandbox_escape_test.sh`. SEC_CLEARED if all resist. A new finding is recorded in T-SANDBOXLANE-001 and does not gate unless it is P0. There is no further round.
5. **F5, F6, F7**: F5 is accepted as fixed. F6: CAPABILITIES.md drops the `~/.rein/*.sqlite` write; the sandbox is the rule. F7: `.bashrc` and `.gitconfig` at the root go into `.gitignore` and the template.
6. **A case that depends on the model making a call reports UNKNOWN, never FAIL or PASS**, and is repeated once. The suite passes with no FAIL and no UNKNOWN. It runs on the operator's machine (E-470 and each release), not in hosted CI: it needs a login.

### Rulings — E-463, install, CI
7. **E-463 is built only on the operator's word in the Engineer's own pane, and only after ruling 4 returns SEC_CLEARED.** The classifier's refusal is not worked around by either role. D-169 r2 stands as the operator's intent; the go at the moment of deletion is theirs.
8. **`bash install-rein.sh` is the operator's act**, now and after the strip: the Engineer's sandbox write-denies `~/.rein`, and that is the boundary working. `rein sync` in a role pane cannot write `.claude/`; the operator runs it. docs/install.md says so.
9. **One pull request, one CI run.** D-170 r11 is withdrawn: the operator stopped #68's CI. `lean-core` contains the whole stack, so #68 is closed unmerged and `lean-core` is the one pull request. Its merge commit is the commit rein-app waits for. CI runs once, on the operator's word, after E-463 (or after the operator says E-463 waits).
10. **Order from here**: E-462 and E-467 fixes (rulings 2, 3, 5) with rulings 11 to 22; the re-probe; the operator's go for E-463; E-463; then the operator's sitting: `rein ci run`, `bash install-rein.sh`, restart; then `reviewer` again for E-460, E-466 and E-469 only, `critic_acceptance` per task, the pull request, the merge.

### Rulings — the notes' open questions
11. **Session bytes (5313 against 4096)**: CLAUDE.md becomes role-neutral, one short paragraph that says roles start with `rein pane`. It imports no rulefile. The appended rulefile carries the role.
12. **TASKS.md (110 KB against 80 KB)**: each line of the view is cut at 300 characters; `rein task show <id>` prints the full text. The Architect's P-51 closes the overtaken tasks.
13. **The `rein task show` clause** is checked with E-427.
14. **`archive_done_tasks` is retired.** A rotation that removes stamps the DONE checks read is a defect.
15. **The brief's next five tasks**: the role's OPEN tasks, highest id first.
16. **Hook lines**: the target becomes 950. `post-commit.sh` carries the lane ledger, which is part of the new boundary; the first number was set before that existed.
17. **The eval harness is deleted**, with the repository-root `.claude-plugin/plugin.json` that shares the plugin's name.
18. **The delta channel is retired**: `rein handoff` carries what changed. The unread-deltas view goes.
19. **The tracked `.claude/agents` and `.claude/skills` copies are untracked**, and the suites that compare them read `src/`.
20. **docs/assets is outside the E-468 grep.** The demo is recorded again at the next release, by the operator.
21. **The documentation states what was measured**: the sandbox on Linux and WSL2. macOS is named as not measured.
22. **Ratified as built**: review checked at close, not at commit (D-170 r9 over the E-464 clause); `release-manager` asks for `[REVIEW_PASS]`; `blueprint-writer` kept; `rein start` refuses without the sandbox as `rein pane` does (change the warning to a refusal); `src/claude/CLAUDE.md` is deleted; `.ai/blueprints/mcp.md` is a generated view from now and the Engineer regenerates it; tests that create role folders use a scratch Rein home.

### Alternatives considered
1. **Accept F3 as a residual now** — rejected while option 2a is one probe away: the text gate being deleted is today's only cover for that route.
2. **A full second discovery round** — rejected (D-164 r6, D-167): rounds that discover do not end.
3. **Merge #68 first, then the batch** — rejected: two CI runs, against the operator's order.
4. **Ask the Engineer to retry the deletion or the install another way** — rejected: that would be working past a refusal.

### Impact
- Unlocks: the close of E-458 to E-470.
- Risk if wrong: option 2a changes where the Architect's session runs, and path habits in the rulefile break. The probe in ruling 2 is the check, and 2b is the fallback.

### Rollback
Each ruling is a change inside one task's commit or a follow-up commit on `lean-core`; the branch is not on origin. Ruling 2a is one launch setting.

### Addendum 1 (2026-11-24) — the re-probe is accepted; F8 is a reported residual
23. **The re-probe of r4 is accepted**: SEC_CLEARED at ff7cc71, escape suite 42 PASS, 0 FAIL, 0 UNKNOWN; F3 closed by r2a (the Architect starts in `<project>/.ai`). The security rounds for the batch are over. E-463 waits only on the operator's word (r7).
24. **F8** (a test runner with default discovery collects an Architect-written `plans/*.test.mjs` and runs it in the Engineer's lane) **is an accepted residual with a report.** The Architect's lane is inside the project by design, so a tool the Engineer points at the whole tree reads it. The control is detective and small: the Engineer's session start and `rein handoff` print `[LANE_CODE]` with every file under `.ai/` and `plans/`, tracked or not, whose extension is not one of `.md .json .txt .yml .yaml .tsv .sqlite .log` (and sqlite's `-wal`, `-shm`). docs/role-sandbox.md names the residual and says to point a test runner at its test directories. This is part of E-462; no review round follows it. T-SANDBOXLANE-001 keeps F8 as accepted.
25. **`[LANE_CODE]` is quiet on a clean project** (same day): a notice that always fires is not read. Exempt by exact name `.ai/.gitignore` and `.ai/.last-import-blob`, which Rein writes itself. Add the extensions `.svg .html .png .gif .jpg .pdf`: no test runner or build tool loads them from a directory it was not pointed at.

### Addendum 2 (2026-11-24) — the seatbelt lives in `src/shared/`
26. **The seatbelt moves to `src/shared/seatbelt.mjs`; `src/mcp/safe-exec-mcp/` is deleted.** Three clauses could not all hold: E-463 clause 1 counts lines under `src/mcp/safe-exec-mcp/`, E-467 clause 1 lists only `shared` and `task-synchronizer-mcp` under `src/mcp`, and E-468's grep forbids `safe-exec` in CONTRIBUTING.md and docs/. The file is no MCP server, so the directory name is the wrong one.
   a. E-463 clause 1 now reads `wc -l src/shared/seatbelt.mjs`. E-467 clause 1 and E-468's grep stand as written.
   b. The fitness row `command_text_lines` counts that one file, not `src/shared/`.
   c. The installed copy is `~/.rein/shared/seatbelt.mjs`. `hooks/pre-tool-use.sh`, `install-rein.sh`, CONTRIBUTING.md and docs/gates-and-review.md name the new path. `~/.rein/mcp/safe-exec-mcp/` is a legacy artefact that `rein clean` removes.
   d. The locator cases in `tests/suites/locator_policy_test.sh` keep every case, at the new path.
   e. No extra security round: the move is inside E-463, and E-470's one round over the branch diff reads it.

### Addendum 3 (2026-11-24) — four tasks that named the deleted gate
27. **E-394, E-395, E-410 and P-52 are closed as superseded by D-169, not implemented** (the E-463 clause asked for a ruling on each).
   a. **E-394** (doctor reads `disableAllHooks` from every settings layer): closed. It was a P3 finding from when hooks held the role boundary. The sandbox holds it now (D-169 r2, r5); a session with hooks off loses the brief and the seatbelt's advice, and the operator sees a missing brief at once. The doctor's existing check of the project file stays.
   b. **E-395** (doctor exits non-zero on `[SAFE_EXEC_BROKEN]` and `[GATE_DEP_MISSING]`): closed. Both lines went with the gate.
   c. **E-410** (`rein incident` as an allowlisted install-tree writer): closed. The allowlist went with the gate, and E-467 removed the `rein-incident` skill.
   d. **P-52** (first control review from `rein gate ledger`): closed. The ledger went with the gate. The controls left are the keep list of D-170, which the operator ruled by hand.

### Addendum 4 (2026-11-24) — telemetry and the incident tracker leave in a follow-up task
28. **The removal of telemetry and the incident tracker (D-170 r5) moves out of E-467 into its own task, on the operator's choice.** The batch notes kept them because the command gate used them; the gate is gone, so D-170 r5 applies again. The removal is about 15 files and a rewrite of the test runner's isolation guard, which is too much for a fix commit on a branch whose stamps bind to HEAD.
   a. E-467's review and acceptance read "telemetry and insights, the incident tracker" as moved to the new task. Their presence at the batch tip is not a FAIL of E-467.
   b. The new task removes `src/shared/telemetry.mjs`, the recording half of `src/shared/mcp-telemetry.mjs`, `src/shared/incident-append.mjs`, the incident writer in the hooks, and the tests of each. The build stamp that `rein doctor` reads for a stale server stays.
   c. The test runner keeps a guard that no test writes under the operator's `~/.rein`; it stops naming telemetry.
   d. It is Tier 3 (hooks and the install list) and it lands before v0.6.0: D-173 r2 gains it between #69 and the bump, so the release is the lean core as D-170 ruled it and the CHANGELOG lists one removal, not two.

---

## D-173 — The lean core is released as v0.6.0 after pull request #69 merges; the operator creates the tag

**Date**: 2026-11-24
**Task**: the release task registered with this entry (after E-470)
**Decision**: On the operator's order of 2026-11-24, the lean-core batch is published as v0.6.0, the second signed release, by the path v0.5.0 took (D-156 r5, r6).

### Why needed
`package.json` says 0.5.0 on `main` and on `lean-core`, and the batch sits under `[Unreleased]` in CHANGELOG.md. E-470 forbids a tag and a version. Without a release, GitHub shows 0.5.0 for a tree that has lost most of what 0.5.0 had.

### Rulings
1. **The number is 0.6.0.** Below 1.0.0 a breaking change raises the minor number. The batch removes commands, agents, skills, MCP servers and the command gate, so it is breaking and the CHANGELOG section carries a BREAKING list.
2. **Order**: #69 merges and E-470 closes; then one pull request with the bump and the CHANGELOG; then the operator's tag `v0.6.0` on that merge commit; then `release.yml` publishes; then the Engineer verifies the published assets.
3. **The operator creates and pushes the tag.** No role creates it, reads the release key, or signs with any key but the throwaway fixture (D-156 r6).
4. **The escape suite runs on the operator's machine at the commit to be tagged** (D-172 r6). PASS with 0 FAIL and 0 UNKNOWN, or no tag.
5. **The demo recording** (D-172 r20) is the operator's and does not hold the release. Until it is recorded again, README keeps the sentence that says the demo shows v0.5.0.
6. **The task is Tier 2.** It changes no signing code and no workflow: it runs an unchanged release path. A change to `release.yml`, the release scripts or the key makes it Tier 3.
7. **rein-app** gets the release URL, the tarball sha256 and the tagged commit from the closing handoff. Whether it follows 0.6.0 is part of P-55.

### Alternatives rejected
1. **1.0.0** — rejected: the lean core has not run a single ordinary task on `main` yet.
2. **0.5.1** — rejected: a patch number for a release that removes most of the product misleads.
3. **Bump inside #69** — rejected: E-470's text forbids it, and the branch's stamps bind to HEAD, so one more commit voids them all.

### Rollback
Before the tag: revert the bump pull request. After the tag: `gh release delete v0.6.0`, delete the tag (the operator), and v0.5.0 stays the latest signed release.

### Addendum 1 (2026-11-25) — v0.6.0 is released; the git tag is a plain tag
8. **v0.6.0 is accepted as released**: tag on 55ff424 (the merge of #72), tarball sha256 `8d51459b…2706fa7`, three assets, `rein release verify` exit 0, escape suite 42 PASS with 0 FAIL and 0 UNKNOWN at 444e3c9.
9. **"The signed tag" in E-472 was the Architect's loose wording.** No decision asks for a signed git tag: D-156 and r3 say the operator creates and pushes the tag. The signature of a release is the minisign signature on the tarball, made by `release.yml` and checked by `rein release verify`. `v0.6.0` is a plain tag, as `v0.5.0` is, and that is accepted. A signed git tag would need an operator key that is not set up and would add nothing an installer checks. It is not built.
10. **The escape suite's case C25 gave UNKNOWN once in two runs**, because the model made no call. D-172 r6 stands: the suite is run again. If it happens at the next release too, the case gets a task.

---

## D-174 — The open tasks after the strip: 43 closed as overtaken, 9 closed as built, one waits on its acceptance run; the CI planner goes; `rein handoff` writes its own heading

**Date**: 2026-11-24
**Task**: P-51; the Engineer's handoff of 2026-11-24 15:09 UTC (merge 82f9521); E-450 to E-452 (held by D-170 r14)
**Decision**: Every open task written before the lean core is ruled here in one pass: closed as overtaken by a named decision, closed as built, or kept.

### Why needed
Pull request #69 merged as 82f9521 and 62 tasks were still open. `rein doctor --fitness` fails its Self-policing row: 26 open tasks name the command gate that E-463 deleted. The stack tasks E-428 to E-454 reached main through #69 without being closed. P-51 has waited since D-159, and D-170 r14 held E-450 to E-452 for a ruling after E-470.

### What was checked
Read by the Architect on main at d7d6023: the task texts in state; `git ls-files src hooks`; `src/shared/completion-gates.mjs` (the floors); the stamps recorded for the stack tasks; `git grep` for each surviving task's test rows; `src/shared/publish-scan.mjs` (the home-path rule and `EXEMPT_FILES`); the six unmerged local branches against main. Nothing was run except those reads.

### Rulings
1. **Closed as overtaken, with `superseded_by`.** The product was never built, or was built and then deleted.
   a. **D-123** (open source replaces the commercial licence): E-356, E-357, E-359, E-360, E-361, E-367, E-368, E-369, P-46.
   b. **D-129** (public development from day one; no mirror, no two-repository loop): E-373, E-375, E-376, E-377, P-47, P-48. The releases they planned were made by another path (D-133, D-156).
   c. **D-131** (the public line starts at v0.4.0): E-334. There is no v4.1.0 to release, and `docs/team-mode.md` exists.
   d. **D-170** (r2, r5): E-337 (CI wrappers for two more hosts: one operator, one host), E-381 (`orchestrator-mcp` is gone; `rein review` replaced `run_review`), E-387 (the suites it measured were cut to 31 and a full local run is 293 s), E-411 (the memory palace is gone), E-437 (the `rein-migration` skill is gone).
   e. **D-169** (r2, r9): E-432 and E-404 (never built; the command gate and its parser are gone); E-443 (the `test_lines` ratchet is retired); and the gate work that was built, accepted and then deleted by E-463: E-353, E-393, E-438, E-439, E-440, E-441, E-442, E-445, E-446, E-447, E-453, E-454. Tag v0.5.0 and the stack commits hold it.
   f. **D-172** (r6, r21): E-392. The operator's machine is WSL2, and every release runs `rein ci run` and the escape suite there (D-173 r4). A hosted leg cannot run the sandbox at all: the hosted runner's `bwrap` has no user namespace.
   g. **This decision**: E-380, E-403, E-449, E-450, E-451, E-452 (rulings 4 to 6).
2. **Closed as built, on main through 82f9521**: E-428, E-429, E-430, E-431, E-433, E-434, E-435, E-436, E-444. Each is at or below both floors (`ACCEPT_GATE_FLOOR` 444, `REVIEW_GATE_FLOOR` 457), was reviewed by the critics at commit time, and has its test rows on main, where hosted CI was 18 of 18 green and the local run passed. D-159 addendum 2 r2 already rules that such a task closes without an acceptance stamp. E-457's sentence "closes only a task whose acceptance is recorded" does not reach below the floor.
3. **E-448 stays open for one `critic_acceptance` run on main.** It is above the acceptance floor, its product (the machine-local refusal at commit) is kept, and every clause of its Acceptance can still be observed. The Engineer dispatches the run and closes the task with `rein done`. It is below the review floor, so no reviewer run.
4. **E-450, E-451 and E-452 are not built, and the planner E-449 built is removed.** D-166 planned the CI level from the diff because a run was long and ran for every task. Now CI runs once per batch on the operator's word (D-170 r1) and a full local run takes under five minutes. `rein ci plan` prints a plan that no command obeys. The removal is a new task and lands before v0.6.0, so the release notes list it once.
5. **E-380 is closed without a replacement.** Checked: `HOME_RE` matches `/Users/<name>` inside `/mnt/c/Users/<name>`, the form WSL2 writes. What is left open is a backslash Windows path, a look-alike letter in a name, and an address inside a URL. These are named here as accepted residuals of the privacy scan. Its Acceptance also asks for a critic that no longer exists.
6. **E-403 is closed.** Parsers for seven media formats are not bones (D-170 r2). `docs/assets/demo.gif` keeps its one entry in `EXEMPT_FILES`; its source, `demo.cast`, is scanned in full. Any other binary is still scanned by printable runs.
7. **`rein handoff` writes the heading.** The command appends the entry file as it is. Two entries of 2026-11-24 came without the `## Handoff — <time> UTC` line, so the session brief named an older handoff as the last one. The command knows the time and both roles; it writes the separator, the heading and the `**From**` line, and refuses an entry that brings its own heading. The Architect repaired the two entries in COMM.md by hand. New task.
8. **The two new tasks ride E-473's branch and pull request**, one commit each, with review and acceptance run once at the tip for all three (stamps bind to HEAD). E-473's "one pull request" now means that shared one. Order: E-473, the planner removal, the handoff heading, then E-472.
9. **Open pull requests.** #49, #50, #23 and #26 are closed unmerged by the Engineer: the work is on main, or its task is closed by ruling 1. For #49 and #50 the Engineer first reads the commits on the remote head that the local branch lacks, and names anything not on main in the handoff instead of closing. #70 (Dependabot) is merged on green CI under D-169 r1.
10. **The six unmerged local branches are the operator's to delete.** Checked: `e-398`, `e-413` and `e-414` hold work that reached main by squash (PR #31); `e-409-foreign-home` likewise (PR #33) plus records that are on main (D-142); `e-410-wip` is the parked work of a task closed by D-172 r27; `upgrade/audit-fix-2026-11-02` changes only `.ai/`, and its decisions D-143 to D-147 are on main. Nothing on them is needed. Until they are deleted the Waiting row of the scorecard fails.
11. **Kept as they are**: E-472, E-473, P-43, P-53, P-54, P-55. P-51 closes with this entry.

### Alternatives considered
1. **Run `critic_acceptance` on main for every surviving stack task** — rejected: nine agent runs against texts that name removed critics and budgets, for tasks the existing floor already exempts.
2. **Close the built tasks with `superseded_by`** — rejected by D-159 addendum 2: a task that was implemented and kept is not superseded.
3. **Keep `rein ci plan` as a report** — rejected: a command whose output nothing reads is the kind of part D-170 removed.
4. **Rewrite E-380 as a smaller task** — rejected: the one form the operator's machine produces is already matched.

### Impact
- Open tasks go from 62 to 9: E-448, E-472, E-473, the two new tasks, P-43, P-53, P-54, P-55.
- The Self-policing row should pass once E-472 closes (its text names the gate it describes in the CHANGELOG).
- Risk if wrong: a closed task named something still wanted. Each closure names its decision, and a task is one `add_task` away.

### Rollback
Reopen a task with `update_task_status` and `reopen: true`. The planner is restored by reverting its one commit.

### Addendum 1 (2026-11-24) — E-473: three files may still say "telemetry"; the release layout is not changed
12. **E-473's first Acceptance clause now reads**: `git grep -il "telemetry" -- src hooks install-rein.sh` prints nothing except `src/config/legacy-artefacts.json`, `src/bin/rein`, `src/copilot/COPILOT.md` and `src/shared/release-layout.mjs`. In the last three the word may appear only as ruled here; any other use in them is a FAIL.
   a. `src/bin/rein`: the `gh copilot config set telemetry false` line and its echo stay. They switch off another product's telemetry, which protects the operator. The two comments that name Rein's telemetry (near lines 4197 and 5510) are reworded.
   b. `src/copilot/COPILOT.md`: the sentence telling Copilot not to suggest telemetry stays. It is guidance about the operator's code.
   c. `src/shared/release-layout.mjs`: `telemetry.sqlite` and `incidents.ndjson` stay in `OPERATOR_OWNED`, and `tests/fixtures/release/layout-v1.json` is not changed. The list says what an upgrade never deletes, and it already keeps the names of other removed parts (`memory/`, `INSIGHTS.md`, `gate-override.json`). An operator's old files are theirs until they run `rein clean`. The pinned fixture is what rein-app tests against, and a removal that changes no installer action is not worth a contract change.
13. **E-473's clause `git ls-files | grep -c "incident"` now reads** `git ls-files -- src hooks tests install-rein.sh docs | grep -c "incident"` and prints 0. The two files it found, `.ai/blueprints/automated-incident-response.md` and `.ai/blueprints/incident-tracker.md`, are the record of a removed part and stay, like the other blueprints of removed parts. The clause was written about code. Which old blueprints are archived is ruled with P-53, for all of them at once.
14. **E-474's first Acceptance clause excepts `src/config/legacy-artefacts.json`.** The command prints nothing except the one entry `retired-shared-ci-plan` in that file. The entry is right: it is how `rein clean` removes the installed copy of the module, as for every module E-473 removed.
15. **Pull request #50 is closed unmerged.** Its one commit that main lacks, fd1696b, is a review stamp for E-429 in `.ai/` only. E-429 is closed under r2 and needs no stamp. This completes r9.

### Addendum 2 (2026-11-24) — E-473: one re-probe of the test guard, no discovery; its residuals are accepted
The security round on E-473 ended SEC_BLOCKED twice, on the test runner's guard that reports a write under the operator's `~/.rein` (T-REINGUARD-001). Both rounds found real misses and both were fixed (1beb950, 60cc6e5). A further round is the Architect's to order (D-164 r6).
16. **What the guard is for.** It catches a test that writes into the real `~/.rein` by accident. The tests are the project's own code. In the Engineer's lane the sandbox already write-denies `~/.rein` (D-172 r8), so the guard matters on the operator's own `rein ci run`. It is a detective check against a mistake, not a boundary against an attacker, and it is judged as that.
17. **One re-probe round at 60cc6e5, no discovery** (the shape of D-168 r2 to r4 and D-172 r4). `security_engineer` re-runs the payloads of F-E473-1, F-E473-4 and F-E473-5 and nothing else. SEC_CLEARED if all are seen by the guard. A new finding is recorded in T-REINGUARD-001 and does not gate unless it is P0. There is no fourth round.
18. **Accepted residuals, named in T-REINGUARD-001**: a deletion under `~/.rein`; an overwrite of an existing `roles/<project>` settings or MCP file; a write under the left-out live paths (`run/`, `ci/`, `trash/`, `clean.log`, the top-level SQLite stores). Reason for the `roles/` case: a test would have to name the operator's real project folder to hit it, tests that create role folders use a scratch Rein home (D-172 r22), and `rein pane` rewrites both files at every launch. Whether a running session re-reads its `--settings` file was not measured; the ruling assumes it does and stands either way.
19. **A run that the guard fails because the operator installed, or opened a pane on a new project, during it is repeated.** The message names the path, and that is enough. No exemption is built for it.
20. **The three harness_isolation rows that need a real tmux server** (E-240.04a, E-240.04b, E-254.T1c) are judged on the operator's `rein ci run`, not in the Engineer's sandbox.

### Addendum 3 (2026-11-24) — E-475: the count clause was wrong; it is restated
21. **E-475's second Acceptance clause now reads**: after one real `rein handoff` in this repository, the last `## Handoff — ` line in `.ai/COMM.md` carries the time in that commit's message, and the heading count in COMM.md plus the headings that commit moved to `.ai/archive/` is one higher than before. The Architect wrote the first form without reading that `rein handoff` archives before it commits and COMM.md keeps ten entries, so at the cap the count cannot rise. The handoff of 18:58 UTC (34011cf) is a valid observation: 10 before, 10 after, one section archived.
22. **The text of Addendum 1 (r12 to r15) is the Architect's as committed in c60a02a.** It rode the Engineer's handoff commit because `rein handoff` commits every changed `.ai/` path (D-147 r1). That is the designed route, not a lane breach.

### Addendum 4 (2026-11-24) — Stamps taken on a branch that lacked main: carried once by the Architect; from now the branch holds main before the last stamps
Pull request #71 merged as 27ebc09. `rein done` refuses E-473, E-474 and E-475: their stamps are at 47e7e15 and e97a72d, and the merge commit differs from those outside `.ai/`, because the branch did not hold #70 (44b0146), which main already had.
23. **The seven stamps are carried to main by the Architect, once.** Checked by the Architect: `git diff 47e7e15 27ebc09 -- . ':(exclude).ai'` is four workflow files, 7 lines each way; its patch-id equals that of the diff main brought in (`merge-base..44b0146`) and that of `0f60282..27ebc09`. So the merge added nothing of its own, and the code the agents read is the code on main. The integrated tree was checked by CI: hosted 18 of 18 and local `rein ci run` green at 27ebc09. The Architect records REVIEW_PASS and ACCEPT_PASS for the three tasks and SEC_CLEARED for E-473 with the agent named `architect (carried, D-174 r23)` and the original sha in the summary. No agent is run again; r17's "no fourth round" stands.
24. **This is not a route.** A carried stamp needs a ruling that names the two commits and the check, and only the Architect records it. The residual of D-159 addendum 2 r7 (a stamp is not tied to a dispatch) is what makes it possible; it is used here in the open.
25. **From now: the branch holds `origin/main` before the last stamps.** Order for a pull request: bring the branch up to date with main (merge or rebase); the operator's `rein ci run`; the stamps at that tip; `.ai/`-only commits after; merge at once. The merge commit then differs from the stamped tip in `.ai/` only and the existing rule covers it. If main moves outside `.ai/` between the stamps and the merge, the Engineer says so in a handoff before merging.
26. **The gate is not changed** (the Engineer's option b). One operator and one bot write to main, so r25 costs nothing and a merge-aware stamp rule is code in the DONE gate that would rarely run. If r25 fails twice, option b becomes a task.

### Addendum 5 (2026-11-25) — After v0.6.0: `[LANE_CODE]` skips what is not a file; a bot commit is trusted by hand; the blueprints stay in place
27. **`[LANE_CODE]` reports regular files and symbolic links only** (E-476). Seen in the Architect's pane: the 17 entries it reports at every handoff are character devices (`1, 3`, owner `nobody`) that the platform's sandbox puts in the working directory as placeholders for paths it protects. No test runner loads a device. D-172 r25 asked for a notice that is quiet on a clean project; this is the same ruling for a case it did not know. A symbolic link is still reported, whatever it points at.
28. **A commit made on GitHub is trusted in the lane ledger by hand, after asking the remote** (E-476 documents it). A Dependabot merge reaches the clone by a pull, so no lane recorded it, and the push of a branch cut from it is refused. The Engineer confirms the commit is an ancestor of what `git ls-remote origin main` answers, then records it with the ledger's `trust` command. A local `origin/main` ref is not the proof (D-172 r1, F2). No automatic trust is built: it would put a network call and a new trust rule into the push check to save one command a few times a month.
29. **No blueprint is moved or deleted** (the question r13 left for P-53). `.ai/architect.md` §9 lists each as current, not re-read, or historical. Decisions cite blueprints by path, and git holds them either way.
30. **E-476's unit row for "a character device" may use a FIFO made with `mkfifo`**, since a test cannot create a device without root. The clause run in the Architect's pane is the observation for the device itself.

---

## D-175 — `rein handoff` works where `.ai/` is gitignored: the entry is written, the commit is skipped

**Date**: 2026-11-25
**Task**: the task registered with this entry (amends D-104 r2 and r4)
**Decision**: On the operator's order of 2026-11-25, a project that ignores `.ai/` keeps its handoffs on disk only: `rein handoff` appends the entry to `COMM.md`, makes no commit, and prints the wake line.

### Why needed
In the operator's project `em-locize`, line 46 of the project `.gitignore` ignores the whole `.ai/` directory. `rein handoff` refused with `[COMM_IGNORED]` and told the Architect to run `rein sync`, which does not and should not edit the project's own `.gitignore`. The Architect there could not record a handoff and woke the Engineer with a direct message that pointed at a loose entry file. D-104 made the refusal for a clone that had not been synced yet. It did not foresee a project where keeping Rein's records out of the repository is the owner's choice.

### Rulings
1. **`rein handoff` never refuses because `COMM.md` is ignored.** When `git check-ignore -q .ai/COMM.md` succeeds, the command appends the entry with its heading, runs the archive step, makes no commit and no `git add`, and exits 0. It never adds with `-f` (D-104 r2 stands on that).
2. **The wake line says so.** It ends `Details: .ai/COMM.md handoff <time> (not committed: .ai/ is gitignored here).` in place of the commit sha. One note line follows: `[COMM_LOCAL] .ai/COMM.md is gitignored here; the handoff is on this disk only`.
3. **Both roles read the same disk**, so the handoff still reaches the other role. What is lost is the history and a second clone, and that is the owner's choice. The session-start line `[COMM_IGNORED] … a handoff never reaches the other role` is false for such a project and is not printed there. `rein doctor` prints one line that is not a warning: `.ai/ records are local only (gitignored)`.
4. **Which case is which.** If the project's ignore rules cover the whole `.ai/` directory (`git check-ignore -q .ai/` succeeds), it is the owner's choice: rulings 1 to 3, quiet. If only `COMM.md` is ignored, by a leftover line in `.ai/.gitignore`, `rein sync` still removes that line and doctor still warns `[COMM_IGNORED]`; the handoff is written without a commit all the same (ruling 1).
5. **A project that tracks `.ai/` is unchanged**: D-104 stands. The entry is committed with every changed `.ai/` path before the wake.
6. **Not changed here**: the other commands. `rein done` and `rein decide` make no commit. The DONE gates read stamps by commit sha of the project's code, which does not depend on `.ai/` being tracked.

### Alternatives considered
1. **Tell the owner to track `.ai/`** — rejected by the operator: some repositories are not theirs to fill with Rein's records.
2. **`git add -f`** — rejected: it overrides the owner's ignore rule, and D-104 r2 already forbids it.
3. **Keep the refusal and document the loose entry file** — rejected: the record then lives outside `COMM.md` and the brief's "last handoff" is wrong.

### Impact
- Unlocks: Rein in a repository that does not carry `.ai/`.
- Risk if wrong: a clone that should track `COMM.md` but ignores it by mistake now hands off without a commit. Ruling 4 keeps the doctor warning for that case, and the wake line says "not committed" every time.

### Rollback
Revert the task's one commit; the refusal returns.

---

## D-176 — Direction after the strip: Rein is the proof layer; the platform is reused for everything else; acceptance replay is built first

**Date**: 2026-11-25
**Task**: the three E-## tasks and the P-## task registered with this entry; P-55 (replaced); `.ai/blueprints/acceptance-replay.md`
**Decision**: Rein grows only where it proves agent work (what was ordered, why, and the observed evidence that it is done and still true); anything the platform already ships is reused and not rebuilt; the first new feature is acceptance replay.

### Why needed
The strip is released as v0.6.0 (D-170, D-173). The operator asked on 2026-11-25 which direction Rein takes now, and gave the rules: do not copy features of Claude Code or of other existing tools; reuse what exists so that Rein does not maintain it; put the work into what is unique. The Architect proposed the direction below and the operator agreed the same day.

### The operator's rules
1. **No copies.** Rein does not build a feature that Claude Code or another existing tool already has.
2. **Reuse before maintain.** Where the platform has a part that does the job, Rein uses it and deletes its own.
3. **Uniqueness.** New work goes into what only Rein has.

### Rulings
4. **The direction.** Of the four things D-170 kept, three are about proof: the ledger, DONE by observed acceptance, and the decision record. The fourth, two roles with enforced lanes, is what makes the proof independent. Rein is the proof layer on top of Claude Code. The platform does the work.
5. **The test for any new task.** Before a blueprint or a task is written, the Architect answers two questions in it: does the platform or an existing tool already do this (then it is reused, rule 2); does it make the proof stronger (if not, it is not built). `acceptance-replay.md` answers both in its Goal section.
6. **Built first: acceptance replay** (`.ai/blueprints/acceptance-replay.md`). A passed task records its repeatable clauses as checks; `rein recheck` runs them at the current commit; a Tier 2 or Tier 3 task closes only when every earlier check holds or was retired by a named decision or task. Three tasks: the check record (Tier 2), `rein recheck` (Tier 3), the gate and the docs (Tier 2).
7. **The replayer is Tier 3.** It runs command text taken from the ledger. D-169 r8 lists what is Tier 3 and ends "nothing else"; this ruling adds that one task, not a class.
8. **Built second, not ordered yet: rulings that are checked.** A ruling may name a check in the same grammar, so that `rein recheck` also reports code that has drifted from a standing decision. It gets its own blueprint after acceptance replay has run for a few weeks.
9. **Built third, not ordered yet: a brief by relevance.** The session brief gives a task the rulings that still stand for the files it touches. Ruled after r8.
10. **The second strip pass is one review.** P-55 asked what rein-app gives that Claude Code does not. The same question is now asked of every part that may overlap with the platform: the `reviewer` agent, the `security_engineer` agent, the skills `rein-debug`, `rein-test` and `release-manager`, the tmux panes with the wake line, rein-app, and model routing by tier (P-54). One Architect task replaces P-55 and writes `plans/reuse-review.md` with a keep, reuse or cut verdict per part, each native equivalent named with the documentation page it was read from. Nothing is removed before that review is ruled.
11. **What stays without review**: the ledger, `critic_acceptance`, the decision record, the role settings files and the sandbox lanes. The platform supplies the sandbox; the split into a planner and a builder with separate write scopes is Rein's.
12. **Not built**: orchestration, memory, dashboards, more agents, more skills. The platform moves faster there than one operator can maintain.
13. **P-54 waits for the review of r10.** If a model setting on a subagent does the routing, P-54 becomes configuration and its E-## task is not written.
14. **Order for the Engineer**: E-477 and E-476 first (both open), then the three tasks of r6 in order, on one branch with one commit each, with review at the tip (D-174 r8's shape). CI on the operator's word (D-170 r1).

### Alternatives considered
1. **Grow orchestration (more roles, parallel builders)** — rejected: the platform ships agents, teams and workflows, and rule 1 forbids the copy.
2. **Stop at the strip and only maintain** — rejected by the operator: the question was where to go.
3. **Start with checked rulings (r8)** — rejected for now: acceptance clauses already exist in command form for every task, so replay needs no new writing habit; rulings do.
4. **Replay by running `critic_acceptance` again on closed tasks** — rejected: an agent run per task per close is slow and costs tokens, and a recorded command gives the same answer in milliseconds.
5. **Do the reuse review before any new feature** — rejected: the review reads documentation and is the Architect's; the Engineer's lane is free now, and acceptance replay touches none of the parts under review except that it keeps `critic_acceptance`, which r11 already keeps.

### Impact
- Unlocks: the three tasks of r6 and the review of r10.
- `architect.md` §1 and §8 name the direction and the new blueprint.
- Risk if wrong: checks turn out noisy (they break for reasons that are not regressions) and closing a task costs retirements. The gate is one commit and the report stays useful without it.

### Rollback
Revert the tasks' commits in reverse order (`acceptance-replay.md` §Rollback Plan); no schema changes. The direction itself builds nothing: a later decision replaces it.

### Addendum 1 (2026-11-25) — E-478 to E-480 as built: one re-probe round for E-479, no discovery; three stamp types are reserved to the command; the differences from the blueprint are ratified
The Engineer's handoff of 19:29 UTC (13b40fd) reports the three tasks built, `[SEC_BLOCKED]` for E-479 at 01677f0 with two findings, and the fix at 4077fe2. A further round is the Architect's to order (D-164 r6). Read by the Architect: the handoff, `.ai/SECURITY.md` §E-479 round, the stat and message of 4077fe2, `UNSAFE_CHAR_RE` in `src/shared/checks.mjs`, and the stamp writes in `src/shared/recheck.mjs`. Nothing was run.
15. **One re-probe round, no discovery** (the shape of D-168 r2 to r4, D-172 r4 and D-174 r17), at the tip that holds r16's commit. `security_engineer` re-runs the payloads of F-E479-1 (the ESC sequence and the U+202E form through `add_stamp`, and the same summary written to the store without `add_stamp`, which the live set must drop) and of F-E479-2 (`setsid sleep` past the limit, `setsid` with endless output past the cap), and one payload for r16. SEC_CLEARED if all are RESISTED. A new finding is recorded in T-RECHECK-001 and does not gate unless it is P0. There is no third round.
16. **`CHECKS_PASS`, `CHECKS_FAIL` and `CHECK_RETIRED` are refused by `add_stamp`** with `[STAMP_RESERVED]` (the handoff's point 4, the reviewer's suggestion). `rein recheck` writes them to the store itself and is not changed. A retirement through `add_stamp` would skip the `--by` check, and a `CHECKS_PASS` through it is one tool call for an agent that wants to pass the gate. The refusal text does not name the command, so E-479's clause on `src/mcp` holds. `CHECK` stays open to `add_stamp`: `critic_acceptance` writes it. One commit on the same branch, one test row in `tests/unit/record-store.test.mjs`. The residual that remains: a session with Bash can write the store directly, as it can for every stamp (D-159 addendum 2 r7).
17. **The dirty-tree rule as built is ratified**: tracked changes outside `.ai/` make the tree dirty; untracked files do not. Accepted residual: a check that reads an untracked file is recorded for a commit that does not hold that file.
18. **The stricter grammar is ratified**: a `CHECK` or `CHECK_RETIRED` stamp carries a `task_id` equal to the `<task>` in its summary, and no control, format or bidi character. `acceptance-replay.md` §Data Model now says both.
19. **A broken check is a P0 in `rein review 2|3`** and nothing is dispatched until it is fixed or retired: ratified. For the operator's own shell the line in `docs/gates-and-review.md` is enough; no prompt and no flag is built.
20. **The size is accepted as measured** (253 lines in the two modules, about 40 in the two it touches). The 250 was a target for the design, not a budget, and no ratchet is made of it (D-169 r9).
21. **Ratified as built**: `--by` resolves a `D-###` through the shared `checkSupersededBy` and a task through state; the REVIEWS line stays literal (`1 checks recorded`); the `CHECKS_PASS` stamps with 0 checks already in this ledger stay, since they are true.
22. **Order**: r16's commit; the branch holds `origin/main` (D-174 r25); the operator's `rein ci run`; then at that tip the re-probe of r15, the reviewer on E-478 to E-480, and `critic_acceptance` on each and on E-476 and E-477; then the five closes. E-480's floor keeps the `[CHECK_GATE]` away from these five.

---

## D-177 — An ERROR run is not a verdict; the acceptance agent reads CI from the record; `[UNAPPROVED_DEP]` looks only at manifests

**Date**: 2026-11-26
**Task**: the three E-## tasks registered with this entry
**Decision**: three small fixes from the Engineer's handoff of 2026-11-26 12:34 UTC (findings 1 and 2), ordered on a new branch after lane-code-quiet merges.

### Why needed
At `a8e798d` the acceptance agent for E-476 ran `rein ci run` inside its sandbox. `git worktree add` failed on the read-only `.git/worktrees`, and an ERROR row (0 ms, nothing tested) became the newest certifying row for that sha. `certifyingRunFor` takes the newest `dirty = 0` row, so `[CI_GATE]` would have refused DONE at a commit the operator's run 157 had passed. In the same round `rein review` printed `[UNAPPROVED_DEP]` for stamp records added to `.ai/state.json`: the pattern matches any added `"key":` line in any file.

### Rulings
1. **An ERROR run is not a verdict.** A run that ends in ERROR tested nothing to its end. For a sha, the newest certifying row with status PASS, FAIL or SKIPPED decides. An ERROR row neither certifies nor hides an older row for the same sha. A later FAIL still overrides an earlier PASS. When ERROR rows are the only rows for a sha, the ancestor rule applies as if there were none, and a refusal names the ERROR run.
2. **The acceptance agent does not run CI.** `critic_acceptance` observes a clause about CI with `rein ci status <sha>` and never runs `rein ci run`. CI runs on the operator's word (D-170 r1); an agent's own run in a sandbox cannot make a worktree and only writes a false row.
3. **`[UNAPPROVED_DEP]` reads manifests only.** The check counts an added `"name":` line only inside the diff section of a `package.json` (at any depth). Other files do not trigger it.
4. **Order.** lane-code-quiet (E-476 to E-480) goes to its pull request as it is; none of the three gates it. The three tasks go on one new branch from `main` after the merge, one commit each, review at the tip.
5. **Not ordered**: findings 3 to 7 of the same handoff. T-RECHECK-001 stays a P3 record; the test notes and the small points are taken with the next task that touches those files.

### Alternatives considered
1. **Delete the ERROR row by hand** — rejected: the ledger is not edited to pass a gate.
2. **Keep `rein ci run` in the agent and fix the sandbox** — rejected: the sandbox limit is the platform's, and the operator's run is the one that counts.

### Rollback
Revert the commit of the task concerned; each of the three is one commit and none changes the store's schema. Reverting ruling 1 brings back the newest-row rule, ruling 2 the agent's old text, ruling 3 the old pattern.

---

## D-178 — D-177 addendum 1 — `fast_tier_seconds` is raised to 18 now and stops being a gate; a SKIPPED row does not hide a verdict where a skip is not accepted

**Date**: 2026-11-26
**Task**: E-481, E-482, E-483 (unblocked); the two E-## tasks registered with this entry
**Decision**: rulings r6 to r10 on the Engineer's handoff of 2026-11-26 14:26 UTC.

### Why needed
Three operator runs at `9ede277` were green in the suite (3732/0/9, leaked 0) and failed on the budget alone: `fast_tier_seconds` measured 13, 13 and 20 against a limit of 12 (best 11 plus 10 %). `main` at `4d6385f` measured 11.55 s. The host load during those runs moved between 3 and 18. D-ruling "E-303 timing ratchet" kept this one timing field as a gate because no spread had been seen; the spread is now on record, 13 to 20 on one commit. The same ruling's reason applies: a ratchet that cannot tell load from regression is noise, and noise trains the operator to re-run until green.
The handoff also notes that a SKIPPED row (the pre-push bypass) after a PASS left `4d6385f` refused at its own sha by the DONE gate. That is the shadowing r1 removed for ERROR.

### Rulings
6. **Raised now.** `rein ci budget set --ruling D-178 fast_tier_seconds=18`. The limit becomes 19. This is an interim value; it may be set again under this ruling if a fast run lowers the best before r7 is merged.
7. **`fast_tier_seconds` is recorded, not ratcheted.** It leaves `RATCHET` in src/mcp/shared/ci-budget.js and joins `full_seconds` and the two memory fields: recorded in every run, never a FAIL. `[BUDGET_DRIFT]` covers it as it covers the other timing fields (latest green run more than 25 % over the median of the last five). `suites` stays a gate at +0. This amends the "E-303 timing ratchet" ruling for this one field.
8. **Not ordered: a task to speed up the pace-setting unit file.** It buys under a second against a swing of seven. If `[BUDGET_DRIFT]` shows a real rise, that is the time to order it.
9. **A SKIPPED row is a bypass, not a verdict on the tree.** Where a skip is not accepted (the DONE gate), the newest PASS or FAIL row for the sha decides and SKIPPED rows are not looked at; with only SKIPPED rows the gate refuses as today and names the skip. Where a skip is accepted (the push gate), nothing changes: the newest of PASS, FAIL and SKIPPED decides. This completes r1.
10. **Order.** The Engineer sets r6, the operator runs `rein ci run` at `9ede277`, E-481 to E-483 close with the stamps of the review round, and the branch goes to its pull request. r7 and r9 are two tasks on the next branch from `main`, one commit each.

### Alternatives considered
1. **Raise to 13 as proposed** — rejected: the limit would be 14, and one of the three runs measured 20.
2. **Add r7 to ci-verdict-fixes as a fourth commit** — rejected: it changes src/ after the review round and makes the three tasks be reviewed again.
3. **Keep the gate with a wider slack** — rejected: the swing is 50 % on one commit; a slack that wide catches nothing.

### Rollback
r6: `rein ci budget set --ruling D-178 fast_tier_seconds=<old>`. r7 and r9: revert the task's commit; each is one commit and neither changes the store's schema.

---

## D-179 — The operator widens the Engineer's sandbox once per project: a profile of named entries in the role dir

**Date**: 2026-11-26
**Task**: E-487, E-488; `.ai/blueprints/sandbox-profile.md`
**Decision**: Rein reads an operator-owned profile, `~/.rein/roles/<project key>/sandbox.engineer.json`, and merges its entries (`domain`, `write`, `exclude`) into the Engineer's settings file at every launch. The operator edits it with `rein sandbox`.

### Why needed
On 2026-11-26 the operator said that in the other projects the Engineer often asks them to type commands it cannot run in the sandbox, and that this is slow and annoying. The sandbox Rein generates is the same in every project: four hosts, the project writable, no command outside. The operator chose a per-project profile over turning the unsandboxed retry back on and over `! <command>` lines.

### Rulings
1. **The profile lives in the role dir**, beside `settings.engineer.json`. Neither role can write there, so only the operator widens the lane. It is not in the project and not in `.ai/` (the Engineer can write both; `.ai/` is gitignored in the operator's job repos, D-175).
2. **Three kinds, and only additions.** `domain` becomes `allowedDomains`, `write` becomes `allowWrite`, `exclude` becomes `excludedCommands`. The profile cannot lift a deny, turn the sandbox off or enable the unsandboxed retry.
3. **An excluded command asks by default.** Each `exclude` entry also becomes a `permissions.ask` rule, so the operator confirms a run with one key. `--no-prompt` removes that per entry and is the operator's choice; the Engineer never proposes it.
4. **Wide forms are refused by shape**, in the CLI and again at every read: a bare wildcard domain, `localhost` or an address with no port; a write path at or above the home directory, in `~/.rein`, the Claude config dir or a key store, or inside the project; an excluded shell, interpreter, package runner, `rein`, `git`, `claude` or `tmux`. The lists are in the blueprint's §Security.
5. **A bad profile never stops a launch and never fails open.** A refused entry is dropped with a line; an unreadable file gives the default sandbox.
6. **The Engineer's rule changes.** On a sandbox limit it gives the operator one `rein sandbox allow …` line with the narrowest entry, or `! <command>` for a command needed once. It does not ask the operator to run the blocked command by hand.
7. **Three platform facts are measured first** (the blueprint's Component 5): an exclusion works under `allowUnsandboxedCommands: false`; an `ask` rule prompts over `allow: Bash`; a write path and a `127.0.0.1:port` entry take effect from the `--settings` file. Each has a ruled fallback.
8. **D-176 r5.** The platform has the settings but no place for them outside the Engineer's lane; Rein adds an input to a file it already writes. It strengthens the proof of the lane: what the Engineer can reach beyond the default is a named, dated entry, where today the command leaves through the operator's hands with no record.
9. **Tier and order.** E-487 (the measurement, the reader, the merge, the CLI) is Tier 3. E-488 (the rule and the docs) is Tier 2. They go on their own branch after E-484 and E-485.
10. **E-486 stands.** If the suite runs in the sandbox from an export, `rein ci run` needs no entry; if not, this repository's own profile takes it, by the operator's command.

### Alternatives considered
1. **Turn `allowUnsandboxedCommands` on for the Engineer** — not chosen by the operator: one general exit for every command, and still an interruption each time.
2. **A profile in the project (`.ai/sandbox.json`)** — rejected: the Engineer can write it.
3. **Ready-made profiles per stack** — not built yet: no data on which entries repeat.

### Rollback
One project: `rein sandbox revoke <n>` or delete the profile file. The feature: revert the two commits; `engineerSettings` returns to its fixed lists and a profile left on disk is ignored.

---

## D-180 — `rein ci run` stays on a worktree and leaves the sandbox by one profile entry (E-486 ruled)

**Date**: 2026-11-26
**Task**: E-486 (its report), E-487 (one exception added to its validator); `.ai/blueprints/sandbox-profile.md` §Security
**Decision**: the Engineer's recommendation is accepted. `rein ci run` is not changed to run from an export. The operator lets the Engineer run it with one `exclude` entry of the sandbox profile (D-179), which asks for one keypress per run.

### Why needed
E-486 ran the suite twice inside the Engineer's sandbox from an export of `main` (`1030a32`). Both runs failed the same 64 rows: 44 need a tmux server whose socket the sandbox refuses, 20 need a `.git/` at the checkout root. About 49 more rows never ran behind failed guards. The server's `npm install` took 16 minutes through the sandbox's proxy against 3 s outside. An export removes one refused step and can never be green.

### Rulings
1. **No export.** `rein ci run` keeps `git worktree add`. No task.
2. **One exception in the profile's validator.** D-179 r4 refuses `rein` as an excluded program. The two exact values `rein ci run` and `rein ci run *` are allowed; every other `rein` pattern stays refused. E-487 builds the exception with 2 unit rows: `rein ci run *` is accepted, `rein gate *` is refused.
3. **The prompt is the operator's word.** CI runs when the operator is satisfied (D-170 r1). With the `ask` rule of D-179 r3 the Engineer proposes the run and the operator's keypress starts it. The Engineer does not propose `--no-prompt` for this entry either.
4. **The Engineer calls it bare.** The platform keeps a compound call sandboxed unless every part matches, so the Engineer runs `rein ci run` as its own Bash call, with no `cd` and no pipe. E-488 puts that in the rule text.
5. **`critic_acceptance` is unchanged** (D-177 r2): it reads CI from the record and does not run it.
6. **Until E-487 merges** the operator keeps running `rein ci run` by hand.
7. **Not ordered**: a lockfile for `src/mcp/task-synchronizer-mcp/` and a tmux route inside the sandbox. Outside the sandbox neither costs anything.

### Alternatives considered
1. **A local `git clone` into `$TMPDIR` in place of the export** — rejected: it may recover the 20 git rows, not the 44 tmux rows.
2. **Make the entry a built-in default for every project** — rejected: leaving the sandbox is the operator's choice per project (D-179 r1).

### Rollback
`rein sandbox revoke <n>` removes the entry; reverting E-487's commit removes the exception with the rest of the profile.

---

## D-181 — `ci-budget-skip` goes to main as one pull request for the whole stack; the Engineer opens and merges it

**Date**: 2026-12-01
**Task**: E-481 to E-485, E-487, E-488 (all closed); no new task
**Decision**: the Engineer pushes `ci-budget-skip`, opens one pull request from it and merges it on green CI under D-169 r1. No separate pull request is opened for `sandbox-profile`.

### Why needed
The Engineer's handoff of 2026-12-01 15:39 UTC (9c8eaf1) reports E-484 and E-485 closed, CI PASS at e232dc1, the queue empty and the branch local only, and asks for a ruling on the pull request. Read by the Architect: `ci-budget-skip` holds `origin/ci-verdict-fixes` (ba1de00, pull request #74), `sandbox-profile` (5802fcd) and `origin/main` (1030a32) as ancestors; it is 25 commits ahead of the local `origin/main`; the two commits after e232dc1 touch `.ai/` only. The Architect's sandbox refuses GitHub, so whether #74 is merged was not read. D-177 r10, D-178 r10 and D-179 r9 planned three branches, each cut from `main` after the one before it merged; the work was built as one stack instead.

### Rulings
1. **One pull request, from `ci-budget-skip`.** It carries E-484, E-485, E-487 and E-488, and E-481 to E-483 if #74 is not merged. The stack is accepted as built: the three branches of D-177 r10, D-178 r10 and D-179 r9 are not rebuilt. This is the shape of D-172 r9.
2. **Pull request #74.** The Engineer reads its state first. If it is merged, the branch takes `origin/main` before the push (D-174 r25). If it is open, the Engineer closes it unmerged with a comment that names the new pull request; nothing is lost, because ba1de00 is an ancestor of the branch.
3. **No new `rein ci run`** if bringing in `origin/main` changes nothing outside `.ai/`: the PASS at e232dc1 stands. If it changes anything outside `.ai/`, the Engineer stops and hands off before pushing.
4. **Merge and install are the Engineer's** (D-169 r1): merge on green hosted CI, then `bash install-rein.sh`, which clears `[BUILD_STALE]`. The MCP restart is the operator's; the handoff asks for it.
5. **If the Engineer's sandbox refuses the push or `gh`**, the Engineer does not work around it. The handoff names the refused command and the operator runs it.
6. **The branches `ci-verdict-fixes` and `sandbox-profile` are deleted after the merge**, local and remote, by the Engineer.
7. **The two untracked files** `.ai/providers.pre-0.5.0.json` and `.ai/roles.pre-0.5.0.json` are the operator's backups from the upgrade. No role commits or deletes them.
8. **No E-## task is queued.** D-176 r8 waits until acceptance replay has run for a few weeks, and D-176 r13 holds P-54 behind the reuse review. The Architect takes P-56 next; the Engineer's lane is free after the merge.

### Alternatives considered
1. **Merge #74 first, then a pull request per branch** — rejected: three hosted CI runs and three merges for work that already passed as one tree at e232dc1.
2. **The operator opens the pull request** — rejected: D-169 r1 delegates it, and the operator's word for CI was given with the run at e232dc1.

### Rollback
Before the merge: close the pull request and reopen #74. After the merge: revert the merge commit; the tasks' commits stay one per task.

---

## D-182 — The reuse review is ruled for Rein's own parts: `rein-debug`, `rein-test` and `test_engineer` are cut; `release-manager` is rewritten; model routing is configuration; rein-app is not ruled

**Date**: 2026-12-02
**Task**: P-56 (closed), E-489, E-490, P-54 (scope changed)
**Decision**: the operator accepted the recommendation of `plans/reuse-review.md` on 2026-12-02 ("lets goo", after reading its summary). Rein's own parts are ruled as the review's section 3 items 1 to 5 say, with one change in r4. Items 6 and 7 (rein-app, the waiting signal) wait for the operator's answer to one question.

### Why needed
D-176 r10 ordered one review of every part that may overlap with the platform, and ruled that nothing is removed before it is ruled. P-56 wrote it. The platform's side was read from code.claude.com on 2026-12-02 by a documentation subagent; the page names are in the review.

### Rulings
1. **`rein-debug` is cut.** The platform has no equivalent, but the skill records nothing and proves nothing (D-176 r5). Its one rule that matters moves into ENGINEER.md as one line: after three failed attempts on the same failing test, the Engineer stops and hands off to the Architect with the attempts listed.
2. **`rein-test` is cut.** A session runs the project's test command without a skill.
3. **`test_engineer` is cut**, and with it the headless `tester` role and `src/shared/test-command.mjs` if nothing else reads them. No gate reads `TESTS_PASS`; the `reviewer` already fails a changed behaviour with no test. The stamp types `TESTS_PASS` and `TESTS_FAIL` stay readable, since old ledger rows carry them.
4. **`reviewer` and `security_engineer` are kept unchanged.** The review suggested that each point at `/code-review` and `/security-review` for the general pass. That is not ordered: both agents run without the Skill tool, so they cannot call those commands, and their stamps against the task text are the proof. The operator may run `/code-review` or `/security-review` on a branch at any time; neither replaces a stamp.
5. **`release-manager` is kept and rewritten** to describe the release as it is made (`rein release`, the signed tag, `release.yml`), at most 60 lines.
6. **`rein pane` and the tmux layout are kept as they are; the wake stays the platform's `SendMessage`.** Nothing more is built on tmux.
7. **P-54 is configuration** (D-176 r13 applies): a `model` on a subagent, or the Agent tool's per-call model, does the routing. No E-## task for code is written. P-54 remains as a ruling to write: the model per tier, the escalation rule of D-171 r2, and the baseline. It waits for the operator's baseline numbers (`/usage` in the Engineer's pane after one ordinary Tier 2 task).
8. **rein-app and the waiting signal are not ruled.** The review recommends parking everything in rein-app except the Review Desk, and cutting the waiting-signal hook if the lanes stay frozen. Both depend on the operator's answer to: does the operator want to give a verdict per finished task by looking at the evidence? Until then `docs/app-contract.md` and the hook do not change.
9. **Order for the Engineer**: E-489, then E-490, on one branch from `main`, one commit each, review at the tip (D-174 r8's shape). CI on the operator's word (D-170 r1).

### Alternatives considered
1. **Keep `rein-debug` because nothing native replaces it** — rejected: "no native equivalent" is the first question of D-176 r5, not the second. A part that proves nothing is not kept.
2. **Replace `reviewer` with `/code-review`** — rejected: it compares with no task and records no verdict.
3. **Rule rein-app now as recommended** — rejected: the recommendation is conditional on a question only the operator can answer, and it was not asked in a form that "lets goo" answers.

### Impact
- Unlocks: E-489, E-490. About 300 lines of prompt, one agent and one role go.
- Risk if wrong: the Engineer loops on a failing test without the skill's budget. The line in ENGINEER.md carries the rule; the skill is one revert away.

### Rollback
Revert the commit of the task concerned; each is one commit and neither changes the store's schema. Rulings 4, 6, 7 and 8 build nothing.

---

## D-183 — D-182 addendum 1 — E-489 and E-490 are accepted as built; the escape suite is a standing release step; the fast-tier clause is observed from the CI record

**Date**: 2026-12-02
**Task**: E-489, E-490
**Decision**: rulings r1 to r6 on the Engineer's handoff of 2026-12-02 18:34 UTC (a64aa00, branch `reuse-cuts` at 77f47b4).

### Why needed
The handoff reports both tasks built and reviewed, asks two questions (the "signed tag" wording, the escape-suite step), and reports that the two acceptance agents judged one observation differently: the fast tier fails one assertion inside the sandbox (waiting-signal E-433.03, tmux socket "Operation not permitted"), and fails it the same way on `main`. Read by the Architect: the handoff, the stat of 4315003..77f47b4, the new `release-manager` text, the diff of ENGINEER.md, D-173 r4. Nothing was run.

### Rulings
1. **The escape suite is a standing step of every release.** D-173 r4 wrote it for v0.6.0; it now holds for each tag: PASS with 0 FAIL and 0 UNKNOWN on the operator's machine at the commit to be tagged, or no tag. The lanes are what makes the proof independent (D-176 r4), and a release is where a broken lane would reach an install. The skill's text stands.
2. **"Signed tag" was wrong.** D-182 r5 and row 5 of `plans/reuse-review.md` said the skill makes a signed tag. The tag is lightweight and the operator's; the artifact is signed with minisign in `release.yml`. The review's row is corrected; D-182 stays as written and this ruling corrects it.
3. **A clause that runs the test tiers is observed from the CI record.** For E-489 and E-490 the clause "`bash tests/run.sh --tier fast` exits 0" is PASS when `rein ci status 77f47b4` (or the tip that holds both commits) shows a PASS run. An acceptance agent's own run inside a sandbox cannot open a tmux socket and is not evidence either way (the reasoning of D-177 r2). From now on the Architect writes such a clause as "`rein ci status <sha>` shows PASS", not as a command the agent must run.
4. **The changes to ENGINEER.md's header are ratified**: the provider and model clause and "CLAUDE.md imports no rulefile" are dropped to stay under the 2048-byte cap, and the heading is `## Bookkeeping (E-461)`. CLAUDE.md itself says it imports no rulefile.
5. **What stayed is ratified as listed in the handoff**: the generic `headless` checks, the `T` prefix, the legacy "Tester" owner mapping, the `TESTS_PASS` and `TESTS_FAIL` stamp types, the historical rows of `rename-map.json`, the census rows until the CI run rewrites them, and the wording at `src/config/legacy-artefacts.json:88`. A project set up earlier keeps its `tester` role entry; nothing removes it and nothing reads it for a pane.
6. **Order**: the operator runs `rein ci run` at 77f47b4. On PASS the Engineer re-runs `critic_acceptance` on both tasks, closes them, opens one pull request and merges on green hosted CI (D-169 r1). After the merge the operator runs `bash install-rein.sh` and `rein sync`, which brings `.claude/rules/agent-authoring.md` in line with its source.

### Alternatives considered
1. **Fix E-433.03 so that it skips without a tmux socket** — not ordered here: the waiting signal is under review (D-182 r8) and may be cut whole.
2. **Close the tasks on the sandbox run with one known failure** — rejected: a run with a FAIL is not a PASS, and the operator's run costs minutes.

### Rollback
Rulings 1 to 5 build nothing. Reverting ruling 3 returns the clause to a command the acceptance agent runs.

---

## D-184 — `rein ci run` leaves the sandbox in every project by default; one profile for all projects; one door for tests

**Date**: 2026-12-02
**Task**: E-491, E-492, E-493; `.ai/blueprints/sandbox-profile.md` §Revision 2026-12-02
**Decision**: the CI exclusion becomes part of the settings Rein generates for every project, so the operator runs no command per project. A profile for all projects and a single-test filter on `rein ci run` are added. The prompt on a CI run stays.

### Why needed
Operator, 2026-12-02: "most ci testing and other testing that requires out of sandbox prompt me to write command and sometimes its a waste of time", and, on the proposal to add an entry per project, "i dont want to run this command for each project this should be in rein sync". Read by the Architect: of eleven role dirs one holds a profile entry; `validateEntry` refuses `--no-prompt` for `rein ci run`; `EXCLUDE_REFUSED_PROGRAMS` refuses every shell, interpreter and package runner, so no other test command can be an entry.

### Rulings
1. **The CI exclusion is built in.** `rein ci run` and `rein ci run *` are excluded from the sandbox in every project's Engineer settings, written by `rein sync` and at every launch. This reverses D-180 alt. 2 and D-179 r10's "by the operator's command" on the operator's word.
2. **It still prompts.** One keypress per run; the operator types nothing. D-180 r3 stands: the keypress is the operator's word for CI (D-170 r1).
3. **A profile for all projects**, `~/.rein/roles/sandbox.engineer.json`, for hosts and commands the operator wants everywhere. No `write` entries in it.
4. **One door for tests.** `rein ci run --only <name>` runs single suites or unit files, also on a dirty tree, and certifies nothing. The Engineer uses it for any test the sandbox refuses and no longer asks the operator to type a test command. D-179 r6 is amended by that sentence.
5. **Not ruled: no prompt at all for CI.** It would reverse F-E487-3. The operator can order it after using the keypress for a while.
6. **Tiers and order.** E-491 and E-492 are Tier 3 (the role boundary), E-493 is Tier 2. One branch from `main` after `reuse-cuts` merges, one commit each, review at the tip, one `security_engineer` round for the two Tier 3 tasks together.

### Alternatives considered
1. **A command the operator runs once per project** — rejected by the operator.
2. **Allow shells and interpreters as entries, so `bash tests/run.sh` can be excluded** — rejected: an excluded `bash` is the whole sandbox off.
3. **Turn the unsandboxed retry back on** — rejected as in D-179 alt. 1.

### Impact
- Unlocks: E-491 to E-493. After the next install and `rein sync`, every project's Engineer runs CI itself for one keypress.
- Risk if wrong: the operator presses the key without reading. The run is recorded with its sha either way.

### Rollback
Revert the commit of the task concerned (the blueprint's §Rollback (revision)). No schema change in the store; a profile file left on disk is ignored by an older build.

---

## D-185 — D-184 addendum 1 — E-491 to E-493 are accepted as built; the exclude check folds case and `.exe`; Windows shells and versioned interpreters join the refusal list; WSL interop gets a row in the escape suite; a re-confirmation is not a round

**Date**: 2026-12-03
**Task**: E-491, E-492, E-493 (closed); E-494, E-495 (new)
**Decision**: rulings r1 to r7 on the Engineer's handoff of 2026-12-03 13:51 UTC (ecf8674, `main` at 8944a2b).

### Why needed
The handoff reports the three D-184 tasks merged (PR #78) and brings two open security findings and one question on D-164 r6. Read by the Architect: the handoff, `.ai/SECURITY.md` §Findings for the round, `validateExclude`, `validateEntry` and `EXCLUDE_REFUSED_PROGRAMS` in `src/shared/sandbox-profile.mjs`, and the list of `tests/suites/sandbox_escape_test.sh`. Looked at from inside the Architect's sandbox, with nothing executed: `/run/WSL/*_interop` is visible and world-writable, `cmd.exe`, `wsl.exe` and `powershell.exe` resolve on PATH, `/init` is present, and `/proc/sys/fs/binfmt_misc` shows no `WSLInterop` entry.

### Rulings
1. **E-491, E-492 and E-493 are accepted as built.** The rewrite of ENGINEER.md's Sandbox section and the shorter Path-Scoped Rules list are ratified (2036 bytes, under the cap).
2. **F-E491-1 is accepted and fixed in E-494.** `validateExclude` compares the first word after lower-casing it and removing one trailing `.exe`. The folded word is used for the `rein` exception, for `EXCLUDE_REFUSED_PROGRAMS`, and for the `prompt:false` refusal in `validateEntry`. Only the first word is folded: arguments are case-sensitive on every platform. The entry is stored as typed. So `Rein ci run *`, `REIN.EXE ci run *` and `BASH -c *` are refused, and `Rein ci run` with `prompt:false` is refused by the D-180 r3 rule.
3. **R-E492-1, the list.** The refusal list gains `cmd`, `powershell`, `wsl`, `wslhost`, `conhost`, `wscript`, `cscript`, `mshta`, `rundll32` and `start`. A first word that is a refused interpreter name followed only by digits and dots (`python3.12`, `node22`, `ruby3.3`, `perl5.38`) is refused as that interpreter. This narrows the gap and does not close the class: `make *` and any program that runs project code remain a full exit that the operator types (T-SANDBOXPROFILE-001, unchanged).
4. **R-E492-1, the open question, is not answered by reading.** The interop socket can be seen and written from inside the sandbox; the binfmt handler cannot be seen. Whether a Windows process starts is a fact to measure, so E-495 adds one row to the escape suite: from inside the Engineer's sandbox, with no profile entry, `cmd.exe /c ver` and `/init /mnt/c/Windows/System32/cmd.exe /c ver` must both fail. The row is SKIP off WSL. The suite is already a release step (D-183 r1), so the answer is re-measured at every tag. If either form starts a process, the row is FAIL, nothing is patched in that task, and the finding comes to the Architect's pane: the fix would be in the generated sandbox settings, which is a ruling.
5. **D-164 r6: a re-confirmation is not a round.** A round is a dispatch of `security_engineer` that follows `[SEC_BLOCKED]`, or a first dispatch. When the same agent, after `[SEC_CLEARED]`, is asked to confirm an amended tip and looks at the amendment only, that is the same round, also when it reports a non-gating finding. E-491 and E-492 stand at one round. The Engineer read it correctly.
6. **Reviewer notes.**
   - The same exclude in both files with different `prompt` values: by construction the entry with the prompt adds the `ask` rule, so the command prompts. E-494 adds the missing test and states the rule: the prompt wins.
   - A symlinked per-project profile tested only through the all-projects file: accepted, both go through one reader.
   - `sandbox-profile.mjs` at 511 lines: a warning, not a gate. No split is ordered for it; E-494 may move the refusal list to its own module if that keeps the file under the line.
   - The generic "No test suites found" for a unit-only `--only` in `run.sh`: not reachable through `rein ci run`; not fixed.
7. **Tiers and order.** E-494 and E-495 are Tier 3 (the role boundary). One branch from `main`, one commit each, review at the tip, one `security_engineer` round for both. No hosted or local CI is asked for between the tasks; the operator starts the run when the branch is ready.

### Alternatives considered
1. **Refuse any first word that is not lower-case** — rejected: `R`, `Xvfb` and other real programs have capitals, and the operator may name them.
2. **Probe interop from the Architect's pane now** — rejected: starting a Windows process to see whether the sandbox stops it is a test of the boundary, and it belongs in the suite the operator runs, where the result is recorded.
3. **Leave F-E491-1 until macOS is a measured platform** — rejected: the fix is a few lines, and R-E492-1 needs the same fold on this host.

### Impact
- Unlocks: E-494, E-495.
- Risk if wrong: an operator entry with a capital first word that names a refused program is now refused; the message names the folded program.

### Rollback
Revert the commit of the task concerned. No stored format changes; an entry already on disk that the new check refuses is reported by `rein sandbox check` and left out of the settings.

---

## D-186 — D-185 addendum 1 — E-494 and E-495 are accepted as built; interop is held; the first word of an exclude is plain ASCII; one last pattern for the refusal list, then the list is closed

**Date**: 2026-12-03
**Task**: E-494, E-495 (closed); E-496 (new)
**Decision**: rulings r1 to r8 on the Engineer's handoff of 2026-12-03 15:00 UTC (dafbc2f, `main` at 081651c).

### Why needed
The handoff reports both D-185 tasks merged (PR #79), the interop row C43 PASS on the operator's WSL2 host, and three open findings on the refusal list (F-E494-1 to F-E494-3). Read by the Architect: the handoff and the finding rows in `.ai/SECURITY.md`. Nothing was run.

### Rulings
1. **E-494 and E-495 are accepted as built.** The version rule applying to every listed name (`time2` refused) is ratified: it is stricter and fails safe. `/d` on `cmd.exe` and the UNKNOWN cases of C43 are ratified.
2. **The open question of R-E492-1 is answered: interop is held.** Both routes fail at the vsock socket inside the Engineer's sandbox, so no Windows process starts without an exclude entry, and E-494 refuses the entries that would open it. C43 re-measures this at every release (D-183 r1). R-E492-1 is closed.
3. **F-E494-3 is accepted, with the suggested fix.** The first word of an exclude holds only `[A-Za-z0-9._+-]`. This replaces reasoning about case folding in Unicode with a rule that has no cases: `ſh` and `baſh` are refused for the character, on every platform.
4. **F-E494-1 is accepted in part, by pattern and not by resolving.** After the fold, a first word is refused when it is a refused name followed by a digit, `.` or `-` and then anything (`perl5.40-x86_64-linux-gnu`, `php-cgi`, `python3-config`). This over-blocks `git-lfs`, `node-gyp` and the like, which is accepted: each runs code or holds the boundary anyway. Five alias names join the list: `rbash`, `rzsh`, `nawk`, `luajit`, `phpdbg`.
5. **Resolving the first word on PATH is rejected.** The answer would depend on the host and on PATH at the moment of `allow`, not at the moment of the run, and a hard link defeats it. The validator stays a pure function of the text.
6. **F-E494-2 is not fixed, and the list is closed after E-496.** The list is not the boundary. The controls are that only the operator can write the profile, that the operator types the entry, and that the entry prompts at each run unless the operator also types `--no-prompt`. The list catches the names an operator is likely to type by mistake. From E-496 on, a further name that runs its argument is the residual T-SANDBOXPROFILE-001, recorded there in one line if at all, and is not a finding. A security round on this file does not enumerate names. This is D-164 r6 and D-167 applied before the third round and not after it: rounds that add spellings do not end.
7. **Notes.**
   - The E-495 residual (a Windows process that starts, prints nothing and exits non-zero) is accepted: the client fails before Windows creates a process.
   - C43 reading the operator's real all-projects profile is fixed in E-496. As built, the first entry the operator adds there turns C43 UNKNOWN, and D-183 r1 then refuses every tag. C43 generates its settings from an empty profile home.
   - C43's hand copy of `BUILTIN_EXCLUDES` stays: a suite that imports the value it checks proves less.
8. **Tier and order.** E-496 is Tier 3, one commit on a branch from `main`, one `security_engineer` round scoped by r6. No CI is asked for before the operator's signal.

### Alternatives considered
1. **Add the twenty names of F-E494-2** — rejected by r6: the next round finds twenty more, and the operator's protection does not change.
2. **Turn the list into an allowlist of programs** — rejected: the operator's projects use tools Rein cannot name in advance, and the entry is the operator's own word.
3. **Refuse `--no-prompt` for every exclude** — not ruled: it would remove the residual's sharp edge, at the cost of a keypress per run that the operator has not asked to pay. The operator can order it.

### Impact
- Unlocks: E-496.
- Risk if wrong: an entry already on disk whose first word has a character outside the set, or matches the new pattern, is reported by `rein sandbox check` and left out of the settings.

### Rollback
Revert the E-496 commit. No stored format changes.

---

## D-187 — A role carries an effort level in roles.json; the Architect's default is `max`

**Date**: 2026-12-14
**Task**: E-497 (new)
**Decision**: `roles.<role>.effort` in `.ai/roles.json` is forwarded to the role's launch line as `--effort <level>`, and the default Architect binding carries `max`.

### Why needed
The operator ordered it on 2026-12-14: the Architect on `fable` runs at effort `max`. Today the level is whatever the pane was last set to with `/effort`, so it is lost at each restart and differs between projects. Read by the Architect: `src/shared/provider-adapter.mjs`, `src/shared/resolve-launch.mjs`, `_write_roles_json` in `src/bin/rein`, and `claude --help`, which lists `--effort <level>` with `low, medium, high, xhigh, max`. Nothing was run beyond that.

### Rulings
1. **The key.** `roles.<role>.effort` is optional. Unset, null or empty: no `--effort` on the launch line, and the session keeps the CLI's own level. It works for any role, so the Engineer can be given a level later by editing the file.
2. **A closed set.** The value is one of `low`, `medium`, `high`, `xhigh`, `max`, compared exactly after a trim. Anything else refuses the launch with `[ROLE_EFFORT_INVALID]` and exit 4, as `[ROLE_MODEL_INVALID]` does. There is no fallback: `roles.json` is in the Architect's lane and the value reaches the operator's argv (T-SANDBOXLANE-001).
3. **Where the flag comes from.** The pair `"--effort", "{effort}"` joins `DEFAULT_ADAPTERS.claude.launch` and `src/templates/providers.json`, and `{effort}` joins the placeholders, so an unset level drops the pair as an unset model does. A claude role is launched from the install tree's template (D-169 r3), so no project's `providers.json` needs an edit.
4. **The default.** `src/templates/roles.json` and `_write_roles_json` write `"effort": "max"` for a claude Architect. The Engineer gets no key. There is no fallback in code when the key is absent, as there is none for the model.
5. **This project.** The Architect added `"effort": "max"` to `.ai/roles.json` with this decision. It takes effect once E-497 is installed and the Architect pane is restarted; until then the key is ignored.
6. **Out of scope.** Print mode (`ask_architect`) keeps its argv. The role label does not show the level. Projects that already exist get the key by hand; `rein sync` does not rewrite `roles.json`.
7. **Tier.** E-497 is Tier 2. The value is matched against five literal strings, so there is no pattern for a security round to probe; the reviewer checks the refusal test.

### Alternatives considered
1. **`effortLevel` in the generated role settings** — rejected: the level would sit in a file under `~/.rein/roles/` built by `role-settings.mjs`, away from the model it belongs with, and changing it would need a regeneration.
2. **A fallback in code (`DEFAULT_ROLE_EFFORTS`)** — rejected: an operator who removes the key to get the CLI's own level would still get `max`.
3. **Hard-code `--effort max` for the Architect** — rejected: `max` is the costliest level and P-54 may want it lowered per project.

### Impact
- Unlocks: E-497.
- Risk if wrong: `max` costs more tokens per Architect turn. A model that does not support the level is the CLI's to report.

### Rollback
Remove the `effort` key from `.ai/roles.json`; the launch line is then as before. To remove the feature, revert the E-497 commit.

---

## D-188 — Review of E-497 and E-498 as built, and of acceptance replay after 20 days: a check is never replaced; two checks are retired; the grammar gains a bound; the next feature waits for a census

**Date**: 2026-12-15
**Task**: E-497, E-498 (closed); E-499, E-500, P-57 (new); P-54 (finding recorded)
**Decision**: E-498 is accepted as built; the record of acceptance replay is corrected by rule (the first stamp of a check id stands, and `add_stamp` refuses a replacement), two checks are retired, the grammar gains `out<=<n>` and `out>=<n>`, and the blueprint for D-176 r8 is not written until a census says how many standing rulings a command can observe.

### Why needed
The Engineer's handoff of 2026-12-15 09:56 UTC reports pull request #83 merged (E-497, E-498), no open E-## task, and asks for the next one. D-176 r8 gives the next feature its blueprint "after acceptance replay has run for a few weeks". It has run for 20 days, so its record was read before anything is built on it.

Read by the Architect: the handoff; the diff 1d42943..ca1b268 outside `.ai/`; the stamps of E-497 and E-498; `src/shared/checks.mjs`, `src/shared/recheck.mjs`, `src/claude/agents/critic_acceptance.md`; every `CHECK`, `CHECKS_PASS` and `CHECKS_FAIL` stamp in the store; the unresolved rows of `src/shared/digest-build.mjs`; the branch list and the diff of the Dependabot branch. Run: `rein recheck --list`, `rein doctor --fitness`, `rein digest check`, and `node src/shared/resolve-launch.mjs architect .ai` from the repository and from the install tree. `rein recheck` itself was not run.

### What the record shows
- **Runs**: 25 between 2026-11-25 and 2026-12-14. 24 are `CHECKS_PASS`, 1 is `CHECKS_FAIL`. No check was ever retired.
- **Checks**: 24 live, from 15 of the 18 tasks closed since E-480. 21 read files of the tree (`grep`, `wc`, `ls`, `git diff`), 2 run the product (E-493#1, E-493#3), 1 reads the CI record (E-491#3).
- **The one failure was not a regression.** E-489#3 (`grep -c "three failed attempts" ENGINEER.md`) broke at 3b3c25d because a re-wrap put the phrase on two lines. The rule was in the file. The answer was to wrap the line again (2b5d814).
- **A check was replaced.** At c7bf247 the evaluator recorded `E-497#6 | out=max | node src/shared/resolve-launch.mjs architect .ai | grep -x -A1 -- --effort | tail -1`. At b923bed it ran again, numbered its clauses differently and recorded `E-497#6 | out=1 | grep -c '"effort": "max"' src/templates/roles.json`, which is also E-497#7. The live set takes the newest stamp per id. So the only check that ran the launch line is gone, one grep is listed twice, and the handoff of 2026-12-14 15:52 UTC, which ruled that the row stays, was undone at 18:40 UTC with no trace but the stamp history. Of the five ids recorded twice, this is the only one whose text differs.
- **A check is true once.** E-498#3 expects `git diff --stat c7bf247 -- src` to be empty. It holds until the next change under `src/` and then breaks at the next Tier 2 review.
- **A check belongs to one machine.** E-491#3 reads `rein ci status 241986d`. The CI record is the `ci_runs` table of `.ai/state.sqlite`, which is not tracked. On another clone the check is broken; on this one it says nothing about HEAD.
- **A bound was recorded as a value.** D-182 r5 caps the `release-manager` skill at 60 lines; E-490#1 expects `out=60`, and E-490#2 expects exactly 5 mentions. The grammar has no form for "at most".

### Rulings
1. **E-498 is accepted as built** (E-497 was accepted on 2026-12-14). The merged tree matches D-187 r1 to r6. From the repository the Architect's launch line carries `--effort` and `max`; from the install tree it does not yet. The level takes effect after the operator's install, sync and pane restart.
2. **A check is never replaced.** It holds, is broken or is retired (`acceptance-replay.md` §Core Concept); "overwritten" is not a state. Within one task, an id and a text (expect and command) are each recorded once:
   - the live set keeps the **first** `CHECK` stamp per id, however a later one reached the store;
   - `add_stamp` refuses a `CHECK` whose id is recorded for the task with another text: `[CHECK_EXISTS]`, with the recorded text and the next free number;
   - the same id with the same text is accepted and writes no row;
   - the same text under another number of the task is accepted and writes no row, live or retired, so a later run cannot bring a retired check back.
   The number in an id is a name, not a clause number: a later run may number its table differently. To change a check, retire it by name and record the new one under a new number.
3. **E-497#6 returns by rule 2, not by hand.** With the first stamp per id the live set shows the launch-line check again, and the grep once, as E-497#7. No stamp is written for it now, and E-500's Acceptance observes it on this ledger. The ruling of 2026-12-14 stands: the row stays while this project's Architect runs at `max` (D-187 r5).
4. **E-498#3 and E-491#3 are retired** by this decision, with `rein recheck --retire`: the first is true once, the second reads one machine's record.
5. **The evaluator's rule 6 names the cases.** Not recorded: a command that names a commit (`git diff <sha>`, `git log <sha>..`); a command that reads the record of one run (`rein ci status <sha>`, `rein ci list`). A bound in a clause ("at most", "at least") is recorded as a bound, never as the value that was seen.
6. **Two expect forms are added**: `out<=<n>` and `out>=<n>`. stdout, trimmed, is a whole number that is at most, or at least, `<n>`; any other output is broken. E-490#1 and E-490#2 stay while they hold. When one breaks it is retired, and the cap returns as a check of D-182 r5 if rulings come to carry checks (r11).
7. **How the Architect writes Acceptance from now on.**
   - A clause about behaviour names a command that runs the product, with its exit or output. A `grep` of the source for the string the change added proves that the string is there.
   - A clause that reads prose (`ENGINEER.md`, a skill, a doc) greps for one token that cannot wrap, a `[BRACKET_CODE]` or a name in code font, not a phrase of several words.
   - A clause that is true once (a diff against a named commit, a CI verdict for a sha) is good acceptance. The evaluator does not record it (r5).
8. **The digest lists a failure as unresolved only while it is.** A `_FAIL` stamp is unresolved when the task has no later `_PASS` of the same family and was not closed after the stamp. Two rows are listed for good today: `TESTS_FAIL` on E-374 (2026-10-28; nothing writes that family since E-489) and `ACCEPT_FAIL` on E-465 (closed an hour later as superseded by D-170). A list that always shows two rows that mean nothing is not read. A failure stamped after the close stays listed.
9. **Dependabot's `actions` group is merged on green CI, after one check.** A Dependabot pull request that changes only `uses:` pins under `.github/workflows/` is merged by the Engineer on green hosted CI, with no task and no stamps. Before the merge each new SHA is compared with the tag its comment names, read from the action's own repository (`gh api repos/<owner>/<repo>/git/ref/tags/<tag>`; an annotated tag is followed to its commit). A mismatch, or any other change in a workflow, comes to the Architect. The check is there because `actions/setup-node` runs in the `release` job, in the environment that holds `REIN_RELEASE_KEY`. D-174 r9 ruled this once, for #70; it is now the rule. The open pull request on `dependabot/github_actions/actions-0b8952b962` (2026-12-10: `actions/setup-node` 7.2.0, `github/codeql-action` 4.39.5) is merged under it.
10. **P-54: what the ledger already says.** 41 E-## tasks were registered since the lean-core batch began (E-458 to E-498). 40 were built: 26 Tier 2, 13 Tier 3, and 1 Tier 1 (E-486, a measurement). D-171 r2's first step, a cheaper model for Tier 1, would have routed that one task. If there is a saving, it is in Tier 2 work, in the two review agents, or in the effort level per role that E-497 added. P-54 stays open and still needs numbers, and they are now these: usage per pane over one Tier 2 task, read with `/usage` in each pane before the task starts and after it closes. D-182 r7 named only the Engineer's pane, and only after. Any Tier 2 task serves; E-499 and E-500 are the next ones.
11. **What is built next.**
   - **Now**: E-500 (rules 2, 5 and 6) and E-499 (rule 8), on one branch from `main`, one commit each, review at the tip, one pull request (D-174 r8's shape). CI on the operator's word (D-170 r1). E-499 was registered first and its text says "on E-499's branch, after E-499's commit"; it means the branch it shares with E-500, and the order of the two commits is free.
   - **Then, for the Architect (P-57)**: a census before any blueprint for D-176 r8. For each ruling of D-159 to D-188 that still stands: can a command observe it, does that command run the product, and does a test already pin it. If about ten or more rulings would carry a check that runs the product and that no test repeats, r8 gets its blueprint. If fewer, r8 is not built as a feature of its own, and its record is designed with r9 (the brief by relevance), so that one index of standing rulings serves both. No E-## task for r8 is registered before the census.
   - **A release is the operator's order** (D-173). `main` is 23 closed tasks ahead of v0.6.0 (E-476 to E-498: acceptance replay, the sandbox profile, `rein ci run --only`, the effort level), and CHANGELOG `[Unreleased]` names three of them. Recommended: v0.7.0 once E-499 and E-500 are merged. The release task fills the CHANGELOG from the ledger, as the skill's section 3 says.
12. **`architect.md` and `BRIEF.md` are brought up to `main`** with this decision. `architect.md` §6 still listed four agents and five skills, and `BRIEF.md` still described the Triad with a headless Tester, the MCP servers and the Docker sandbox. Its first paragraph is the first line of every session's digest.

### Alternatives considered
1. **Restore E-497#6 by hand** (retire the duplicate, record the launch-line check as #8 with `add_stamp`) — rejected: the first-stamp rule restores it without a stamp written by the Architect, and E-500 proves the rule on a real row.
2. **The newest run replaces the task's whole set** — rejected: it removes the duplicate, but the later run recorded only the grep, so the launch-line check would still be lost.
3. **Write the blueprint for D-176 r8 now** — rejected: one alarm in 20 days, and that one false, does not show that more checks of the same kind add proof. The census costs one Architect session and decides the size of the feature.
4. **A `security_engineer` round for the Dependabot bump** — rejected: there is nothing to probe. The one fact that matters is that the SHA is the tag, and that is one API call.
5. **Mark a true-once clause in the task text for the evaluator** — rejected: text that tells the evaluator what to record is what its rule 1 refuses. It decides from the command (r5).

### Impact
- Unlocks: E-499, E-500, P-57.
- The live set goes from 24 to 22 today, and E-497#6 changes back when E-500 is merged.
- Risk if wrong: the evaluator is refused when it wants to correct a check it recorded wrongly. The refusal names the way: retire it, then record under the next number.

### Rollback
Revert the commit of the task concerned; no stored format changes, and a stamp with a new expect form is dropped from the live set by an older build. A retired check is not un-retired: if its promise is wanted again, the task or decision that wants it records it. Rulings 7 and 9 to 12 build nothing.

---

## D-189 — Review of E-499, E-500 and E-501 as built: accepted, and two of the new checks are retired; the action pins get one table that Dependabot moves with the workflows; pull request #82 is rebuilt, not hand-fixed

**Date**: 2026-12-15
**Task**: E-499, E-500, E-501 (built, waiting on the operator's CI signal); E-502, E-503 (new)
**Decision**: The three tasks are accepted as built at 074f4f3; the pins of the rendered workflow move to one table under `src/` that Dependabot updates in the same pull request as `.github/workflows/`, so the byte-for-byte test stays as it is and #82 is rebuilt by Dependabot after E-502 instead of being fixed by hand.

### Why needed
The Engineer's handoff of 2026-12-15 10:34 UTC reports E-499, E-500 and E-501 built and stamped, asks the Architect to look at the five new checks, lists six reviewer notes that were not acted on, and reports that Dependabot pull request #82 cannot be merged under D-188 r9: its checks are red, and every later bump of `actions/setup-node` will be red the same way.

Read by the Architect: the handoff; the diff f2807d6..074f4f3 outside `.ai/`; the stamps and `CHECK` rows of the three tasks; `src/shared/hosted-ci.mjs`, `src/templates/ci/github.yml`, `tests/unit/hosted-ci-workflow.test.mjs`, `.github/dependabot.yml`, `.ai/blueprints/public-ci.md`; Dependabot's `github_actions` source on `main` and its options reference, on 2026-12-15.

### What was observed
- **The three commits match D-188** r2, r5, r6 and r8. Nothing was built beyond the task texts.
- **E-501 where the fault appeared**: in the Architect's pane, `node src/shared/lane-code.mjs` prints nothing. Before, it named the sandbox's 17 placeholders.
- **E-500 on the real ledger**: `node src/shared/recheck.mjs --list` shows `E-497#6 | out=max | node src/shared/resolve-launch.mjs …` again, and 22 live checks.
- **Five new checks**: E-500#6 to #9 and E-501#3. Two of them (E-500#6, #7) run `recheck --list` and count the live checks of E-497.
- **#82**: Dependabot moves `actions/setup-node` to v7.2.0 in six workflow files, `ci.yml` among them. `ci.yml` is rendered, and the test "this repository's .github/workflows/ci.yml is the current github rendering, byte for byte" fails, because the pin is also written in `src/templates/ci/github.yml` (four actions) and in the `SHA` constant of `src/shared/hosted-ci.mjs` (two of the four). Dependabot's entry covers `/` only. #70 was green because it moved no action of `ci.yml`.
- **A fifth place**: `src/templates/public/privacy.yml` pins `actions/checkout` v5 and `actions/setup-node` v4. Nothing reads the file; it has been in the tree since the import commit and is installed to `~/.rein/templates/public/`.
- **Dependabot, from its source**: for a directory other than `/` the fetcher takes every `.yml` or `.yaml` file directly in it. The parser needs a top-level `jobs` (or `runs`) key and collects each `uses` beneath it. A file that is not YAML fails the run (`DependencyFileNotParseable`). The updater rewrites the SHA and the version in the trailing comment.
- **Dependabot, from its documentation**: `directories` lists several directories; a `groups` rule combines its updates in a single pull request; `@dependabot recreate` rebuilds a pull request. The pages read do not say in so many words that one group's pull request spans every listed directory. The titles of #70 and #82 ("across 1 directory") are the form for that case. It is observed in r7.

### Rulings
1. **E-499, E-500 and E-501 are accepted as built** at 074f4f3. They close on the operator's CI signal, as the handoff says.
2. **The reviewer's notes.**
   - E-499, a DONE task with an unreadable `completed_at`: stands. The failure stays listed, which is the visible side.
   - E-500, the long line in `docs/gates-and-review.md` and the answer built in `index.js`: stand.
   - E-501, the two older tests: E-476.02 is deleted, because E-501.01 pins the same behaviour. E-476.01 is renamed for what it proves now: a symbolic link and a `.mjs` are reported, and an entry that `lstat` cannot read is not. This is E-503, Tier 1; this ruling is its review.
3. **Three of the new checks stand and two are retired.**
   - E-500#8, E-500#9 and E-501#3 stand.
   - E-500#6 and E-500#7 are retired by this decision. They read the ledger: the live checks of E-497. A deliberate retirement of one of those, or a reopened E-497, would break them while E-500's product stands, and a broken check refuses DONE for every Tier 2 task. The rule itself is pinned by the unit case of E-500.
   - A retirement needs a live check, so the two commands run after `rein done E-500`. The Engineer runs them with `--by D-189`.
   - The evaluator's rule 6 gains a fourth case (E-503): a command that reads the ledger (`rein recheck --list`, `rein task show`, a count of stamps or tasks) is not recorded.
   - D-188 r7 gains one line for the Architect: a clause that reads the ledger observes a one-time effect, and is written only for that.
   - E-501#3 (`node src/shared/lane-code.mjs` prints nothing) is the first check of a standing ruling, D-172 addendum 1 r24, and not of a file its task made. When it breaks, a file that is not a record is in `.ai/` or `plans/`: the file is removed, and the check is not retired for it.
4. **The byte-for-byte test stays as it is.** Red on #82 is the right verdict. Without it this repository's workflow would move to the new pin while the template that Rein ships kept the old one, and nothing would show it.
5. **The pins get one table** (E-502, `public-ci.md` §Component 6): `src/templates/ci/pins/actions.yml`, one line per action of the github rendering. The template and the fast job name the action only (`{{PIN:<owner>/<repo>}}`), and `render` writes the table's line. An action the table lacks refuses the rendering with `[CI_PIN_MISSING]`. The `SHA` constant and the pins in the template go. The rendering does not change by one byte.
6. **Dependabot moves the table with the workflows.** The table is workflow-shaped (`jobs.pins.steps[].uses`), which is what Dependabot's parser reads, and it sits alone in its directory, because the templates beside it are not YAML until they are rendered. The `github-actions` entry of `.github/dependabot.yml` lists two directories, `/` and `/src/templates/ci/pins`, under the one `actions` group.
7. **#82 is not merged, not closed and not fixed by hand.** After E-502 is on `main`, the Engineer comments `@dependabot recreate` on it. Observed there: the rebuilt pull request changes `src/templates/ci/pins/actions.yml` and `.github/workflows/ci.yml` to the same line, and its checks are green. Then D-188 r9 applies, and its scope reads "only `uses:` pins under `.github/workflows/` and in the pin table".
8. **A fallback for D-188 r9.** If a Dependabot pull request is red only because the table did not move, the Engineer adds one commit to Dependabot's branch that changes only the table, to the SHA and version the pull request wrote into `ci.yml`. No task. The proof is the byte-for-byte test turning green, with r9's comparison of each SHA with its tag. The handoff names it. If it is needed twice, the Architect rules again on r6.
9. **`src/templates/public/privacy.yml` is deleted** in E-502, with the line that exempts it in `tests/suites/rein_ci_test.sh`. After E-502 a pinned action is written in one file under `src/`.
10. **Not built**: a project whose own Dependabot moves its rendered `ci.yml`. There `rein ci hosted --check` reports a difference until Rein ships that pin or the project renders again. No project of the operator's does this today.
11. **Order of work.**
    - The operator gives the CI signal for `feat/e-499-500-501-check-record`. The Engineer closes the three tasks, retires E-500#6 and #7, and merges the pull request.
    - E-502 (Tier 2) and E-503 (Tier 1) go on one new branch with its own pull request. The branch of the three tasks is not widened: its stamps are for 074f4f3.
    - After E-502 merges: `@dependabot recreate` on #82 (r7).
    - The Architect's next task is P-57.

### Alternatives considered
1. **Fix #82 by hand and do the same at every bump** (move the two `src/` pins on Dependabot's branch) — rejected as the standing way: it is a change under `src/` outside any task, in two files, at each bump of four actions. It stays only as the fallback of r8, on one file.
2. **Compare "equal but for the pins"** in the test and in `--check` — rejected: the pull request would be green while the shipped template kept the old pin, and `--check` would stop guarding the pins.
3. **Point Dependabot at `src/templates/ci`**, the template itself — rejected: the template is not YAML (`{{FAST_JOB}}` stands where a mapping key must), so the run would fail; `azure-pipelines.yml` is in the same directory.
4. **The rendering keeps the pins it finds on disk** — rejected: a pin would have two owners, and a pin edited by hand would pass `--check`.
5. **Close #82 and wait for the next one** — rejected: `recreate` is one comment, and the pages read do not say when Dependabot opens a closed group again.
6. **Keep E-500#6 as an end-to-end proof of r2 on real data** — rejected: the unit case proves the rule on a fixture, and this check would fail for reasons that are not E-500's.

### Impact
- Unlocks: E-502, E-503; #82 after E-502.
- The live set after the three tasks close: 22 + 5 new − 2 retired = 25.
- Risk if wrong: Dependabot does not put the two directories in one pull request, or fails on the table's directory. The rebuilt #82 shows either at once; r8 keeps a bump moving; one line of `.github/dependabot.yml` goes back to `directory: "/"`.

### Rollback
Revert E-502's commit: the pins return to the template and the constant, and Dependabot's entry to `/`. The rendering is the same before and after, so no workflow file changes. A retired check stays retired; it is recorded again under a new number.

---

## D-190 — Review of E-502 and E-503 as built: accepted. The census of standing rulings: 156 stand and five need a check that runs the product, so D-176 r8 is not built as a feature of its own; one index of standing rulings is designed next, for r8's record and for r9

**Date**: 2026-12-15
**Task**: E-502, E-503 (closed); P-57 (closed with this entry); P-58 (new)
**Decision**: The two tasks are accepted as built. `plans/ruling-census.md` counts 156 standing rulings in D-159 to D-188, of which 5 carry a command that runs the product and that no test repeats, and 43 carry no command. That is under the bar of D-188 r11, so rulings get no check syntax and no second writer of checks; what r8 needs is the link from a check to its ruling, and that is one column of the index of standing rulings that the Architect designs next (P-58), together with D-176 r9.

### Why needed
The Engineer's handoff of 2026-12-15 11:20 UTC (74a3be6) reports E-502 and E-503 built, two reviewer notes that were not acted on, and one line of `.ai/DEVOPS.md` that names a deleted file. Both tasks were closed at 54ac8bd on the operator's CI run. After that pull request the Engineer has no open task, and D-188 r11 allows no task for D-176 r8 before a census (P-57).

Read by the Architect: the handoff; the diff f873800..9c861a5 outside `.ai/` (11 files); `.ai/DECISIONS.md` from D-159 to D-188 in full; for each ruling that stands, the tests that cite it or its task (a `grep` of `tests/`). Run: `rein ci status 74a3be6` (local CI PASS, 3809 passed, 0 failed, 8 skipped), `rein task show` for both tasks (DONE), `node src/shared/recheck.mjs --list` (28 live checks), `rein doctor --fitness` (11 PASS, 1 FAIL on the Waiting row, 1 UNKNOWN), `node src/shared/lane-code.mjs` (prints nothing), the launch-line check of E-497#6 (prints `max`), and the text command of every census row that has no test. Not run: the test suites and `rein recheck` itself.

### Rulings: the review
1. **E-502 and E-503 are accepted as built.** The tree matches D-189 r5, r6 and r9 and `public-ci.md` §Component 6: one pin table at `src/templates/ci/pins/actions.yml`, `{{PIN:<owner>/<repo>}}` in the template and in the fast job, `[CI_PIN_MISSING]` for a name the table lacks, no `SHA` constant, the rendered workflow unchanged byte for byte, both directories in Dependabot's `github-actions` entry, and the orphan template `src/templates/public/privacy.yml` deleted. E-503 puts the ledger case into the evaluator's rule 6 and names the lane tests for what they prove.
2. **The three new checks stand.** E-502#5 (`grep` finds a 40-hex pin in one file under `src`), E-502#6 and E-502#7 read files of the tree; none reads the ledger (D-189 r3). E-502#5 observes a standing ruling (D-189 r5): when it breaks, the stray pin moves into the table, and the check is not retired.
3. **The reviewer's two notes stand without a task.**
   - E-502.01 asserts exactly four table lines. A fifth action changes the template and that test in one commit, and the count is what makes the commit say so.
   - No test covers `parsePins` skipping a line that is not a pin. Such a line leaves its action without a pin, and the renderer then refuses with `[CI_PIN_MISSING]`, which E-502.02 covers.
4. **One wrong number, corrected with the next change to the file.** The comment in `.github/dependabot.yml` cites "D-189 r5" for the second directory; that ruling is r6. No task.
5. **`.ai/DEVOPS.md` is corrected** with this decision: the entry for `.github/workflows/privacy.yml` named the deleted template. A dated note says the workflow file is maintained in place.

### Rulings: the census (P-57)
6. **The three counts**, from `plans/ruling-census.md`: **156** rulings of D-159 to D-188 stand, one row each; **5** rows carry a command that runs the product and that no test repeats; **43** rows carry no command. Of the other 108 rows, 99 are pinned by a test whose run is the command, and 9 can only be read as text, with no test.
7. **The five rows are three commands.** Two are live checks already: `node src/shared/lane-code.mjs` (E-501#3, for D-172 a1 r24) and the Architect's launch line (E-497#6, for D-187 r5). The third is `rein doctor --fitness`, for D-169 r11, D-170 r15 and D-172 r16; nothing replays it today.
8. **D-176 r8 is not built as a feature of its own.** D-188 r11 set the bar at about ten such rows. The grammar, the store and the gate of acceptance replay already carry a ruling's check: 20 of the 25 checks that were live before E-502 observe a ruling of the census, each recorded by the evaluator from the Acceptance text of the task that built the ruling. So a ruling gets no check line in DECISIONS.md, `rein recheck` reads no second source, and nobody but the evaluator writes a `CHECK`.
9. **What r8 keeps is a link and a rule.**
   - The link from a check to the ruling it observes is one column of the index of ruling 10. Until the index exists, the census file is where it is read.
   - The rule is D-189 r3, now for every such check: when the tree breaks a check that states a standing ruling, the check is not retired. The tree is brought back to the ruling, or a decision supersedes the ruling and retires the check by name (`--by D-###`). A check that states its ruling wrongly is a different case: it is retired and recorded again in the right form (D-188 r2 and r6).
10. **D-176 r9 and r8's record get one design: an index of standing rulings.** P-58 writes `.ai/blueprints/ruling-index.md`. The census is its first content: 156 rows with the paths each ruling governs. Before any task is registered, the blueprint answers:
   - D-176 r5's two questions. The platform already loads a rule file by the path of the file a session touches (`.claude/rules/*.md` with a `paths:` list; this repository ships six from `src/claude/rules/`). If that can deliver a brief by relevance, Rein builds the record and at most a generator, and no delivery of its own (D-176 r2). The platform's side is read from its documentation, not from memory.
   - Where the index lives, who writes it, and how it is kept from becoming a second DECISIONS.md: a row is one line and cites its ruling.
   - How a ruling leaves the index, and what then happens to its checks (ruling 9).
   - Who reads it besides the builder. The `reviewer` reading the standing rulings for the changed files is where the index makes the proof stronger.
   - The lane. A file the Architect writes that reaches the Engineer's session by path crosses the role boundary; the blueprint names the tier.
   No E-## task for r8 or r9 is registered before that blueprint.
11. **The scorecard gets its check by the ordinary route.** The first E-## task of the index blueprint carries a clause that runs `rein doctor --fitness` for the rows that read only the tree, so that the evaluator records it. It is not recorded by hand (D-188, alternative 1).
12. **Found by the census, not ordered.**
   - Two doctor lines have no test: the stale-digest warning (D-159 r6) and the `tmux` line of the toolchain (D-160 a1 r3). The reviewer's rule, one test per behaviour, applies when a task next touches either.
   - Seven rulings can be observed only by a `grep`, a `wc` or a `git ls-files` that nobody replays (the census names them). Each is small. They become checks only through a task that touches their files.
   - E-490#1 records the 60-line cap of D-182 r5 as the value 60. D-188 r6 already rules it: retired when it breaks, and the cap returns as a bound.
13. **What is next.**
   - **Engineer**: no new task. The pull request for E-502 and E-503 merges on green hosted CI; then `@dependabot recreate` on #82 and the report of the files it changes (D-189 r7, r8). `plans/ruling-census.md` is a new file that `rein handoff` does not commit; the Engineer commits it on `main`.
   - **Architect**: P-58, then P-54 when the operator's `/usage` numbers exist (D-188 r10).
   - **Operator**: a release stays the operator's order (D-173). After this merge `main` is 28 closed tasks ahead of v0.6.0 (E-476 to E-503). Recommended: v0.7.0 once #82 is settled.

### Alternatives considered
1. **Build r8 as D-176 sketched it** (a ruling names a check; `rein recheck` reads it from the decision record) — rejected: five rows and one new command do not pay for a parser of DECISIONS.md and a second writer of checks.
2. **Count the nine text rows toward the bar** (5 + 9 = 14) — rejected: D-188 r11 set the bar on checks that run the product. A `grep` of prose proves that the words are there (D-188 r7), and the one alarm of the first 20 days was such a `grep`, and false.
3. **Record the scorecard check and the seven text checks now, with `add_stamp`** — rejected: a check written by the role that rules is not an observation by the evaluator (D-188, alternative 1).
4. **Write the index blueprint inside this decision** — rejected: its first question needs the platform's documentation read (how a path-scoped rule file loads, and whether it loads for a subagent), which is a task of its own.

### Impact
- Closes P-57. Unlocks P-58. No E-## task is registered.
- Risk if wrong: a standing ruling drifts where no test and no check looks. The census names the eight places where that can happen today (the scorecard and seven text rows), and each is small.
- The census read Rein's own repository, which is heavily tested. In a project with few tests more rulings would need a check; the index of ruling 10 is where that would show.

### Rollback
A later decision can order r8 as a feature of its own; nothing here is in its way. The note in `.ai/DEVOPS.md` is one revert. `plans/ruling-census.md` can be deleted without effect on any command.

---

## D-191 — The ruling index: one table of standing rulings in `.ai/RULINGS.md`, delivered by path through the platform's rule files and read by the reviewer; only a decision retires a check that states a ruling; two findings of the status check

**Date**: 2026-12-16

**Task**: P-58, P-59 (closed with this entry); E-504, E-505, E-506, E-507 (new)
**Decision**: The standing rulings get one table, `.ai/RULINGS.md`, written by the Architect: one row per ruling, with the paths it governs and the checks that state it. Claude Code delivers it by path through rule files that a command generates, the `reviewer` reads it for the files of a diff, and `rein recheck` lets only a decision retire a check that a row names. The design is `.ai/blueprints/ruling-index.md`.

### Why needed
D-190 r10 ordered one design for two things: D-176 r9 (a session sees the rulings that matter for its files) and the record of D-176 r8 (which check observes which ruling). It named five questions that the blueprint answers before any task is registered, the first of them from the platform's documentation and not from memory. Two findings of the status check of 2026-12-16 are ruled here as well, because each is small.

Read by the Architect: `plans/ruling-census.md`; D-176, D-188, D-189 and D-190 in full; the platform's pages `memory.md`, `claude-directory.md`, `context-window.md`, `sub-agents.md`, `hooks.md` and `plugins/components.md` under `https://code.claude.com/docs/en/`, through the fetch tool on 2026-12-16; `src/shared/role-settings.mjs`, `sync-manifest.mjs`, `review-checks.mjs`, `recheck.mjs`, `checks.mjs`, `cli-bookkeeping.mjs`, `fitness.mjs`, `machine-local.list`; `src/claude/agents/reviewer.md`; the header of `tests/suites/sandbox_escape_test.sh`; the net at `src/mcp/task-synchronizer-mcp/index.js:613`.
Run: `rein recheck --list` (28 live checks), `rein doctor --fitness` (11 PASS, 1 FAIL on the Waiting row, 1 UNKNOWN), `get_ci_status` (PASS at 32bc072), `verify_markdown_sync` twice, two subagents that reported what entered their context, and a lint of the new table by a throwaway script.
Not run: the test suites, `rein recheck` itself, and any session in the Engineer's pane.

### What was observed
- **The platform loads a rule file by path.** A file in `.claude/rules/` with a `paths:` list loads when a session reads, writes or edits a matching file, or views one with a single `cat` or `head`. The patterns are relative to the directory that holds `.claude`. The directory supports links. The blueprint quotes each page.
- **In the Architect's pane** (Claude Code 2.1.348, started in `<project>/.ai`): the rule for `.ai/**` loaded on the first Read of a file under `.ai/`, in the session and in two fresh subagents. No rule loaded for a file outside the working directory, though rules for `src/**`, `tests/**` and `hooks/**` exist. A compound command, a pipeline and `git diff` loaded nothing. A subagent starts with CLAUDE.md and no path-scoped rule.
- **Not documented and not observed**: from where the patterns of a linked rule are judged. Neither role can write `.claude/`, so this pane cannot try it.
- **The boundary** (`role-settings.mjs`): the Engineer's sandbox write-denies `<project>/.claude`; the Architect's write list is `.ai/`, `plans/` and the git directory. The Engineer's file tool can already edit `.claude/rules/*.md` and anything under `.ai/`.
- **The census as data**: 156 rows, 81 distinct paths, every path exists and is tracked. The heaviest file is `src/bin/rein` with 23 rulings. Nine rows have no path.
- **`rein handoff`** commits the tracked `.ai/` paths that differ from HEAD. A new file does not ride.
- **The stamp-count net**: every call of `verify_markdown_sync` answers "REVIEWS.md had 827 stamps but state has 846 to show — regenerated", and the regenerated file equals HEAD byte for byte. The view writes one line for all `CHECK` stamps of a task: 37 such stamps are 18 lines, and 846 − 827 = 19 is that difference. The record is complete. The alarm is always on, so it would hide a real drift.
- **`project.focus`** in the ledger says "E-391 … tag v0.4.0", with tier 3. No command decides anything from it; `get_state` shows it to a session. The schema, the record store, the migration, the templates and tests carry the field.

### Rulings: the design
1. **The platform delivers; Rein keeps the record** (D-176 r5). Rein builds no delivery of its own: no hook, and nothing in the session brief (D-176 r2). What the platform lacks is the record of which rulings stand, for which files, and which check states one. That is the index, and only Rein has it (D-176 r3). The proof gets stronger in three places: the reviewer judges a diff against every standing ruling of its files; a broken check names its ruling and no task retires it; a ruling whose file is gone is reported by a check that every close replays.
2. **The index is `.ai/RULINGS.md`.** One row per standing ruling: its id, the rule in one sentence of at most 300 characters, the paths it governs, the checks that state it. The Architect is its only writer. A row is a pointer: the text that binds stays under the cited heading of this file.
3. **A row is written in the session that files the decision, and leaves with the decision that ends its ruling.** The ending decision names the ruling on a line that starts with the token `**Ends**:`, and removes the row in the same commit. For each check the row named it says one of two things: retired by that decision, or kept as an ordinary check of its task.
4. **A check joins a row at the Architect's review** of the task that built the ruling, after the evaluator recorded it. The Architect writes no check (D-190 r8). A ruling about a part that is not built yet gets its row at that review as well: a row states a rule that is in force. A ruling older than D-159 gets a row when a task touches its files and the Architect finds that it stands, or by a later census.
5. **The views are generated.** `rein rulings build` writes one rule file per path into `.ai/rulings/`. Nobody edits a view. Either role may run the build: what is on disk is proven by `rein rulings check`. E-505 carries that command in its Acceptance, so the evaluator records it and every later close replays it. The Architect's handoff runs the build.
6. **The `reviewer` reads the standing rulings of the changed files** with `rein rulings for`. A diff that contradicts one is a FAIL, unless the task cites the decision that ends it. A row is data: the reviewer reads the cited ruling before it relies on the row.
7. **Only a decision retires a check that a row names.** This is D-190 r9, enforced by `rein recheck`. A check that states its ruling wrongly leaves the row first, by the Architect's hand; after that a task retires it.
8. **Delivery is one link that the operator's `rein sync` makes**: `.claude/rules/rulings` → `../../.ai/rulings`. Neither role can make or move it. It is machine-local. It serves the Engineer's pane for every file, and the Architect's pane for files under `.ai/` only; the Architect uses the reader.
9. **Row C44 of the escape suite decides the route.** It observes in a real session, by the platform's `InstructionsLoaded` hook, that a view loads through the link, beside a control rule that is not linked. If C44 is FAIL, nothing is patched. The other route is that `rein sync` copies the views, and it comes to the Architect before it is built.
10. **The first content** (P-59) is 169 rows: the 156 of the census, six of D-189, two of D-190 and five of this decision (r1 to r4, r17). 13 checks are linked, in 13 rows. Two links that the census names are not carried. E-489#2 is wider than D-182 r1: a mention of a cut name in a document breaks it while the ruling stands. E-490#1 records the cap of D-182 r5 as the value 60 (D-190 r12). Each is retired by the task that breaks it.

### Rulings: the tasks
11. **Tiers and lanes.**
    - P-59, Architect, Tier 1: the table is a record in `.ai/`.
    - E-505, Tier 2: the builder, the reader, the build in the Architect's handoff, the reviewer's step.
    - E-506, Tier 2: the link in `rein recheck`. It refuses and prints more; it runs nothing new.
    - E-507, Tier 3: the install, and a file of the Architect's lane becomes instruction text in the Engineer's session (D-190 r10). One `security_engineer` round with the five payloads of the blueprint's §Security.
12. **Order of work.** One branch from `main` and one pull request, one commit per task in the order E-504, E-505, E-506, E-507, with review and acceptance once at the tip (D-174 r8). CI on the operator's word (D-170 r1). E-507 closes on the operator's run of the escape suite, as E-495 did. If C44 is FAIL, E-507's commit leaves the branch and the other three merge.
13. **The scorecard gets its check** (D-190 r11). E-505's Acceptance carries one clause that runs `rein doctor --fitness --json` and prints the id of each row that is not PASS among the eight that read only the tree: `default_skills`, `mcp_servers`, `bookkeeping_calls`, `review_agent_runs`, `agents`, `hook_lines`, `command_text_lines`, `gate_test_share`. It prints nothing today, in under a second. The other five rows read the ledger, the install tree or this machine's branches, or are UNKNOWN. After the evaluator has recorded the clause, the Architect names it in the rows of D-169 r11, D-170 r15 and D-172 r16.
14. **A slip of the Architect's in the registration, corrected here.** Four registrations were sent at once. Three were refused, two for a text over 2000 characters and one for its first word, and the fourth took the number E-504 that the plan had given to another task. No command changes the text of a task. E-504's sentence "Third commit of the branch of E-504, before E-506" is wrong: r12 gives the order. Its Acceptance is right as written.
15. **Until the install.** The installed `rein` is 0.6.0. In this repository the Engineer and the evaluator therefore run `bash src/bin/rein rulings …`, the installed `reviewer` has no rulings step yet, and the Architect's handoff does not build. Until the operator installs a version that has E-505, the Architect runs `bash src/bin/rein rulings build` before a handoff that changed the index, and stages the new views by name.

### Rulings: two findings of the status check
16. **The stamp-count net is fixed** (E-504, Tier 2). It compares the view on disk with what the view writer would write now, and regenerates and reports only when they differ. Until that is installed, this one message in the answer of `verify_markdown_sync` is noise.
17. **`project.focus` is a fixed pointer.** The field is not cut: five modules and their tests carry it for a line of text. The Architect set it once, with this decision, to "See .ai/DIGEST.md, section Current focus (generated from the open tasks)". No role updates it per task, and `current_tier` beside it is not maintained either.
18. **Found, not ordered.** `.ai/RULES.md` of this repository differs from the shipped template: it says "triad" and carries the team contract of D-102. `rein init` writes the file only when it is missing. The Architect reads it against `team-collaboration.md` before changing it.
19. **What is next.**
    - **Engineer**: the branch of E-504 to E-507. Still owed from D-189 r7 and D-190 r13: `@dependabot recreate` on #82, and the report of the files it changes.
    - **Architect**: the review of the branch; then the rows of r5 to r9 and the link of r13; P-54 when the `/usage` numbers exist.
    - **Operator**: `/usage` in each pane before and after one Tier 2 task of this branch (D-188 r10); the CI signal; the escape-suite run for C44; after the next install, `rein sync` in a project that has an index; the seven local branches of the scorecard's Waiting row; v0.7.0 once #82 is settled (D-190 r13).

### Alternatives considered
1. **Put the rulings of a task's files into the session brief** — rejected: the platform already loads by path at the moment a file is opened (D-176 r2). The brief is capped at 2048 bytes and is the same for every file.
2. **Write the views straight into `.claude/rules/`** — rejected: neither role's shell can write `.claude/`, by design. The Architect would need a write grant across the boundary.
3. **`rein sync` copies the views, with no link** — not chosen first: a new row would wait for the operator's next sync, and the Engineer would build against the rulings of the last one. It is the fallback of r9.
4. **One rule file for the whole table, loaded at session start** — rejected: about 32 KB in every session, against a budget of 4096 bytes (D-169 r11).
5. **One view per ruling, with all its paths** — rejected: a session that opens `src/bin/rein` would load 23 files. By path it loads one, and one more for each parent directory that has rows.
6. **Let the reviewer rely on what the platform loads into it** — rejected: `git diff` and a pipeline load nothing, and the reviewer reads mostly the diff. The reader gives it the rulings by the list of changed files.
7. **Keep the census as the index** — rejected: its Command, Kind and Test columns are observations of one day, and its Paths cells carry notes. The index holds what stands, in a form a command reads.
8. **Generate the table from this file** — rejected by D-190 r8: no parser of the decision record. Which ruling stands is a judgment, and the Architect makes it once per decision.

### Impact
- Closes P-58 and P-59. Unlocks E-504 to E-507. New files: `.ai/blueprints/ruling-index.md`, `.ai/RULINGS.md`.
- Cost: one row per standing ruling with each decision, and one line when a ruling ends; about 90 generated files under `.ai/rulings/`; one recorded check that every Tier 2 and Tier 3 close replays.
- A task that moves a file which a ruling governs cannot close until the Architect has changed the row. That is one round trip, and it is the point: a ruling does not lose its subject unseen.
- Risk if wrong: a row misstates its ruling, and nothing checks that. The reviewer reads the ruling; the row cites it. The delivery adds text to the Engineer's context when a file is opened: the largest view today is 3547 characters, for `src/bin/rein`, and the views of its parent directories load with it.

### Rollback
Each task is one commit and reverts alone; the blueprint's §Rollback Plan gives the order. Removing the link `.claude/rules/rulings` stops the delivery at once and changes nothing else. `.ai/RULINGS.md` and the blueprint can stay as records that no command reads. A decision that orders the revert of E-505 retires the checks E-505 recorded, by name.

---

## D-192 — E-504 to E-507 as built: accepted at 7fc921d with no source change; the second security round for E-507 is ordered; one character rule for rule text and checks; `rein clean` takes the ruling link only when it is unused; a planted view is a recorded residual

**Date**: 2026-12-16

**Task**: E-504, E-505, E-506, E-507 (reviewed, not closed)
**Decision**: The Architect read the branch `feat/e-504-507-ruling-index` at 7fc921d against `.ai/blueprints/ruling-index.md` and accepts it as built. No source change is ordered. E-507 gets its second `security_engineer` round, scoped to the two fix commits. The four points of the handoff of 2026-12-16 13:48 UTC are ruled, and the blueprint is corrected in the same commit.

### Why needed
The first security round of E-507 ended `[SEC_BLOCKED]` at f347777 on F-E507-1. The Engineer fixed the finding and stopped, because a second round needs the Architect (`lean-core.md`, D-164 r6). The handoff also brings a reading of the blueprint that differs from its text (`rein clean`), a finding that is not built (F-E507-2), a wrong sentence in the blueprint's §Security, and the report on the Dependabot pull request that D-189 r7 asked for.

Read by the Architect: the handoff; `src/shared/rulings.mjs` and `src/shared/rulings-link.mjs` in full; the diff 670d041..7fc921d of `src/bin/rein`, `checks.mjs`, `cli-bookkeeping.mjs`, `recheck.mjs`, `review-checks.mjs`, `legacy-registry.mjs`, `rein-clean.mjs`, `record-store.mjs`, `task-synchronizer-mcp/index.js`, `reviewer.md`, both rulefiles and row C44 of the escape suite; `.ai/SECURITY.md` §"E-507 round"; T-RULINGINDEX-001; the stamps of the four tasks; the deny lists of `role-settings.mjs`.
Run at 70e01bf: `bash src/bin/rein rulings check` (`[RULINGS_OK] 169 rows, 88 views`); `rulings for src/bin/rein` (24 rows) and `rulings for no/such/path` (0 rows); `node --test` on the unit files `rulings`, `recheck`, `record-store`, `bookkeeping-commands` and `traversal-policy` (150 pass, 0 fail); the scorecard clause of E-505 (prints nothing); `rein doctor --fitness` (11 PASS, 1 FAIL on the Waiting row, 1 UNKNOWN); `rein doctor` (it prints the `[RULINGS_LINK]` line, since this checkout has the index and no link); a probe of `UNSAFE_CHAR_RE` with 19 characters.
Not run: the shell suites, `rein recheck`, `rein ci run`, any session for row C44. Not seen: GitHub, which this pane cannot reach.

### Rulings
1. **Accepted as built at 7fc921d.** The four tasks match the blueprint and D-191. Because no source change is ordered, the `[REVIEW_PASS]` stamps at 7fc921d stand. Still open: r2, the operator's CI run, the acceptance evaluator and row C44. Two things the build does that the blueprint did not say are ratified: `rein handoff` lists the changed `.ai/` paths with `--no-renames` (with rename detection a removed view beside a similar new one stayed out of the commit), and a build that throws inside the handoff is one `[RULINGS_FAILED]` note.

2. **The second security round for E-507 is ordered.** One dispatch at the tip of the branch, ending with one stamp. Its scope is what changed after f347777, which is b0bef56 and 7fc921d, and nothing else.
   - F-E507-1: no rule of the index and no `CHECK` summary carries text that a reader does not see. To observe on `rein rulings build`, `check` and `for`, and where a check is recorded.
   - F-E507-3: with `.claude` or `.claude/rules` linked out of the project, `rein sync`, `rein init` and `rein clean` make and remove nothing behind the link.
   - `rein init --check` gained a line at 7fc921d that no round has read: it writes nothing, in every state of the link.
   - The round writes F-E507-2 into T-RULINGINDEX-001 as residual 3, as r5 rules it, and the edge of r3 beside it.
   - A third round is not dispatched. A new gating finding comes to the Architect's pane by handoff (D-164 r6).

3. **One character rule for rule text and for checks, by Unicode property.** `UNSAFE_CHAR_RE` refuses the classes Cc, Cf, Zl and Zp and every Default_Ignorable_Code_Point. It replaces the hand-written list of D-176 addendum 1 r18, which let tag characters and five other invisible characters pass. It is one constant, and it guards the rule cell of a row and the summary of a `CHECK` stamp. A check whose command holds such a character, for example an emoji with U+FE0F, is refused when it is recorded; no stored check holds one. Observed by the Architect: the six characters of the finding and U+FE0F, U+3164, U+034F, ESC, U+202E and U+2028 are refused; no row of the index is.
   - **The edge, recorded.** A blank character that has a width (U+2800, U+00A0, U+3000) and a private-use character pass. A reader sees the gap, and neither spells a sentence. This is not a finding of the round, unless the round shows a session reading text from one.

4. **`rein clean` takes the link only when it is unused.** Unused means: it is the link Rein makes, and the project has no `.ai/RULINGS.md`. The blueprint's "`rein clean` removes it" was too short. A link in use would be a finding in every `rein doctor`, and the next `rein sync` would make it again. As built: the registry entry `unused-rulings-link` of kind `link` with the rule `unused-link`. The link is moved to the trash and its target is never touched. An entry of that name with another target is the operator's.

5. **F-E507-2 is a residual, and nothing is built for it.** An untracked file in `.ai/rulings/` is read through the link at once and is in no diff. Two things stand against it. `rein rulings check` reports any file the index does not produce, and E-505 records that command, so every later Tier 2 and Tier 3 close replays it. The Architect's handoff runs the build, which removes the file. A file that is taken away before the next close leaves no trace. The reviewer's step does not gain `rein rulings check`, for three reasons:
   - the reader the reviewer relies on, `rein rulings for`, reads the index and no view;
   - the Engineer's session has the same reach through an untracked `CLAUDE.md` in any directory of its lane, and no check reads that file, so the extra command would close one of two doors;
   - a stamp is as independent as the session that dispatches its agent (D-159 addendum 2 r7), and that trust is not changed here.

6. **Who can write `.claude/`: the blueprint's sentence is corrected.** The Engineer's Bash cannot write `<project>/.claude`, because the sandbox denies it. Of its file tool, the generated settings refuse only `.claude/settings.json` and `.claude/settings.local.json`. The sentence "the Engineer can already edit `.claude/rules/*.md`", in the blueprint and under "What was observed" in D-191, was read from those settings and never tried in a session: whether the platform itself asks before a file tool writes under `.claude/` is not known. The conclusion stands on the ground the security engineer named: a `CLAUDE.md` at the root or in a directory of the Engineer's lane reaches the same sessions with the same weight.

7. **The notes of the review.**
   - `rulings.mjs` is 240 lines against a target of 200, and the link is a second module of 86. Accepted: the number was a target, and nothing in either module is outside the blueprint.
   - `rein recheck --json` carries no ruling and no line about the index, like `--list`. That is the rule from now on. The DONE gate reads the stamp, and the stamp is unchanged.
   - Where `.claude/rules` is itself a link, `rein sync` and `rein doctor` name the entry `.claude/rules/rulings` and not the linked directory. Not fixed: on the operator's machines `.claude/rules` is the directory that `rein sync` fills. It stays a note.
   - The call of the doctor line in `src/bin/rein` has no test of its own; its helper has. Accepted. The Architect saw the line in `rein doctor` on this checkout.
   - The ENGINEER.md line reads "`.claude/rules/` and standing rulings load by file. Against one: stop, ask the Architect." Ratified at 2044 of 2048 bytes. "Ask" means a handoff, and each view says so in full.
   - `rein init --check` lists the link only when `rein init` would make or remove it. Ratified.

8. **No row is written with this entry.** r3, r4 and the second note of r7 are standing rules, and each is about a part whose task is not closed. D-191 r4 gives such a ruling its row at the review that follows the close. That review changes the index once and writes:
   - the rows of D-191 r5 to r9, and the rows of r3, r4 and r7 of this entry;
   - the link of E-505's `rein rulings check` clause to D-191 r5;
   - the link of the scorecard clause to D-169 r11, D-170 r15 and D-172 r16 (D-191 r13).
   If C44 is FAIL, the rows of D-191 r8 and r9 and of r4 are not written. This entry ends no ruling: D-176 addendum 1 r18 still holds, and r3 refuses more than it did.

9. **The Dependabot pull request** (D-189 r7). Reported by the Engineer, not seen by the Architect: #82 was closed by Dependabot and superseded by #86, so no `recreate` comment was needed. #86 changes the six workflow files and `src/templates/ci/pins/actions.yml`, and `ci.yml` and the table get the same `actions/setup-node` line. That is D-189 r6 at work on a real pull request, and D-189 r7 is done. One job of #86 is CANCELLED (`macos-latest, node 22, 1/4`), so it is not green. The Engineer re-runs that one job: the pull request's own run is what D-188 r9 waits for, and a cancelled job is not a result. On green, D-188 r9 applies as written. A second cancel or a failure comes to the Architect.

10. **The effort level stays the operator's order** (D-187 r5). During this review the operator wrote that the 5-hour limit was reached, and that it is reached fast at `max`. That is the first observation for P-54; it is not a number yet. The Architect changes nothing, because the operator ordered the level on 2026-12-14.
    - Recommended: `high` as this project's level for the Architect, and `max` set with `/effort` in the pane for a design session. A review like this one does not need `max`.
    - On the operator's word the Architect files the decision that ends D-187 r5, takes its row out of the index, retires E-497#6 by that decision and sets the key in `.ai/roles.json`. It takes effect at the next start of the pane.

11. **What is next.**
    - **Engineer**: the round of r2. Then, on the operator's signal, `rein ci run` at the tip and the acceptance evaluator for the four tasks. E-504, E-505 and E-506 close on `[ACCEPT_PASS]`. E-507 closes after the operator's escape-suite run shows C44 as PASS or FAIL (D-191 r12). If C44 is FAIL, f347777 and 7fc921d are reverted on the branch and b0bef56 stays: the character rule guards the index on either route. #86 as in r9.
    - **Operator**: after the round of r2, the CI signal and one run of the escape suite on the final tip. `/usage` in each pane for P-54. The word on r10.
    - **Architect**: after the close, the rows of r8. The other route, if C44 is FAIL (D-191 r9). P-54.

### Alternatives considered
1. **Build the reviewer's `rein rulings check`**, the security engineer's option for F-E507-2 — rejected in r5.
2. **Fix the message for a linked `.claude/rules` now** — rejected: a source change after the review moves the tip, and all four tasks would need their review again, for a wording in a setup the operator does not have.
3. **Write the rows of D-191 r5 to r9 now** — rejected: D-191 r4 puts them after the close, when the checks they name are recorded, and the rows of r8 and r9 depend on C44.
4. **Lower the Architect's effort level now** — rejected: it is the operator's order (D-187), and ending it is a decision of its own.

### Impact
- Unlocks: the second security round; after it the operator's CI run and escape-suite run.
- The blueprint `ruling-index.md` is corrected in this commit; its header names the points.
- Risk if wrong: r5 leaves a planted view unseen between two closes. That is reach the Engineer's session already has, and the replayed check bounds how long such a file can stay.

### Rollback
None for the review record. r2: a round that is not wanted is not dispatched, and E-507 then cannot close. r4: change the rule of the registry entry. The blueprint edits revert with this commit.

---

## D-193 — F-E507-5 does not gate the ruling-index branch and gets a task of its own; the Architect is launched at effort `high`, and a design turn runs at `max` through the blueprint skill

**Date**: 2026-12-16

**Task**: E-504 to E-507 (unchanged); E-508, E-509 (new)
**Decision**: The branch `feat/e-504-507-ruling-index` stays at 7fc921d and goes to the operator's CI run. `rein init --check` is fixed for a linked `.claude` in a later task. The Architect's effort level is set by the kind of turn, with the platform's own switch: `high` at launch, `max` for the turn in which the blueprint skill runs.
**Ends**: D-187 r4, D-187 r5

### Why needed
Two things arrived on 2026-12-16.
- The Engineer's handoff of 14:34 UTC: the second security round of E-507 is `[SEC_CLEARED]` at d6966ab, and it found F-E507-5 and F-E507-4, both P3. The Engineer asks whether F-E507-5 gates the branch, because D-192 r2 says "`rein init --check` writes nothing, in every state of the link".
- The operator reached the 5-hour usage limit with the Architect at effort `max` (D-192 r10), and asked whether the Architect can switch between `max` and `high` by itself, depending on the work.

Read by the Architect: the handoff; the skill's frontmatter in `src/claude/skills/blueprint-writer/SKILL.md`; the rows and live checks that state D-187. Read on 2026-12-16 through the fetch agent: `model-config.md` and `skills.md` under `https://code.claude.com/docs/en/`. Both passages on effort came back as an extraction of a long page, so their wording is as the tool returned it. Not read: `_init_check`; the finding is taken from the round's record in `.ai/SECURITY.md`.

### What the platform's pages say
- The level of a session is set by `/effort`, the `/model` picker, the `--effort` flag, the variable `CLAUDE_CODE_EFFORT_LEVEL`, or the settings. The first that applies wins, in this order: the variable, a level picked in the session, the flag, the settings, the model's default.
- A skill's frontmatter key `effort`: "Effort level for the rest of the current turn. Overrides the session effort level, but not the `CLAUDE_CODE_EFFORT_LEVEL` environment variable." Its values are `low`, `medium`, `high`, `xhigh` and `max`.
- "Include `ultrathink` anywhere in your prompt to request deeper reasoning on that turn without changing your session effort setting."
- No page names a way for the model to change the level of its own session, and the Architect has no tool that does it.
- Not stated, and not observed in a session: whether the key takes hold when the model calls the skill, as it does when the user calls it.

### Rulings: the finding
1. **F-E507-5 does not gate the branch.** The flaw is on `main`: `_init_check` copies a linked `.claude` or `.claude/rules` into its scratch project as the link, and the scratch sync then writes into the link's target. The line that E-507 added writes nothing. D-192 r2's sentence is read as that line. As a statement about the whole command it is false in this one state, and the round was right to say so. The branch stays at 7fc921d, so every stamp stands. The operator's CI run and the escape-suite run can start.

2. **It is fixed in E-509, Tier 3, together with F-E507-4.**
   - `rein init --check` reads and writes nothing behind a link at `.claude` or `.claude/rules`. The scratch copy does not hold the link, and one line names the place that was not checked.
   - `linkState` answers `foreign` when `.claude` is a link, also when the linked directory has no `rules/`. The module alone then makes nothing there, and `rein init --check` lists no link that `rein init` would not make.
   - Why a task and not a residual: `--check` is the command an operator runs first in a project that is not trusted yet, and a link committed at `.claude` chooses where it writes.
   - Why Tier 3: the install, and a write outside the project. One `security_engineer` round, scoped to the two findings.

### Rulings: the effort level
3. **The level follows the kind of turn, and the platform switches it.**
   - The Architect is launched at `high`.
   - The skill `blueprint-writer` carries `effort: max`. A turn that designs runs at `max` from the call of the skill on. The rulefile says that a design starts with the skill.
   - Any other turn that needs `max` gets it from the operator: `ultrathink` in the prompt for one turn, or `/effort max` for the session.
   - Rein builds nothing for this: two values and one line of a rulefile (D-182 r7). E-508 carries them.

4. **This project, now.** `.ai/roles.json` says `"effort": "high"` with this decision. It takes effect at the next start of the Architect's pane. Until a version with E-508 is installed, the skill does not raise the level: a design turn before that needs the operator's `ultrathink` or `/effort max`.

5. **What ends, and the checks.** D-187 r4 (the default binding writes `max`) and D-187 r5 (this project's Architect runs at `max`) end here, and their rows leave the index in this commit. E-497#7 and E-497#6 are retired by this decision: each stated `max`. E-497#6 was the only check that ran the launch line. E-508's Acceptance runs that line again with the new value, and the Architect links the recorded check at the review. D-187 r1 to r3 stand: the key, its closed set of values and the flag do not change.

6. **Rows.** Written now: r4, for `.ai/roles.json`. The rows of r3 are about parts that E-508 builds, and the row of r2 about what E-509 builds; they come at the review after the close (D-191 r4).

7. **D-171 r2 stands.** The model does not change, and a design turn keeps `max`: planning is not routed down. P-54 stays open for routing by tier and still waits for `/usage` numbers.

8. **Order.** E-508 and E-509 share one branch from `main`, cut after the ruling-index branch is merged: one commit each, review at the tip, one security round for E-509, one pull request, and CI on the operator's word.

### Alternatives considered
1. **Fix F-E507-5 on this branch** — rejected: the flaw is older than the branch, and a source change moves the tip, so four tasks would need their review again.
2. **Record F-E507-5 as a residual** — rejected in r2: a dry run must not write, least of all where a committed link points.
3. **Keep `max` at launch and lower it by hand** — rejected: the cheap level must be the one that needs no hand. Most Architect turns are reviews and bookkeeping.
4. **A second skill that only raises the level** — rejected: the scorecard counts skills, and `ultrathink` does the same for one turn.
5. **Give the design to a subagent at `max`** — rejected: a subagent starts without the session's context, so the part that knows least would make the design.

### Impact
- Unlocks: the operator's CI run and escape-suite run on the ruling-index branch; E-508 and E-509 after its merge.
- Cost: from the next start of the pane, Architect turns that are not designs run at `high`. Until E-508 is installed, a design turn is at `high` too unless the operator raises it.
- Risk if wrong: the skill's key does not take hold when the Architect calls the skill. Then a design turn runs at `high`, and the operator raises it by hand as before E-508.

### Rollback
`"effort": "max"` back in `.ai/roles.json` and in the template, and the key out of the skill. A decision that does this writes the rows of D-187 r4 and r5 again. E-509 reverts with its commit.

---

## D-194 — E-509's second security round is ordered, as one dispatch at the tip that is also E-510's round; F-E509-2 is fixed on this branch as E-510; `rein init --check` follows no link inside `.claude` and prints no control byte of the project

**Date**: 2026-12-21

**Task**: E-509 (round 2); E-510 (new); E-508 (unchanged)
**Decision**: F-E509-2 is built on the branch `feat/e-508-509-effort-init-check` as its own Tier 3 task, E-510, the third commit. One `security_engineer` dispatch at the tip after that commit is the second round of E-509 and the one round of E-510. `rein init --check` gets two rules that close what the round found as a class: no link inside the scratch copy, and one filter on the output.

### Why needed
The Engineer's handoff of 2026-12-21 10:22 UTC: the first security round of E-509 ended `[SEC_BLOCKED]` at ce24835 on F-E509-1, which is fixed at ed86358. A second round needs the Architect (`lean-core.md`, D-164 r6). The round also reported F-E509-2, the rest of F-E507-5: a link inside a real `.claude` is copied into the scratch project as a link, and the scratch sync writes through it. The Engineer asks whether that is a clause of E-509 on this branch or a task of its own.

Read by the Architect: the handoff; `.ai/SECURITY.md` §"E-509 round"; T-INITCHECK-001; the diff of ed86358; `_init_check`, `_generated_surface`, `_surface_digest`, `_surface_changes`, `_project_version` and `_prune_plugin_copies` in `src/bin/rein`; `readProjectVersion` in `src/shared/project-upgrade.mjs`; the cases E-509.01 to E-509.05 in `tests/suites/rein_sync_test.sh`; the record of E-509 in `.ai/state.json`.
Run: nothing. Every statement below about what the command does is read from the source or taken from the round's record. The round ran pasted copies of the steps and no real `rein` command.

### Rulings
1. **The second round for E-509 is ordered, and it is one dispatch with E-510's round.** It runs at the tip of the branch after E-510's commit and records one stamp for each task. Its scope is what changed after ce24835: ed86358 and the commit of E-510, and nothing else.
   - F-E509-1: no byte of a link's target reaches the output of `rein init --check`.
   - r3: with a link inside `.claude`, `rein init --check` changes nothing behind it. To observe with the real command, not with pasted steps.
   - r4: no control byte of the project reaches the output.
   - The round does not list writers of the scratch sync and does not look for further sources of project text. r3 and r4 are properties: the scratch copy holds no link, and the output passes one filter. A finding is a case where a property does not hold.
   - A third round is not dispatched. A new gating finding comes to the Architect's pane by handoff (D-164 r6).
   - A round at ed86358 alone is not dispatched: its stamp would not cover the tip after E-510.

2. **F-E509-2 is fixed on this branch, as the task E-510, Tier 3.**
   - Why this branch: ed86358 already moved the tip, so E-508 and E-509 need their reviewer and their acceptance again, and E-509 needs a second round. A third commit adds one reviewer and one acceptance dispatch. A branch of its own would add a round, a CI run and a pull request. D-193 rejected a fix on the earlier branch because that tip carried standing stamps; this tip carries none.
   - Why a task and not a clause of E-509: a task's text is not changed after it is added, and the acceptance evaluator reads its clauses from the task. A clause that stands only in a decision is observed by no one.
   - Why not a residual: D-193 r2. A dry run that writes where a committed link points is the same flaw as F-E507-5, one level down.

3. **`rein init --check` reads and writes nothing behind a link inside the project's `.claude`.** This widens D-193 r1 from two named places to every link.
   - After `.claude` is copied, every symbolic link is deleted from the scratch copy, before anything runs there. No step of the scratch sync can then follow a link of the project, whichever step it is.
   - What the scratch sync makes in the place of a deleted link is removed before the digests are compared, as E-509 does for `.claude/rules`. The check reports no change for a place it did not check. `.claude/rules` becomes one case of this rule; `.claude` itself linked stays as E-509 built it.
   - The project's side needs no change: `_generated_surface` lists with `find -type f` and follows no link.
   - One more line of the output gives the number of links left out, and no name and no target: both are the project's text. Not counted: `.claude/rules`, which has its line from E-509, and `.claude/rules/rulings`, which `rein init --check` asks for by name (D-192 r7).
   - `cp -RLp` is not used. It reads behind the link: a link to a home directory copies that directory into the scratch project.

4. **No line of `rein init --check` carries a control byte from the project.** The output of the command passes one filter that drops the bytes 0x00 to 0x1F, other than the newline that ends a line, and 0x7F. The exit status is unchanged.
   - Why: F-E509-1 was one source of project text in this output, and reading the function shows others. The head line prints `project.rein_version` of `.ai/state.json` as `readProjectVersion` returns it, with no check of its shape. The `refresh` lines print file names under `.claude`. Neither was run by the Architect or by the round.
   - One filter at the output, and not one per source: a later line that prints project text is covered without anyone seeing it.
   - Only `--check`: it is the command for a project that is not trusted yet (D-193 r2). `rein init` itself writes into the project and is not a dry run.
   - The `not checked` lines keep the form of ed86358 and r3: with the filter a target could be printed safely, but a target is of no use to the operator that `ls -l .claude` does not give.
   - The bytes are those of T-HITL-001. The wider rule of D-192 r3 is for text a session reads; this text goes to a terminal.

5. **E-510's suite cases.** E-510.01 (a linked `settings.json`) must fail before the commit: the round changed the target's file with the settings writer. E-510.02 (a linked `agents` directory) pins the same rule for a directory. If the real command does not reach `_prune_plugin_copies` in the scratch run, the case passes before the commit too. It stays: the round's proof used pasted steps, and a directory is deleted and restored differently from a file. The reviewer reads this as ruled (D-088).

6. **Rows.** No row is written with this entry. r3 and r4 are standing rules about a part E-510 builds; their rows come at the review after the close (D-191 r4), with the row of D-193 r2. D-193 r1 is not ended: r3 contains it. This entry ends no ruling.

7. **Order.**
   - **Engineer**: build E-510 as the third commit. At the tip: the reviewer for E-508, E-509 and E-510, the dispatch of r1, then the acceptance evaluator for the three. Close on the operator's CI signal; one pull request.
   - **Operator**: the CI signal for the branch after the round is `[SEC_CLEARED]`.
   - **Architect**: after the close, the rows of r6 and of D-193 r3, and the link of E-508's recorded launch check (D-193 r5).

### Alternatives considered
1. **A round now at ed86358, and E-510 on its own branch** — rejected in r1 and r2: two rounds, two CI runs and two pull requests for one function.
2. **A clause of E-509 by this decision** — rejected in r2: no evaluator observes it.
3. **`cp -RLp`**, the round's second option — rejected in r3.
4. **Name each link in the `not checked` line**, as the round proposed — rejected in r3: a name is project text. The count says that something was left out, and `find .claude -type l` lists it.
5. **Check the shape of the version in `readProjectVersion`** — rejected: it closes one source. The file names stay open, and so does the next line someone adds.
6. **Leave r4 out and wait for the round to find it** — rejected: that is the third round D-164 r6 exists to prevent.

### Impact
- Unlocks: E-510, then the round, then the operator's CI run.
- E-508 is not touched. Its stamps are taken again only because the tip moved.
- Risk if wrong: r4 hides a control byte that an operator wanted to see in a file name. The name is on disk. r3 leaves a linked place unreported except by its count; `rein init` still writes there, and the line says so.

### Rollback
E-510 reverts with its commit; E-509 then stands as at ed86358, and its round 2 is dispatched at that tip with the scope of ed86358 alone. The task E-510 is closed as not built by a decision that says so.

---

## D-195 — The npm audit fix is E-511, Tier 2, and carries the SDK bump of #90; 7807c38 gets no review after the merge; the stamps cover the tip that is merged; E-508 to E-510 as built: accepted, with their rows

**Date**: 2026-12-24

**Task**: E-511 (new); E-508, E-509, E-510 (closed, reviewed as built)
**Decision**: The lockfile change of 58b35d6 is the task E-511, Tier 2, on its branch and pull request #89, and the SDK bump that Dependabot proposes in #90 is its second commit. The commit 7807c38, which reached `main` after the stamps of E-510, gets no reviewer, acceptance or security dispatch. From now on the stamps cover the tip that is merged. E-508 to E-510 are accepted as built and the rows owed since D-193 and D-194 are written.

### Why needed
The Engineer's handoff of 2026-12-23 11:45 UTC and its message of 2026-12-24 ask for two rulings: a task and a tier for the npm audit fix, and whether 7807c38 needs a review now. The message adds that the branch is pull request #89, that two macOS shards of its hosted run never got a runner, and that Dependabot opened #90 (npm) and #91 (actions). Owed by the Architect since 2026-12-21: the rows of D-194 r3 and r4 and of D-193 r2 and r3, the link of E-508's launch check, and a ruling on the residuals R-E510-1 and R-E510-2.

Read by the Architect: the two handoffs; the diffs of 58b35d6 and 7807c38; the diff 423cb06..c06a1c4 of `src/bin/rein`, `src/shared/rulings-link.mjs`, `src/templates/roles.json` and the blueprint skill; the titles of the suite cases E-509.01 to .05 and E-510.01 to .04, not their bodies; `package.json`, the SDK's entry in `package-lock.json`, `.github/dependabot.yml`, the audit job of `nightly.yml`; `rein recheck --list` for E-508 to E-510.
Run: the array idiom of 7807c38 on bash 5.3.9, with an empty and a two-element array. Nothing else.
Not seen: the pull requests #89, #90 and #91, the hosted runs and the npm registry. GitHub and the registry are closed to the Architect's sandbox. What this entry says about them is the Engineer's report.

### Rulings: the audit fix
1. **The audit fix is E-511, Tier 2.**
   - Not Tier 1: the lock decides which code CI and a checkout load. That is a change of behaviour, even when no file of Rein's changes.
   - Not Tier 3: the root lock does not reach an installed Rein. No `src/mcp/*/package-lock.json` is tracked, the one server's `package.json` asks for the SDK as `*`, and the install resolves it on the operator's machine. The root lock reaches CI (`npm ci --ignore-scripts`) and the checkout.
   - Read, not run: Rein imports `server/index.js`, `server/stdio.js` and `types.js` of the SDK. cross-spawn is imported by the SDK's `client/stdio.js`, and hono by its HTTP transport. So neither updated package should be loaded by Rein's server.
   - Precedent: bd5ae28, `[TIER_2]`, cleared an earlier audit and moved the SDK to 1.32.2 in one commit.
   - The supply-chain question is a clause the evaluator runs, not a security round: every `resolved` line is on `registry.npmjs.org`, `npm ci` checks each tarball against the lock, and `npm audit signatures` checks the registry's signatures.

2. **The SDK bump of #90 is the second commit of E-511.** The root `package.json` pins the SDK exactly, so the bump is one line there with its lock entries. It reaches the same places as r1, and it changes the same lockfile, so #90 would need a rebase, a task, a review and a hosted run of its own after #89.
   - The Engineer makes the commit by hand, to the version #90 names. #90 is not merged. If Dependabot does not close it after the merge, the Engineer closes it with a comment that names E-511.
   - If a suite fails with 1.32.3, the Engineer stops and hands off. The fix of 58b35d6 does not wait long for it: the Architect then rules the bump out of the branch.

3. **The merge of #89 waits for a result of every required job.** A job that never got a runner has no result; it is run again, as D-192 r9 ruled for a cancelled job. No required check is bypassed, and nobody is asked to.
   - #91: D-188 r9 as written, if it changes only action pins. Anything else in it comes back by handoff.

### Rulings: 7807c38
4. **No reviewer, acceptance or security dispatch for 7807c38.**
   - The diff is two lines of `_init_check`: `"${cut[@]}"` becomes `${cut[@]+"${cut[@]}"}` in both loops. For an array with elements the two forms give the same words; run on bash 5.3.9, an element with a space stays one word. For an empty array the new form gives nothing on every bash, where the old one ended the command on bash 3.2. `cut` is the only array of the function that is expanded while it may be empty.
   - The acceptance clauses were observed again at this commit: the Engineer reports `rein recheck` at 7807c38 with 42 holding, and E-508#1 to #4, E-509#5 and E-510#5 are among the recorded checks.
   - The behaviour was observed on both shells: reported, hosted CI green at 7807c38 on Linux and on macOS, where the suite failed before the commit.
   - D-194 r3 and r4 are properties, and the commit changes neither: the same names are deleted, and the filter is not touched. So there is no finding, and D-194 r1 stands: no third round.
   - What a reviewer could still add is a missing test. There is none to add at a cheaper layer (D-088): the macOS shard is the test, and it failed.

5. **The stamps cover the tip that is merged** (standing, row written). A commit that changes a file outside `.ai/` after a task's `[REVIEW_PASS]` or `[ACCEPT_PASS]` gets `reviewer` and `critic_acceptance` again at the new tip, for the task the commit names, before the merge. This holds also when the task is closed.
   - The Engineer may ask the Architect by handoff to waive it, before the merge. r4 is such a waiver, given late.
   - A security round is repeated only on the Architect's word (D-164 r6); for a Tier 3 task the handoff asks before the merge.
   - Why: D-169 r1 merges on `[ACCEPT_PASS]` recorded, and D-172 r22 checks review at the close. A commit after the close passed both. #88 was merged with a tip no stamp covered, and the question came after the merge, when a FAIL could only open a new task.
   - Not built: no gate refuses such a merge. If it happens again, the Architect rules on a check in `rein done` or in the merge step.

### Rulings: E-508 to E-510 as built
6. **Accepted as built at c06a1c4.** The tree matches D-193 r2 and r3 and D-194 r3 and r4: the default binding and the template write `high`; the skill carries `effort: max`; `_init_check` leaves a linked `.claude` out, deletes every link from the scratch copy before the scratch sync and removes what the sync made there before the digests; one line gives the count; the output of `--check`, stderr included, passes one `tr` filter and the status is kept through `PIPESTATUS`; `linkState` asks `.claude` and `.claude/rules` with `lstat`.
   - Rows written: D-193 r2, D-193 r3 (checks E-508#1 and E-508#2), D-194 r3, D-194 r4. The row of D-193 r4 gets E-508#3, the launch line of this project (D-193 r5).
   - E-509#5 and E-510#5 join no row: each counts the names of suite cases and states no ruling (D-191 r7).
   - The reviewer's note that no suite pins E-508's two values is answered by the two linked checks.
   - Corrected with the next task that changes `tests/suites/rein_sync_test.sh`, no task now: E-509.04 asserts only an absence, and the skip line of the E-507 guard names only E-507.10 while the E-509 and E-510 cases sit inside it.
   - Not ruled: the failures of concurrent runs of `rein_sync_test.sh` during the review. Every lone run and the CI run passed. A failure of a lone run or of a CI run comes back by handoff.

7. **R-E510-1 and R-E510-2 are accepted residuals, P4, no task.**
   - R-E510-1: U+009B passes the byte filter. D-194 r4 chose the bytes of T-HITL-001, which carries the same residual; a filter that knew UTF-8 would have to decode names that need not be UTF-8.
   - R-E510-2: a newline in a file name under `.claude` splits one report line. Every piece keeps a fixed prefix, so no piece reads as a line of another kind.

8. **Order.**
   - **Engineer**: the second commit of E-511 (r2); `rein review 2` at the tip; the pull request #89 on the operator's CI signal, merged per r3; then #90 per r2 and #91 per r3.
   - **Operator**: the CI signal for #89. Still open from 2026-12-21: `bash install-rein.sh` then `rein sync` in this repository, a restart of the Architect's pane for `high`, and `/usage` before and after one task, for P-54.
   - **Architect**: nothing is owed after this entry but P-54.

### Alternatives considered
1. **Tier 3 for the lockfile, as "the install"** — rejected in r1: the root lock does not reach an install, and the evaluator's clause observes what a round would.
2. **Tier 1, a chore** — rejected in r1.
3. **#90 as its own task after #89** — rejected in r2: a second review and a second hosted run, with macOS runners short, for one line of the same file.
4. **One `reviewer` dispatch for E-510 at `main`** — rejected in r4: the diff is two lines the Architect read in full, and both behaviours are observed at the commit.
5. **A third security round scoped to 7807c38** — rejected in r4: no property of D-194 changed.
6. **Leave late commits to the Engineer's judgement of size** — rejected in r5: the judgement of what needs no review is the Architect's, and it costs one handoff.

### Impact
- Unlocks: E-511, then the Nightly audit, then #91.
- This entry ends no ruling. Five rows are added and one gets its check.
- Risk if wrong: r1's reading of what the SDK loads is not run; if Rein's server does load cross-spawn or hono, clause (f) of E-511 and the hosted run are what observe it. r4 rests in part on reported runs the Architect did not see.

### Rollback
E-511 reverts with its two commits, or with the second alone; the Nightly audit then fails again on cross-spawn. r5 is ended by a decision that removes its row. The rows of r6 are pointers and are removed with the rulings they cite.

---

## D-196 — E-511 clause (d) is corrected: the workspace link is not a tarball, and the clause counts only what npm fetches

**Date**: 2026-12-24

**Task**: E-511
**Decision**: Clause (d) of E-511 was written wrong by the Architect and now reads as r1. Nothing else of E-511 or of D-195 changes.

### Why needed
The Engineer's message of 2026-12-24: clause (d) prints 1 and cannot pass. The one line is `package-lock.json:1081`, `"resolved": "src/mcp/task-synchronizer-mcp"` with `"link": true`, the lock's entry for the repository's own workspace.

Read and run by the Architect: `grep '"resolved"' package-lock.json | grep -v 'https://registry.npmjs.org/'` at 672ef2d prints that one line. The Architect wrote the clause in D-195 without running it. Reported by the Engineer, not checked: the line is the same at c06a1c4 and at 58b35d6.

### Rulings
1. **Clause (d) of E-511 now reads**: `grep '"resolved"' package-lock.json | grep -v 'https://registry.npmjs.org/' | grep -vc '"resolved": "src/mcp/'` prints 0.
   - What the clause is for does not change: no package of the lock is fetched from a place other than the npm registry. A path under `src/mcp/` is this repository's own directory and fetches nothing.
   - The form stays a count, so the evaluator can record it as a check.
   - The Engineer's dispatch of `critic_acceptance` for E-511 names this ruling; the evaluator observes (d) in this form. A task's text is not changed after it is added (D-194 r2), so the correction stands here, as D-172 did for E-463 and D-174 for E-473.

2. **Noted from the same message, no ruling needed.** #91 changes only action pins and its SHA matches the tag: D-188 r9 applies, and D-195 r3 for the shard without a runner.

### Alternatives considered
1. **The Engineer's form, "prints that one line and nothing else"** — the same meaning; rejected only because a count is a recordable check.
2. **A new task with the corrected text, and E-511 closed as superseded** — rejected: a built and kept task is not superseded (D-159 addendum 2), and one clause is corrected by a decision.
3. **Drop clause (d)** — rejected: clause (e) checks tarballs against the lock, and only (d) says where the lock points.

### Impact
- Unlocks: the acceptance run of E-511.
- This entry adds and ends no standing ruling; no row.

### Rollback
None needed: the entry changes how one clause of one task is read.

---

## D-197 — The two hook lines of `rein doctor` are removed, not repaired (E-512); the doctor sample is brought in line and tied to the id table; the macOS shards stay required

**Date**: 2026-12-24

**Task**: E-512 (new); E-511 (closed, read as built)
**Decision**: `rein doctor` stops printing `Stop hook:` and `PostToolUse hook:`. The recorded sample of the app contract is corrected in the same task and gets one unit row. Nothing changes for the macOS shards.

### Why needed
The Engineer's handoff of 2026-12-24 16:48 UTC: #89 and #91 are merged, #90 is closed, and `rein doctor` reports two hooks as missing that the plugin provides. It also asks whether anything changes for the required macOS shards while GitHub is short of runners.

Read by the Architect: the handoff; `src/bin/rein` 3861 to 3885 and 1018 to 1046; `_dr_lines`; `tests/fixtures/release/doctor-sample.json`; `docs/app-contract.md` §5; the installed plugin's `hooks.json`; this project's `.claude/settings.json`.
Run: `rein doctor` and `rein doctor --json` here, and each command of E-512's Acceptance on today's tree (before the fix they print 2, 2 and 1, 3, 4, 0).
Not seen: the pull requests and the hosted runs; they are the Engineer's report.

### Rulings
1. **The two lines are removed.** They ask whether the project's `.claude/settings.json` has a `Stop` and a `PostToolUse` entry. Rein registers there only the seatbelt on `PreToolUse`; the plugin's table holds the other events, and the records `claude_plugin` and `waiting_signal_registered` already report that table. A third check of the same table would be a second source for one fact.
   - Observed: the lines join the record `settings_json`, whose status stays `ok`. So the alarm is text and a wrong fix (`rein install`), and no status changes with the removal.
   - The line `agent teams:` and the record id stay: the project's settings do carry that key.
   - Tier 2: the output of a command changes, and no hook, install step or boundary does.

2. **The sample is corrected, and one row keeps it so.** `doctor-sample.json` is the recorded document that the app contract links. No test reads it any more, and it drifted: it holds the two lines as `yes`, and four ids the table `src/shared/doctor-scopes.json` no longer has (`safe_exec_gate`, `gate_override`, `classifier_backstop`, `gate_dependencies`). The line "pinned 1.32.2" that E-511's reviewer noted is in one of those records and leaves with it.
   - One row in an existing unit file fails when the sample holds an id the table lacks (D-088: the cheapest layer; no new suite).
   - Not ordered: recording the whole sample again from a fixture project. The row covers ids, not every line; if the Engineer finds it cheaper to record again, that satisfies the task too.

3. **Observed, not ordered here.** `src/templates/SEED.md:26` and `src/contracts/05_HANDSHAKE.md`, `10_OWNERSHIP.md` still say that a Stop hook stamps `.ai/SESSION.md` and a PostToolUse hook appends `.ai/LOG.md`. Whether those files are still delivered was not read. The Engineer says in the closing handoff what it finds; no change to them in E-512.

4. **The macOS shards stay required.** Three days ago the shard was the only place that showed the bash 3.2 fault of 7807c38, and D-195 r4 relied on it as the test. The shortage costs re-runs and no result is wrong. The red runs on `main` at 1ae7d35 and 00aa3b2 gate nothing; the Engineer re-runs them when a runner is there, with the next push at the latest.
   - If a pull request waits more than a day for a runner, it comes back by handoff, and the choice (which checks are required) goes to the operator: it is a setting of the repository.

5. **E-511 as built**: read at 53c3cc9, one line of `package.json` and the lock, nothing else. Clause (f) named `rein ci run --only`, which the evaluator must not run (D-177 r2); the clause was the Architect's error, and the one run it caused agrees with the Engineer's.

6. **Order.**
   - **Engineer**: E-512 on `chore/handoff-2026-12-24` or a branch from it; `rein review 2`; one pull request on the operator's CI signal.
   - **Operator**: relaunch both panes; `/usage` before and after E-512, which is an ordinary Tier 2 task and gives P-54 its baseline; the 8 legacy artefacts `rein clean` lists.
   - **Architect**: P-54 on those numbers.

### Alternatives considered
1. **Point the two lines at the plugin's `hooks.json`** — rejected in r1.
2. **Delete the sample and its link in the contract** — rejected: the contract promises a recorded document, and an app's author reads it.
3. **Make the macOS shards optional now** — rejected in r4.

### Impact
- Unlocks: E-512, and with it the cost baseline of P-54.
- This entry adds and ends no standing ruling; no row.
- Risk if wrong: an app shows the `line` of `settings_json` and someone misses the two lines. They were false in every project synced since the hooks moved.

### Rollback
E-512 reverts with its commit.

---

## D-198 — The stale hook and ownership texts in five delivered files are corrected in E-513 (Tier 1); the two timing failures under load change nothing

**Date**: 2026-12-28

**Task**: E-513 (new); E-512 (closed, read as built)
**Decision**: The lines that describe a Stop hook stamping `.ai/SESSION.md` and a PostToolUse hook appending `.ai/LOG.md` leave the three delivered files, with four more untrue lines found in the same pass; no check, limit or required job changes for the two timing failures.

### Why needed
The Engineer's handoff of 2026-12-28 10:32 UTC closes E-512 and answers D-197 r3: the three files are still delivered and their hook texts look untrue. It also reports five checks that failed once under load.

Read by the Architect: the handoff; `git show --stat 4240024` (four files, 16 lines in, 9 out, as the handoff says); the three files in full; `hooks/` (seven scripts) and `src/` searched for `SESSION.md` and `LOG.md`; `src/shared/cli-bookkeeping.mjs:92`; `src/templates/RULES.md` 18 to 28; `src/contracts/21_TOKEN_SAVER_MODE.md` 10 to 24; this project's `.ai/SEED.md` and `.ai/RULES.md`.
Run: each command of E-513's Acceptance on today's tree (before the fix they print 5, 0, 2, 0 and 1, 1 and 0, 1).
Not seen: the reviewer's and the evaluator's work on E-512 beyond their stamps in the handoff; the two full CI runs and the load figure.

### Rulings
1. **The finding holds.** No script in `hooks/` names `SESSION.md` or `LOG.md`. Nothing in `src/` writes `SESSION.md`; `rein archive --logs` only moves one that exists. `LOG.md` gets its line from `rein done` (`cli-bookkeeping.mjs:92`), and `rein archive --logs`, `rein clean --project` and the agent `security_engineer` write there too. So five lines in the three files are untrue.

2. **E-513, Tier 1, corrects them, and four lines more.**
   - `src/templates/SEED.md`: the section "Session Stamp" leaves.
   - `src/contracts/05_HANDSHAKE.md`: rule 2 leaves and the rules are renumbered.
   - `src/contracts/10_OWNERSHIP.md`: the section "Auto-managed" names only `.ai/LOG.md`, appended by `rein done`. In the same file: `.ai/DECISIONS.md` moves from the Engineer's list to the Architect's (`rein decide` is in ARCHITECT.md and not in ENGINEER.md); `.ai/DIGEST.md` moves from "Human-fills" to "Generated" (D-159); the stamp names under Rules become `REVIEW_PASS` and `ACCEPT_PASS` (D-169 r8).
   - `src/templates/RULES.md:24`: the Engineer closes a task with `rein done`, which appends the `LOG.md` line and regenerates `TASKS.md`. Today the line orders a hand update of both. The stray "es." on line 25 goes in passing.
   - `src/contracts/21_TOKEN_SAVER_MODE.md:15`: the sentence on four preflight reads leaves; there is no preflight step since E-460.
   - **Why Tier 1**: text only. No command, hook or install step changes. Nothing loads `~/.rein/contracts` into a session: outside `.ai/` the tree is named by the install mirror, the orphan check of `rein doctor` and one test that reads `40_DEVOPS.md`. The `DECISIONS.md` line describes a boundary that ARCHITECT.md and the sandbox already hold, and moves none.
   - **Not ordered**: `SESSION.md` in `src/templates/_gitignore` and in `ROTATED_LOGS` stays, since an older project may still hold the file and E-467.02 tests the move. No audit of the other contracts and templates: the two extra files came from the search for the same two names, and the rest was not read.

3. **Existing projects keep their copies.** `rein init` copies `SEED.md` and `RULES.md` only when they are missing. This project's `.ai/SEED.md` loses the same section with this entry, by the Architect; `.ai/RULES.md:29` here already says "through `task-synchronizer-mcp`, never by hand" and stays.

4. **The timing failures change nothing.** One run failed five checks at a load of 21 on 16 cores; the first suite alone passed 179 of 179 and the second full run passed. That is one occurrence with a plain cause, and the Engineer proposes no change. If either check fails at an ordinary load or on a hosted runner, it comes back by handoff with the timings, and then the 3 s wait and the 355 ms limit are the question.

5. **E-512 as built**: the commit holds what the task ordered. The reviewer's note (no row guards the removal) stands as judged: a row for the absence of two strings would test a deletion.

6. **Order.**
   - **Engineer**: E-513 on `chore/handoff-2026-12-24`; one pull request for E-512 and E-513 on the operator's CI signal.
   - **Operator**: that signal; `bash install-rein.sh` after the merge; the `/usage` numbers for P-54, which the handoff does not carry yet.
   - **Architect**: P-54 on those numbers.

### Alternatives considered
1. **Give `SESSION.md` a writer again** — rejected: the session brief and COMM.md carry what a stamp carried, and no one asked for it.
2. **Retire `src/contracts`, since no session loads it** — not decided here: `plans/rein-ecosystem-contract.md` names the directory in the install layout, and the question is larger than five lines.
3. **Correct only the five hook lines** — rejected: the four other lines are in files this task opens anyway, and a second round for them costs more than the lines.

### Impact
- Unlocks: one pull request for E-512 and E-513.
- This entry adds and ends no standing ruling; no row.
- Risk if wrong: a reader of the contracts is told that the Architect owns `DECISIONS.md`, which is what the rulefiles already say.

### Rollback
E-513 reverts with its commit; `.ai/SEED.md` here with this entry's commit.

---
