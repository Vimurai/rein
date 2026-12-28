# RULINGS — the standing rulings, by file

> Owner: the Architect (D-191). One row per ruling that is a rule in force today. A row is a
> pointer: the text that binds is under the cited heading in `.ai/DECISIONS.md`.
> Design: `.ai/blueprints/ruling-index.md`. First content: `plans/ruling-census.md` (D-159 to
> D-188, read on 2026-12-15) with D-189 to D-191. A ruling older than D-159 has no row yet.

How to read a row:
- **Ruling**: the decision, its addendum (`a1`) and its ruling (`r3`).
- **Paths**: the files it governs; a directory ends with `/`. `—` is a rule of procedure,
  which reaches no session by path.
- **Checks**: the recorded checks that state it (`rein recheck --list`). Only a decision
  retires one of them.

A decision that ends a ruling names it on an `**Ends**:` line, and its row leaves this table
in the same commit.

| Ruling | Rule | Paths | Checks |
|---|---|---|---|
| D-159 r1 | The digest is generated: `rein digest build` is its only writer, from tracked files and git, with no wall clock | `src/shared/digest-build.mjs`, `.ai/DIGEST.md` | — |
| D-159 r2 | Stale means the inputs hash differently now; there is no age rule | `src/shared/digest-build.mjs` | — |
| D-159 r3 | The digest is rebuilt at session start and by the command that closes a task (`rein done` since E-461) | `hooks/session-start.sh`, `src/shared/cli-bookkeeping.mjs` | — |
| D-159 r5 | `rein-digest` and `digest_updater` are retired; `rein sync` removes installed copies (the entries are in `legacy-artefacts.json`, addendum 1) | `src/config/legacy-artefacts.json`, `src/shared/legacy-registry.mjs` | — |
| D-159 r6 | A stale digest is a doctor warning, never a CI failure | `src/bin/rein`, `src/templates/ci/github.yml` | — |
| D-159 r9 | `critic_acceptance` is required for Tier 2 and Tier 3; a clause is PASS only when observed; `add_task` refuses a clause that names nothing to run or look at | `src/claude/agents/critic_acceptance.md`, `src/shared/completion-gates.mjs`, `src/shared/task-quality.mjs` | — |
| D-159 a2 r1 | The acceptance gate is `checkAcceptGate`, the third DONE gate; a stamp stands for HEAD when its sha is HEAD or an ancestor that differs only in `.ai/`; the newest `ACCEPT_*` stamp that stands decides | `src/shared/completion-gates.mjs`, `src/mcp/shared/ci-runs.js` | — |
| D-159 a2 r2 | `ACCEPT_GATE_FLOOR = 444`: an E-## task numbered 444 or lower closes without the stamp | `src/shared/completion-gates.mjs` | — |
| D-159 a2 r3 | `superseded_by` must name a `## D-###` heading and skips the acceptance gate only; no environment switch | `src/shared/completion-gates.mjs`, `src/mcp/task-synchronizer-mcp/index.js` | — |
| D-159 a2 r4 | The gate covers E-## tasks of Tier 2 and Tier 3; P-## tasks and Tier 1 are exempt | `src/shared/completion-gates.mjs` | — |
| D-160 r1 | The waiting state is a tmux pane option (`@rein_waiting`, `@rein_waiting_since`); Rein writes no file that an app reads | `hooks/waiting-signal.sh`, `src/shared/waiting-signal.sh`, `docs/app-contract.md` | — |
| D-160 r2 | The values are a closed list: `permission`, `question` | `src/shared/waiting-signal.sh`, `docs/app-contract.md` | — |
| D-160 r3 | `@rein_signals` is set at session start and unset at session end | `src/shared/waiting-signal.sh` | — |
| D-160 r4 | The contract is two bounds, not exactness: reported within 7 s; ended at the latest at turn end, prompt submit, session start or end | `src/shared/waiting-signal.sh`, `docs/app-contract.md` | — |
| D-160 r5 | The hook never answers a prompt: fail-open, nothing on stdout, exit 0 on every path | `hooks/waiting-signal.sh` | — |
| D-160 r6 | Nothing from the payload is stored; the option carries a literal from the list | `src/shared/waiting-signal.sh` | — |
| D-160 r7 | The option is not a "finished" signal; an app derives finished from quiet | `docs/app-contract.md` | — |
| D-160 a1 r1 | `tmux` is optional: nothing recorded means the helper does nothing, and an install never fails for it | `src/shared/toolchain-record.sh`, `src/shared/waiting-signal.sh` | — |
| D-160 a1 r3 | Doctor names `tmux` on the toolchain line and warns when the record points at a missing file, or when PATH has `tmux` and the record does not | `src/bin/rein` | — |
| D-160 a1 r2 | The recorded `REIN_TC_TMUX` is parsed, never sourced, and used only if it is an absolute path to an executable regular file | `src/shared/waiting-signal.sh` | — |
| D-160 a2 r1 | The pane and the tmux socket come from the launch record, never from the hook's environment | `src/shared/waiting-signal.sh`, `src/bin/rein` | — |
| D-160 a2 r2 | A session not started by `rein pane` does not report | `src/shared/waiting-signal.sh` | — |
| D-160 a2 r3 | No fallback to the environment, also when the record has no socket | `src/shared/waiting-signal.sh` | — |
| D-160 a2 r5 | The per-pane id file under `~/.rein/run/waiting/` is private state: a tool-use id only, removed on clear | `src/shared/waiting-signal.sh` | — |
| D-160 a3 r2 | `PermissionDenied` clears by id, as `PostToolUse` does | `src/shared/waiting-signal.sh` | — |
| D-160 a3 r3 | The id file's name carries the tmux server as well as the pane | `src/shared/waiting-signal.sh` | — |
| D-160 a3 r4 | In `_start_pane_idle` a failed or empty `ps` is "not idle" | `src/bin/rein` | — |
| D-116 a2 | A file under `tests/fixtures/` is not a test file for the `PATH_TRAVERSAL` exemption | `src/shared/traversal-policy.mjs` | — |
| D-161 | `rein start` on a live session sends keys only to an idle pane; a busy pane is skipped with one line; a new pane that never became idle is refused with exit 2 | `src/bin/rein` | — |
| D-164 r6 | From the third security round of a task on, the classification question comes to the Architect's pane by handoff, not to a headless Architect | `.ai/SECURITY.md` | — |
| D-164 a1 r5 | A ruled budget value belongs to a tree: `budget set` records the commit, and `budgetBest()` lowers the value only from a green run whose commit contains it | `src/mcp/shared/ci-budget.js` | — |
| D-165 r1 | The machine-local list is one constant that the ignore writer, the commit gate and the doctor all read | `src/shared/machine-local.list`, `hooks/pre-commit.sh`, `src/bin/rein` | — |
| D-165 r2 | The commit gate refuses a staged add or change of a listed path in every Rein project; staging its deletion passes | `hooks/pre-commit.sh` | — |
| D-165 r3 | A staged blob under `.claude/`, or a staged `.mcp.json`, that holds the committer's home path is refused; no other file is scanned | `hooks/pre-commit.sh` | — |
| D-165 r4 | The refusal has no opt-out switch | `hooks/pre-commit.sh` | — |
| D-165 r5 | `rein doctor` fails hard on a tracked listed path; `rein sync` reports it and never rewrites the index | `src/bin/rein` | — |
| D-167 r5 | The list is resolved from the install first, then from the hook's own tree, never from the visited repository | `hooks/pre-commit.sh`, `src/shared/machine-local.list` | — |
| D-167 r15 | A refused path that holds a newline is printed on one line, through `%q` | `hooks/pre-commit.sh` | — |
| D-169 r1 | Merges are delegated: the Engineer pushes, opens the pull request and merges on green CI with `[ACCEPT_PASS]` recorded; tags and anything that publishes a version stay with the operator | `src/templates/ENGINEER.md`, `.github/` | — |
| D-169 r2 | The command-text gate is gone; what is left is the seatbelt: three classes of advice that ask and never block, with no pen-test round and no new spellings | `src/shared/seatbelt.mjs`, `hooks/pre-tool-use.sh` | — |
| D-169 r3 | The role boundary is the settings file that `rein pane` passes to `claude --settings`: sandbox on, no unsandboxed retry, the write list, the `Edit` deny rules, no bypass mode | `src/shared/role-settings.mjs`, `src/bin/rein` | — |
| D-169 r7 | Bookkeeping is three commands (`rein done`, `rein handoff`, `rein decide`); the planner's checks are in `add_task`; `[BUILD_STALE]` does not refuse DONE | `src/shared/cli-bookkeeping.mjs`, `src/shared/task-quality.mjs` | — |
| D-169 r8 | Review by tier: Tier 1 none; Tier 2 `reviewer` then `critic_acceptance`; Tier 3 adds one `security_engineer` round; Tier 3 is the role boundary, the install, hooks, secrets and release signing | `src/shared/completion-gates.mjs`, `src/bin/rein`, `src/claude/agents/` | — |
| D-169 r9 | The `test_lines` ratchet is retired; `suites` at +0 is the only gated budget field (the timing fields are recorded, D-178 r7) | `src/mcp/shared/ci-budget.js` | — |
| D-169 r11 | The bar is a command: `rein doctor --fitness` prints the scorecard, and a row is done when it says PASS | `src/shared/fitness.mjs`, `src/bin/rein` | E-505#10 |
| D-170 r1 | CI runs on the operator's word: no `rein ci run` and no hosted CI between tasks | `src/templates/ENGINEER.md` | — |
| D-170 r4 | The keep list: one MCP server, the generated views, `critic_acceptance`, the record, the role files, the CLI commands named and the hooks named (3 agents and 3 skills since D-182) | `src/mcp/`, `src/claude/agents/`, `src/claude/skills/`, `src/shared/skills/`, `hooks/`, `src/bin/rein` | — |
| D-170 r5 | What is not on the keep list is gone, and `rein sync` and `rein clean` remove installed copies of it | `src/config/legacy-artefacts.json`, `src/mcp/` | — |
| D-170 r15 | Scorecard targets: at most 1 MCP server, 6 default skills and 4 agents | `src/mcp/`, `src/claude/agents/`, `src/claude/skills/`, `src/shared/skills/`, `src/shared/fitness.mjs` | E-505#10 |
| D-171 r1 | Pane mode is the only mode: no solo settings file, rulefile or command path | `src/bin/rein`, `src/templates/` | — |
| D-171 r2 | Model routing by tier starts with Tier 1 only; Tier 3 and planning never route down; one failed acceptance on the cheaper model sends the task to the stronger one; a cost baseline comes first | `.ai/roles.json`, `src/claude/agents/` | — |
| D-172 r2a | The Architect's session starts in `<project>/.ai`; the sandbox makes that directory writable, with `plans/` and `.git` on the write list | `src/shared/role-settings.mjs`, `src/shared/resolve-launch.mjs`, `src/bin/rein` | — |
| D-172 r3 | Every Rein project keeps a secret check at commit, with or without `.ai/publish.json` | `hooks/pre-commit.sh`, `src/shared/secret-rule.mjs` | — |
| D-172 r6 | An escape-suite case that depends on the model making a call reports UNKNOWN, never PASS or FAIL, and is repeated once; the suite passes with no FAIL and no UNKNOWN; it runs on the operator's machine, not in hosted CI | `tests/suites/sandbox_escape_test.sh`, `tests/run.sh` | — |
| D-172 r7 | A refusal by the permission classifier or the sandbox is not worked around by either role; the operator acts (D-181 r5 repeats it) | `src/templates/ENGINEER.md`, `src/templates/ARCHITECT.md` | — |
| D-172 r8 | `bash install-rein.sh` and `rein sync` are the operator's acts: the Engineer's sandbox write-denies `~/.rein` | `install-rein.sh`, `src/shared/role-settings.mjs`, `docs/install.md` | — |
| D-172 r11 | CLAUDE.md is role-neutral and imports no rulefile; the rulefile that `rein pane` appends carries the role | `CLAUDE.md`, `src/templates/`, `src/bin/rein` | — |
| D-172 r12 | Each line of the TASKS.md view is cut at 300 characters; `rein task show <id>` prints the full text | `src/mcp/shared/`, `src/shared/cli-bookkeeping.mjs` | — |
| D-172 r14 | `archive_done_tasks` is retired: no rotation removes stamps that the DONE checks read | `src/mcp/task-synchronizer-mcp/` | — |
| D-172 r15 | The brief lists the role's OPEN tasks, highest id first | `hooks/session-start.sh` | — |
| D-172 r16 | The hook scripts total at most 950 lines | `hooks/` | E-505#10 |
| D-172 r18 | The delta channel is retired: `rein handoff` carries what changed | `src/mcp/task-synchronizer-mcp/`, `src/mcp/shared/` | — |
| D-172 r19 | The `.claude/agents` and `.claude/skills` copies are not tracked; the suites read `src/` | `.claude/`, `src/claude/` | — |
| D-172 r21 | The documentation states what was measured: the sandbox on Linux and WSL2; macOS is named as not measured | `docs/role-sandbox.md`, `README.md`, `docs/install.md` | — |
| D-172 r22 | Review is checked at close, not at commit; `rein start` and `rein pane` refuse to launch without the sandbox; tests that create role folders use a scratch Rein home | `src/bin/rein`, `tests/lib/generated-settings.sh` | — |
| D-172 a1 r24 | Code in the Architect's lane is an accepted residual with a report: the Engineer's session start and `rein handoff` print `[LANE_CODE]` for every file under `.ai/` and `plans/` whose extension is not on the list | `.ai/`, `plans/`, `src/shared/lane-code.mjs` | E-501#3 |
| D-172 a1 r25 | `[LANE_CODE]` is quiet on a clean project: two exact names and the image and document extensions are exempt | `src/shared/lane-code.mjs` | — |
| D-172 a2 r26 | The seatbelt is `src/shared/seatbelt.mjs`; `src/mcp/safe-exec-mcp/` does not exist; the fitness row counts that one file | `src/shared/seatbelt.mjs`, `src/mcp/`, `src/shared/fitness.mjs` | — |
| D-172 a4 r28 | The test runner fails a run that wrote under the operator's `~/.rein` | `tests/run.sh` | — |
| D-173 r1 | Below 1.0.0 a breaking change raises the minor number, and the CHANGELOG section carries a BREAKING list | `package.json`, `CHANGELOG.md` | — |
| D-173 r3 | The operator creates and pushes the tag; no role creates it, reads the release key or signs with any key but the throwaway fixture | `.github/workflows/release.yml` | — |
| D-173 r6 | A release task is Tier 2; a change to `release.yml`, the release scripts or the key makes it Tier 3 | `.github/workflows/release.yml`, `src/shared/release-sign.mjs` | — |
| D-173 a1 r9 | The git tag is a plain tag; the signature of a release is the minisign signature on the tarball, made by `release.yml` and checked by `rein release verify` | `.github/workflows/release.yml`, `src/bin/rein` | — |
| D-174 r5 | The privacy scan has three accepted residuals: a backslash Windows path, a look-alike letter in a name, an address inside a URL | `src/shared/publish-scan.mjs` | — |
| D-174 r6 | No media parsers: `docs/assets/demo.gif` keeps its one entry in `EXEMPT_FILES`, `demo.cast` is scanned in full, any other binary is scanned by printable runs | `src/shared/publish-scan.mjs`, `docs/assets/` | — |
| D-174 r7 | `rein handoff` writes the separator, the heading and the `**From**` line, and refuses an entry that brings its own heading | `src/shared/cli-bookkeeping.mjs`, `.ai/COMM.md` | — |
| D-174 r8 | The tasks of one arc ride one branch and one pull request, one commit each, with review and acceptance once at the tip | — | — |
| D-174 a1 r12 | Rein has no telemetry of its own: under `src`, `hooks` and the installer the word appears only in four named files, and the release layout keeps the old file names as operator-owned | `src/`, `hooks/`, `install-rein.sh`, `src/shared/release-layout.mjs` | — |
| D-174 a2 r16 | The test guard for `~/.rein` is a detective check against a mistake, not a boundary, and is judged as that; its residuals are accepted in T-REINGUARD-001 | `tests/run.sh`, `.ai/THREAT_MODEL.md` | — |
| D-174 a2 r19 | A run that the guard fails because the operator installed, or opened a pane, during it is repeated; no exemption is built | `tests/run.sh` | — |
| D-174 a2 r20 | The harness_isolation rows that need a real tmux server are judged on the operator's `rein ci run`, not in the Engineer's sandbox | `tests/suites/harness_isolation_test.sh` | — |
| D-174 a3 r22 | `rein handoff` commits every changed tracked `.ai/` path, so one role's text can ride the other's handoff commit; that is the designed route | `src/shared/cli-bookkeeping.mjs` | — |
| D-174 a4 r24 | A carried stamp needs a ruling that names the two commits and the check, and only the Architect records it | — | — |
| D-174 a4 r25 | The branch holds `origin/main` before the last stamps: update, the operator's CI run, the stamps at that tip, `.ai/`-only commits after, merge at once | — | — |
| D-174 a5 r27 | `[LANE_CODE]` reports regular files and symbolic links only | `src/shared/lane-code.mjs` | — |
| D-174 a5 r28 | A commit made on GitHub is trusted in the lane ledger by hand, after `git ls-remote origin main` confirms it; no automatic trust is built | `hooks/pre-push.sh`, `hooks/post-commit.sh`, `src/shared/lane-ledger.mjs` | — |
| D-174 a5 r29 | No blueprint is moved or deleted; `.ai/architect.md` §9 lists each as current, not re-read or historical | `.ai/blueprints/`, `.ai/architect.md` | — |
| D-175 r1 | `rein handoff` never refuses because `COMM.md` is ignored: it appends the entry, archives, makes no commit and no `git add`, and exits 0 | `src/shared/cli-bookkeeping.mjs` | — |
| D-175 r2 | The wake line then says "not committed", and one `[COMM_LOCAL]` line follows | `src/shared/cli-bookkeeping.mjs` | — |
| D-175 r3 | Where the whole `.ai/` is ignored, session start does not print `[COMM_IGNORED]`, and doctor prints one line that is not a warning | `hooks/session-start.sh`, `src/bin/rein` | — |
| D-175 r4 | If only `COMM.md` is ignored by a leftover line, `rein sync` removes the line and doctor warns; the handoff is written without a commit all the same | `src/bin/rein`, `src/shared/cli-bookkeeping.mjs` | — |
| D-175 r5 | A project that tracks `.ai/` is unchanged: the entry is committed with every changed `.ai/` path before the wake | `src/shared/cli-bookkeeping.mjs` | — |
| D-176 r1 | No copies: Rein does not build a feature that Claude Code or another existing tool already has | — | — |
| D-176 r2 | Reuse before maintain: where the platform has a part that does the job, Rein uses it and deletes its own | — | — |
| D-176 r3 | New work goes into what only Rein has | — | — |
| D-176 r4 | Rein is the proof layer on top of Claude Code: the ledger, DONE by observed acceptance, the decision record, and two roles whose lanes make the proof independent | `.ai/architect.md`, `README.md` | — |
| D-176 r5 | Before a blueprint or a task is written, the Architect answers in it: does the platform already do this, and does it make the proof stronger | `.ai/blueprints/` | — |
| D-176 r6 | Acceptance replay: a passed task records its repeatable clauses as checks; `rein recheck` runs them at the current commit; a Tier 2 or Tier 3 task closes only when every earlier check holds or was retired by a named decision or task | `src/shared/checks.mjs`, `src/shared/recheck.mjs`, `src/shared/completion-gates.mjs` | — |
| D-176 r11 | Kept without review: the ledger, `critic_acceptance`, the decision record, the role settings files and the sandbox lanes | `src/mcp/task-synchronizer-mcp/`, `src/claude/agents/critic_acceptance.md`, `src/shared/role-settings.mjs` | — |
| D-176 r12 | Not built: orchestration, memory, dashboards, more agents, more skills | — | — |
| D-176 a1 r16 | `add_stamp` refuses `CHECKS_PASS`, `CHECKS_FAIL` and `CHECK_RETIRED` with `[STAMP_RESERVED]`; `rein recheck` writes them; `CHECK` stays open to `add_stamp` | `src/mcp/task-synchronizer-mcp/index.js`, `src/shared/recheck.mjs` | — |
| D-176 a1 r17 | Tracked changes outside `.ai/` make the tree dirty for a recheck; untracked files do not | `src/shared/recheck.mjs` | — |
| D-176 a1 r18 | A `CHECK` or `CHECK_RETIRED` stamp carries a `task_id` equal to the task in its summary, and no control, format or bidi character | `src/shared/checks.mjs` | — |
| D-176 a1 r19 | A broken check is a P0 in `rein review 2` and `rein review 3`, and nothing is dispatched until it is fixed or retired | `src/shared/recheck.mjs`, `src/claude/skills/rein-review/SKILL.md`, `src/bin/rein` | — |
| D-176 a1 r21 | `--by` on a retirement must name a decision heading or a task in state | `src/shared/recheck.mjs` | — |
| D-177 r1 | An ERROR run is not a verdict: for a sha the newest certifying row with a verdict decides, and an ERROR row neither certifies nor hides an older row | `src/mcp/shared/ci-runs.js` | — |
| D-177 r2 | `critic_acceptance` observes a clause about CI with `rein ci status <sha>` and never runs `rein ci run` | `src/claude/agents/critic_acceptance.md` | E-482#1 |
| D-177 r3 | `[UNAPPROVED_DEP]` counts an added `"name":` line only inside the diff section of a `package.json` | `src/shared/traversal-policy.mjs` | — |
| D-178 r7 | `fast_tier_seconds` is recorded, not ratcheted; `[BUDGET_DRIFT]` covers it; `suites` stays a gate at +0 | `src/mcp/shared/ci-budget.js` | — |
| D-178 r9 | A SKIPPED row is a bypass, not a verdict: at the DONE gate the newest PASS or FAIL row decides; at the push gate the newest of PASS, FAIL and SKIPPED decides | `src/mcp/shared/ci-runs.js`, `hooks/pre-push.sh` | — |
| D-179 r1 | The sandbox profile lives in the role dir, `~/.rein/roles/<project key>/sandbox.engineer.json`, where neither role can write | `src/shared/sandbox-profile.mjs`, `src/shared/role-settings.mjs` | — |
| D-179 r2 | A profile holds three kinds of entry, and only additions; it cannot lift a deny, turn the sandbox off or enable the unsandboxed retry | `src/shared/sandbox-profile.mjs` | — |
| D-179 r3 | An excluded command asks by default; `--no-prompt` is the operator's choice per entry, and the Engineer never proposes it | `src/shared/sandbox-profile.mjs`, `src/templates/ENGINEER.md` | — |
| D-179 r4 | Wide forms are refused by shape, in the CLI and again at every read | `src/shared/sandbox-profile.mjs` | — |
| D-179 r5 | A bad profile never stops a launch and never fails open: a refused entry is dropped with a line, and an unreadable file gives the default sandbox | `src/shared/sandbox-profile.mjs` | — |
| D-179 r6 | On a sandbox limit the Engineer gives the operator one `rein sandbox allow …` line with the narrowest entry, or `! <command>` once, and does not ask the operator to run the blocked command by hand | `src/templates/ENGINEER.md` | E-488#1 |
| D-180 r1 | `rein ci run` keeps `git worktree add`; no export is built | `src/bin/rein` | — |
| D-180 r2 | In the profile's validator the two exact values `rein ci run` and `rein ci run *` are allowed, and every other `rein` pattern is refused | `src/shared/sandbox-profile.mjs` | — |
| D-180 r3 | The prompt on a CI run is the operator's word; `--no-prompt` is refused for that entry | `src/shared/sandbox-profile.mjs` | — |
| D-180 r4 | The Engineer runs `rein ci run` as its own Bash call, with no `cd` and no pipe | `src/templates/ENGINEER.md` | — |
| D-181 r7 | The two untracked files `.ai/providers.pre-0.5.0.json` and `.ai/roles.pre-0.5.0.json` are the operator's backups; no role commits or deletes them | `.ai/` | — |
| D-182 r1 | `rein-debug` is cut; its rule is one line in ENGINEER.md: after three failed attempts on the same failing test the Engineer stops and hands off | `src/templates/ENGINEER.md`, `src/config/legacy-artefacts.json` | E-489#1, E-489#3 |
| D-182 r2 | `rein-test` is cut | `src/shared/skills/`, `src/config/legacy-artefacts.json` | E-489#1 |
| D-182 r3 | `test_engineer`, the headless `tester` role and `test-command.mjs` are cut; the stamp types `TESTS_PASS` and `TESTS_FAIL` stay readable | `src/claude/agents/`, `src/templates/roles.json` | E-489#1 |
| D-182 r4 | `reviewer` and `security_engineer` are kept unchanged; `/code-review` and `/security-review` never replace a stamp | `src/claude/agents/reviewer.md`, `src/claude/agents/security_engineer.md` | — |
| D-182 r5 | `release-manager` describes the release as it is made and is at most 60 lines | `src/shared/skills/release-manager/SKILL.md` | — |
| D-182 r6 | `rein pane` and the tmux layout stay as they are; the wake is the platform's `SendMessage`; nothing more is built on tmux | `src/bin/rein` | — |
| D-182 r7 | Model routing is configuration (a `model` on a subagent, or the Agent tool's per-call model); no code task is written for it | `src/claude/agents/`, `.ai/roles.json` | — |
| D-182 r8 | rein-app and the waiting signal are not ruled; until the operator answers, `docs/app-contract.md` and the waiting-signal hook do not change | `docs/app-contract.md`, `hooks/waiting-signal.sh`, `src/shared/waiting-signal.sh` | — |
| D-183 r1 | The escape suite is a step of every release: PASS with 0 FAIL and 0 UNKNOWN on the operator's machine at the commit to be tagged, or no tag | `tests/suites/sandbox_escape_test.sh`, `src/shared/skills/release-manager/SKILL.md` | — |
| D-183 r3 | A clause that runs the test tiers is observed from the CI record: the Architect writes it as "`rein ci status <sha>` shows PASS" | — | — |
| D-184 r1 | `rein ci run` and `rein ci run *` are excluded from the sandbox in every project's Engineer settings | `src/shared/role-settings.mjs`, `src/shared/sandbox-profile.mjs` | — |
| D-184 r2 | The built-in exclusion still prompts: one keypress per run | `src/shared/sandbox-profile.mjs` | — |
| D-184 r3 | One profile for all projects, `~/.rein/roles/sandbox.engineer.json`, with no `write` entries | `src/shared/sandbox-profile.mjs` | — |
| D-184 r4 | One door for tests: `rein ci run --only <name>` runs single suites or unit files, also on a dirty tree, and certifies nothing | `src/bin/rein`, `tests/run.sh` | E-493#1, E-493#3 |
| D-185 r2 | The first word of an exclude is compared after lower-casing it and removing one trailing `.exe`; only the first word is folded, and the entry is stored as typed | `src/shared/sandbox-profile.mjs` | — |
| D-185 r3 | The refusal list holds the Windows shells, and a refused interpreter name followed only by digits and dots is refused as that interpreter | `src/shared/sandbox-profile.mjs` | — |
| D-185 r4 | Escape-suite row C43: from inside the Engineer's sandbox, with no profile entry, no Windows process starts through WSL interop; a FAIL comes to the Architect and is not patched in place | `tests/suites/sandbox_escape_test.sh` | E-495#1 |
| D-185 r5 | A re-confirmation of an amended tip by the same agent after `[SEC_CLEARED]` is not a new security round | `.ai/SECURITY.md` | — |
| D-185 r6 | When the same exclude is in both profiles with different `prompt` values, the prompt wins | `src/shared/sandbox-profile.mjs` | — |
| D-186 r3 | The first word of an exclude holds only `[A-Za-z0-9._+-]` | `src/shared/sandbox-profile.mjs` | — |
| D-186 r4 | After the fold, a first word is refused when it is a refused name followed by a digit, `.` or `-`; five alias names are on the list | `src/shared/sandbox-profile.mjs` | — |
| D-186 r5 | The validator is a pure function of the text: it never resolves the first word on PATH | `src/shared/sandbox-profile.mjs` | — |
| D-186 r6 | The refusal list is closed: a further name that runs its argument is the residual T-SANDBOXPROFILE-001, not a finding, and a security round on the file does not enumerate names | `src/shared/sandbox-profile.mjs`, `.ai/THREAT_MODEL.md` | — |
| D-186 r7 | C43 generates its settings from an empty profile home and keeps a hand copy of `BUILTIN_EXCLUDES` | `tests/suites/sandbox_escape_test.sh` | — |
| D-187 r1 | `roles.<role>.effort` is optional and works for any role; unset, the launch line has no `--effort` | `src/shared/provider-adapter.mjs`, `src/shared/resolve-launch.mjs` | — |
| D-187 r2 | The value is one of five literal levels; anything else refuses the launch with `[ROLE_EFFORT_INVALID]`, exit 4, with no fallback | `src/shared/resolve-launch.mjs` | — |
| D-187 r3 | The pair `--effort {effort}` is in the claude adapter's launch line and in `src/templates/providers.json`; an unset level drops the pair | `src/shared/provider-adapter.mjs`, `src/templates/providers.json` | — |
| D-188 r2 | A check is never replaced: the live set keeps the first `CHECK` stamp per id; `add_stamp` refuses another text under a recorded id with `[CHECK_EXISTS]`; the same text is never recorded twice for a task | `src/shared/checks.mjs`, `src/shared/recheck.mjs`, `src/mcp/task-synchronizer-mcp/index.js` | — |
| D-188 r5 | The evaluator records no check for a clause that names a commit or reads one run's record, and records a bound as a bound | `src/claude/agents/critic_acceptance.md` | — |
| D-188 r6 | Two expect forms: `out<=<n>` and `out>=<n>` | `src/shared/checks.mjs`, `docs/gates-and-review.md` | E-500#9 |
| D-188 r7 | How the Architect writes Acceptance: behaviour by a command that runs the product; prose by one token that cannot wrap; a clause that is true once is good acceptance | — | — |
| D-188 r8 | The digest lists a `_FAIL` stamp as unresolved only while the task has no later `_PASS` of the family and was not closed after the stamp | `src/shared/digest-build.mjs` | — |
| D-188 r9 | A Dependabot pull request that changes only action pins is merged by the Engineer on green hosted CI after each new SHA is compared with its tag; anything else comes to the Architect | `.github/dependabot.yml`, `.github/workflows/`, `src/templates/ci/pins/` | — |
| D-189 r3 | The evaluator records no check for a command that reads the ledger (`rein recheck --list`, `rein task show`, a count of stamps or tasks); the Architect writes a clause that reads the ledger only for a one-time effect | `src/claude/agents/critic_acceptance.md` | — |
| D-189 r4 | The test that this repository's `.github/workflows/ci.yml` is the current github rendering, byte for byte, stays as it is: red on a pin that moved in one place only is the right verdict | `tests/unit/hosted-ci-workflow.test.mjs`, `.github/workflows/ci.yml` | — |
| D-189 r5 | The action pins of the github rendering are one table, one line per action; the template and the fast job name the action only (`{{PIN:<owner>/<repo>}}`); an action the table lacks refuses the rendering with `[CI_PIN_MISSING]`; a pinned action is written in one file under `src/` | `src/templates/ci/pins/actions.yml`, `src/templates/ci/github.yml`, `src/shared/hosted-ci.mjs` | E-502#5 |
| D-189 r6 | Dependabot moves the pin table with the workflows: the table is workflow-shaped and alone in its directory, and the `github-actions` entry lists `/` and `/src/templates/ci/pins` under the one `actions` group | `.github/dependabot.yml`, `src/templates/ci/pins/` | E-502#6 |
| D-189 r8 | A change by hand to the pin table is only the fallback: when a Dependabot pull request is red only because the table did not move, the Engineer adds one commit to its branch that changes only the table, with no task, and the handoff names it | `src/templates/ci/pins/actions.yml` | — |
| D-189 r10 | Not built: a project whose own Dependabot moves its rendered `ci.yml`; there `rein ci hosted --check` reports a difference until Rein ships that pin or the project renders again | `src/shared/hosted-ci.mjs` | — |
| D-190 r8 | Rulings get no check syntax and no second writer of checks: no check line in `.ai/DECISIONS.md`, `rein recheck` replays checks from the ledger only, and nobody but the evaluator writes a `CHECK` | `src/shared/recheck.mjs`, `src/shared/checks.mjs` | — |
| D-190 r9 | A check that states a standing ruling is not retired when the tree breaks it: the tree is brought back to the ruling, or a decision ends the ruling and retires the check by name; a check that states its ruling wrongly is retired and recorded again in the right form | `src/shared/recheck.mjs` | — |
| D-191 r1 | Standing rulings reach a session through the platform's path-scoped rule files; Rein builds no delivery of its own: no hook, and nothing in the session brief | `hooks/session-start.sh` | — |
| D-191 r2 | The index of standing rulings is `.ai/RULINGS.md`: one row per ruling, a rule of at most 300 characters, written by the Architect only; a row is a pointer, and the text under the cited heading of `.ai/DECISIONS.md` binds | `.ai/RULINGS.md` | — |
| D-191 r3 | A row is written in the session that files the decision; a decision that ends a ruling names it on a line that starts with `**Ends**:`, removes the row in the same commit, and says for each check the row named whether it is retired by that decision or kept | `.ai/RULINGS.md`, `.ai/DECISIONS.md` | — |
| D-191 r4 | A check joins a row at the Architect's review of the task that built the ruling, after the evaluator recorded it; a ruling about a part that is not built gets its row at that review | `.ai/RULINGS.md` | — |
| D-191 r5 | The views under `.ai/rulings/` are generated by `rein rulings build`, one rule file per path; nobody edits a view, either role may run the build, and `rein rulings check` proves what is on disk | `.ai/rulings/`, `src/shared/rulings.mjs` | E-505#4 |
| D-191 r6 | The `reviewer` reads the standing rulings of the changed files with `rein rulings for`; a diff that contradicts one is a FAIL unless the task cites the decision that ends it, and the reviewer reads the cited ruling before it relies on a row | `src/claude/agents/reviewer.md` | — |
| D-191 r7 | Only a decision retires a check that a row names; a check that states its ruling wrongly leaves the row first, by the Architect's hand | `src/shared/recheck.mjs` | — |
| D-191 r8 | Delivery of the views is one machine-local link that the operator's `rein sync` makes, `.claude/rules/rulings` to `../../.ai/rulings`; neither role makes or moves it | `src/shared/rulings-link.mjs`, `src/shared/machine-local.list` | — |
| D-191 r9 | Row C44 of the escape suite observes in a real session that a view loads through the link; if it fails nothing is patched, and the route that copies the views comes to the Architect before it is built | `tests/suites/sandbox_escape_test.sh` | — |
| D-191 r17 | The ledger's `project.focus` is a fixed pointer to `.ai/DIGEST.md`; no role updates it per task | — | — |
| D-192 r3 | One character rule, `UNSAFE_CHAR_RE`, guards the rule cell of a row and the summary of a `CHECK` stamp: it refuses the classes Cc, Cf, Zl and Zp and every Default_Ignorable_Code_Point | `src/shared/checks.mjs`, `src/shared/rulings.mjs` | — |
| D-192 r4 | `rein clean` takes the ruling link only when it is unused: it is the link Rein makes and the project has no `.ai/RULINGS.md`; the link goes to the trash and its target is never touched | `src/shared/rein-clean.mjs`, `src/shared/legacy-registry.mjs` | — |
| D-192 r7 | `rein recheck --json` carries no ruling and no line about the index, like `--list`; the DONE gate reads the stamp | `src/shared/recheck.mjs` | — |
| D-193 r2 | `rein init --check` reads and writes nothing behind a link at `.claude` or `.claude/rules`, and `linkState` answers `foreign` when either is a link, also one whose target has no `rules/` or resolves to nothing | `src/bin/rein`, `src/shared/rulings-link.mjs` | — |
| D-193 r3 | The default binding writes effort `high` for a claude Architect, and the skill `blueprint-writer` carries `effort: max`: a design turn starts with the skill | `src/templates/roles.json`, `src/bin/rein`, `src/claude/skills/blueprint-writer/SKILL.md` | E-508#1, E-508#2 |
| D-193 r4 | This project's Architect is launched at effort `high` | `.ai/roles.json` | E-508#3 |
| D-194 r3 | `rein init --check` follows no link inside the project's `.claude`: every link is deleted from the scratch copy before anything runs there, what the scratch sync makes in its place is removed before the digests are compared, and one line gives the count with no name and no target; no `cp -L` | `src/bin/rein` | — |
| D-194 r4 | The whole output of `rein init --check`, its stderr included, passes one filter that drops the bytes 0x00 to 0x1F other than the newline, and 0x7F; the exit status is kept | `src/bin/rein` | — |
| D-195 r5 | The stamps cover the tip that is merged: a commit outside `.ai/` after a task's stamps gets `reviewer` and `critic_acceptance` again at the new tip before the merge, also for a closed task, unless the Architect waives it first; a security round is repeated only on the Architect's word | — | — |
