# Census of standing rulings, D-159 to D-188

Written by the Architect on 2026-12-15 for P-57 (D-188 r11). It answers one question for
D-176 r8: how many standing rulings could a command observe that no test already repeats?

## The three counts

| Count | Rows |
|---|---|
| Rulings that stand | 156 |
| Rows whose command runs the product and that no test repeats | 5 |
| Rows with no command | 43 |

The other 108 rows: in 99 the command is the run of a test that already pins the ruling, and
in 9 the command only reads text and no test repeats it.

## What the counts say

- **The five rows are three commands, and two of them are live checks already.**
  D-172 a1 r24 is `node src/shared/lane-code.mjs` (check E-501#3). D-187 r5 is the launch
  line (check E-497#6). D-169 r11, D-170 r15 and D-172 r16 are one command, `rein doctor
  --fitness`. That one is replayed by nothing today: the Architect runs it by hand at a review.
- **Of the nine text rows, two are live checks already**: D-179 r6 (E-488#1) and D-182 r5
  (E-490#1). The other seven are a `grep`, a `wc` or a `git ls-files` that nobody replays:
  D-159 r6, D-172 r19, D-172 r21, D-174 a1 r12, D-174 a5 r29, D-181 r7, D-183 r1.
- **The evaluator already records a ruling's check when a task builds the ruling.** 20 of the
  25 live checks observe a ruling that has a row here (D-172, D-177 to D-179, D-182, D-184 to
  D-188). Every decision since acceptance replay began (D-176, 2026-11-25) reached the ledger
  this way, through the Acceptance text of its task. What the ledger does not hold is the
  link from a check to its ruling.
- **99 rows need no check.** A test pins the behaviour, and a check would be the same run
  under a second name.
- **43 rows cannot have one.** 33 are rules about how the two roles and the operator work, or
  about what is not built. 8 need the operator's machine, a login or the network. 2 are prose
  with no single token to grep (D-188 r7).

D-188 r11 set the bar at about ten rows of the second count. There are five, and one new
command among them.

## Limits of this census

- It reads Rein's own repository, which has about 3,700 test rows. A project with few tests
  would show more rulings that only a check can observe. The operator's other projects keep
  `.ai/` out of git (D-175) and were not read.
- A test was taken as pinning a ruling when it cites the ruling or the task that built it, or
  when its name states the behaviour. The tests were found by `grep`; they were not read line
  by line and not run for this census.
- The range is the task's: rulings before D-159 were not read. D-189 (2026-12-15) is after
  the range; its checks are E-502#5 to E-502#7.

## How a ruling was classed

- **Stands**: the ruling is a rule in force today, and the code or file it names still exists.
  One row below.
- **Event**: a review verdict ("accepted as built"), an order of work, a budget value, a task
  that was queued or not queued, a correction of a text. It happened once and binds nothing
  now. No row; listed by decision at the end.
- **Superseded**: a later ruling replaced it, or the part it ruled was removed. No row; listed
  at the end with the ruling that ended it.

## How to read a row

- **Paths**: the files the ruling governs. This is the column an index for the session brief
  (D-176 r9) would match against the files a task touches.
- **Command**: what `rein recheck` could run from the project root, at any time, to see drift
  from the ruling. A command counts only if it can be replayed under rule 6 of
  `critic_acceptance`: it is not true once only, names no commit, does not read one run's
  record, the ledger or the state of one machine, and needs no network. `none` gives the
  reason in brackets.
- **Kind**: `product` when the command runs Rein's code (a test run counts), `text` when it
  only reads files, `—` when there is no command.
- **Test**: the test that pins the ruling today. `unit/x` is `tests/unit/x`, `suites/x` is
  `tests/suites/x`. `none` means no test repeats what the command would observe.
- A command of kind `product` with a test in the last column is the test's own run: a check
  would repeat the test and add nothing. The rows that matter for D-176 r8 are the ones with
  kind `product` and test `none`.
- Commands in rows with test `none` were run by the Architect on 2026-12-15 at 9c861a5; the
  cell says what was printed. Commands that are a test run were not run for this census: the
  operator's CI run covers them.

## The rows

| Ruling | What it rules | Paths | Command | Kind | Test |
|---|---|---|---|---|---|
| D-159 r1 | The digest is generated: `rein digest build` is its only writer, from tracked files and git, with no wall clock | `src/shared/digest-build.mjs`, `.ai/DIGEST.md` | `node --test tests/unit/digest-build.test.mjs` | product | `unit/digest-build.test.mjs` |
| D-159 r2 | Stale means the inputs hash differently now; there is no age rule | `src/shared/digest-build.mjs` | `node --test tests/unit/digest-build.test.mjs` | product | `unit/digest-build.test.mjs` |
| D-159 r3 | The digest is rebuilt at session start and by the command that closes a task (`rein done` since E-461) | `hooks/session-start.sh`, `src/shared/cli-bookkeeping.mjs` | `rein ci run --only hooks_surface` | product | `suites/hooks_surface_test.sh` (E-430.S01), `unit/bookkeeping-commands.test.mjs` |
| D-159 r5 | `rein-digest` and `digest_updater` are retired; `rein sync` removes installed copies (the entries are in `legacy-artefacts.json`, addendum 1) | `src/config/legacy-artefacts.json`, `src/shared/legacy-registry.mjs` | `rein ci run --only rein_sync` | product | `suites/rein_sync_test.sh` |
| D-159 r6 | A stale digest is a doctor warning, never a CI failure | `src/bin/rein` (`_doctor_digest_report`), `src/templates/ci/github.yml` | `grep -c digest src/templates/ci/github.yml` prints 0 | text | none |
| D-159 r9 | `critic_acceptance` is required for Tier 2 and Tier 3; a clause is PASS only when observed; `add_task` refuses a clause that names nothing to run or look at | `src/claude/agents/critic_acceptance.md`, `src/shared/completion-gates.mjs`, `src/shared/task-quality.mjs` | `node --test tests/unit/completion-gates.test.mjs tests/unit/task-quality.test.mjs` | product | `unit/completion-gates.test.mjs`, `unit/task-quality.test.mjs` |
| D-159 a2 r1 | The acceptance gate is `checkAcceptGate`, the third DONE gate; a stamp stands for HEAD when its sha is HEAD or an ancestor that differs only in `.ai/`; the newest `ACCEPT_*` stamp that stands decides | `src/shared/completion-gates.mjs`, `src/mcp/shared/ci-runs.js` | `node --test tests/unit/completion-gates.test.mjs` | product | `unit/completion-gates.test.mjs` |
| D-159 a2 r2 | `ACCEPT_GATE_FLOOR = 444`: an E-## task numbered 444 or lower closes without the stamp | `src/shared/completion-gates.mjs` | `node --test tests/unit/completion-gates.test.mjs` | product | `unit/completion-gates.test.mjs` |
| D-159 a2 r3 | `superseded_by` must name a `## D-###` heading and skips the acceptance gate only; no environment switch | `src/shared/completion-gates.mjs`, `src/mcp/task-synchronizer-mcp/index.js` | `node --test tests/unit/completion-gates.test.mjs` | product | `unit/completion-gates.test.mjs` |
| D-159 a2 r4 | The gate covers E-## tasks of Tier 2 and Tier 3; P-## tasks and Tier 1 are exempt | `src/shared/completion-gates.mjs` | `node --test tests/unit/completion-gates.test.mjs` | product | `unit/completion-gates.test.mjs` |
| D-160 r1 | The waiting state is a tmux pane option (`@rein_waiting`, `@rein_waiting_since`); Rein writes no file that an app reads | `hooks/waiting-signal.sh`, `src/shared/waiting-signal.sh`, `docs/app-contract.md` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.03, .05) |
| D-160 r2 | The values are a closed list: `permission`, `question` | `src/shared/waiting-signal.sh`, `docs/app-contract.md` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.05) |
| D-160 r3 | `@rein_signals` is set at session start and unset at session end | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (the event table) |
| D-160 r4 | The contract is two bounds, not exactness: reported within 7 s; ended at the latest at turn end, prompt submit, session start or end | `src/shared/waiting-signal.sh`, `docs/app-contract.md` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (the event table) |
| D-160 r5 | The hook never answers a prompt: fail-open, nothing on stdout, exit 0 on every path | `hooks/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.02) |
| D-160 r6 | Nothing from the payload is stored; the option carries a literal from the list | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.05) |
| D-160 r7 | The option is not a "finished" signal; an app derives finished from quiet | `docs/app-contract.md` | none (a statement of the contract) | — | none |
| D-160 a1 r1 | `tmux` is optional: nothing recorded means the helper does nothing, and an install never fails for it | `src/shared/toolchain-record.sh`, `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.02), `suites/hooks_surface_test.sh` (E-433.TM1) |
| D-160 a1 r3 | Doctor names `tmux` on the toolchain line and warns when the record points at a missing file, or when PATH has `tmux` and the record does not | `src/bin/rein` | none (reads one machine's install) | — | none |
| D-160 a1 r2 | The recorded `REIN_TC_TMUX` is parsed, never sourced, and used only if it is an absolute path to an executable regular file | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.09) |
| D-160 a2 r1 | The pane and the tmux socket come from the launch record, never from the hook's environment | `src/shared/waiting-signal.sh`, `src/bin/rein` (`rein pane`) | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.03, .05) |
| D-160 a2 r2 | A session not started by `rein pane` does not report | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.11) |
| D-160 a2 r3 | No fallback to the environment, also when the record has no socket | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.05) |
| D-160 a2 r5 | The per-pane id file under `~/.rein/run/waiting/` is private state: a tool-use id only, removed on clear | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-433.10) |
| D-160 a3 r2 | `PermissionDenied` clears by id, as `PostToolUse` does | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-436.01) |
| D-160 a3 r3 | The id file's name carries the tmux server as well as the pane | `src/shared/waiting-signal.sh` | `node --test tests/unit/waiting-signal.test.mjs` | product | `unit/waiting-signal.test.mjs` (E-436.02) |
| D-160 a3 r4 | In `_start_pane_idle` a failed or empty `ps` is "not idle" | `src/bin/rein` | `rein ci run --only rein_start` | product | `suites/rein_start_test.sh` (E-436.04) |
| D-116 a2 | A file under `tests/fixtures/` is not a test file for the `PATH_TRAVERSAL` exemption | `src/shared/traversal-policy.mjs` | `node --test tests/unit/traversal-policy.test.mjs` | product | `unit/traversal-policy.test.mjs` |
| D-161 | `rein start` on a live session sends keys only to an idle pane; a busy pane is skipped with one line; a new pane that never became idle is refused with exit 2 | `src/bin/rein` (`_start_pane_idle`) | `rein ci run --only rein_start` | product | `suites/rein_start_test.sh` (E-434) |
| D-164 r6 | From the third security round of a task on, the classification question comes to the Architect's pane by handoff, not to a headless Architect | `.ai/SECURITY.md` | none (a rule of procedure) | — | none |
| D-164 a1 r5 | A ruled budget value belongs to a tree: `budget set` records the commit, and `budgetBest()` lowers the value only from a green run whose commit contains it | `src/mcp/shared/ci-budget.js` | `node --test tests/unit/ci-runs.test.mjs` | product | `unit/ci-runs.test.mjs` |
| D-165 r1 | The machine-local list is one constant that the ignore writer, the commit gate and the doctor all read | `src/shared/machine-local.list`, `hooks/pre-commit.sh`, `src/bin/rein` | `rein ci run --only pre_commit_hook` | product | `suites/pre_commit_hook_test.sh` (E-448.03), `suites/rein_sync_test.sh` |
| D-165 r2 | The commit gate refuses a staged add or change of a listed path in every Rein project; staging its deletion passes | `hooks/pre-commit.sh` | `rein ci run --only pre_commit_hook` | product | `suites/pre_commit_hook_test.sh` (E-448.01) |
| D-165 r3 | A staged blob under `.claude/`, or a staged `.mcp.json`, that holds the committer's home path is refused; no other file is scanned | `hooks/pre-commit.sh` | `rein ci run --only pre_commit_hook` | product | `suites/pre_commit_hook_test.sh` (E-448.04) |
| D-165 r4 | The refusal has no opt-out switch | `hooks/pre-commit.sh` | none (the absence of a switch) | — | none |
| D-165 r5 | `rein doctor` fails hard on a tracked listed path; `rein sync` reports it and never rewrites the index | `src/bin/rein` | `rein ci run --only init_upgrade` | product | `suites/init_upgrade_test.sh` (E-448) |
| D-167 r5 | The list is resolved from the install first, then from the hook's own tree, never from the visited repository | `hooks/pre-commit.sh`, `src/shared/machine-local.list` | `rein ci run --only pre_commit_hook` | product | `suites/pre_commit_hook_test.sh` (the E-448 setup) |
| D-167 r15 | A refused path that holds a newline is printed on one line, through `%q` | `hooks/pre-commit.sh` | `rein ci run --only pre_commit_hook` | product | `suites/pre_commit_hook_test.sh` (E-454.01) |
| D-169 r1 | Merges are delegated: the Engineer pushes, opens the pull request and merges on green CI with `[ACCEPT_PASS]` recorded; tags and anything that publishes a version stay with the operator | `src/templates/ENGINEER.md`, `.github/` | none (a rule of who acts) | — | none |
| D-169 r2 | The command-text gate is gone; what is left is the seatbelt: three classes of advice that ask and never block, with no pen-test round and no new spellings | `src/shared/seatbelt.mjs`, `hooks/pre-tool-use.sh` | `node --test tests/unit/seatbelt.test.mjs` | product | `unit/seatbelt.test.mjs` |
| D-169 r3 | The role boundary is the settings file that `rein pane` passes to `claude --settings`: sandbox on, no unsandboxed retry, the write list, the `Edit` deny rules, no bypass mode | `src/shared/role-settings.mjs`, `src/bin/rein` | `node --test tests/unit/role-settings.test.mjs` | product | `unit/role-settings.test.mjs`; at run time `suites/sandbox_escape_test.sh` |
| D-169 r7 | Bookkeeping is three commands (`rein done`, `rein handoff`, `rein decide`); the planner's checks are in `add_task`; `[BUILD_STALE]` does not refuse DONE | `src/shared/cli-bookkeeping.mjs`, `src/shared/task-quality.mjs` | `node --test tests/unit/bookkeeping-commands.test.mjs tests/unit/task-quality.test.mjs` | product | `unit/bookkeeping-commands.test.mjs`, `unit/task-quality.test.mjs` |
| D-169 r8 | Review by tier: Tier 1 none; Tier 2 `reviewer` then `critic_acceptance`; Tier 3 adds one `security_engineer` round; Tier 3 is the role boundary, the install, hooks, secrets and release signing | `src/shared/completion-gates.mjs`, `src/bin/rein` (`rein review`), `src/claude/agents/` | `node --test tests/unit/completion-gates.test.mjs` | product | `unit/completion-gates.test.mjs`, `suites/cli_test.sh`, `suites/agent_contracts_test.sh` |
| D-169 r9 | The `test_lines` ratchet is retired; `suites` at +0 is the only gated budget field (the timing fields are recorded, D-178 r7) | `src/mcp/shared/ci-budget.js` | `node --test tests/unit/ci-runs.test.mjs` | product | `unit/ci-runs.test.mjs`, `suites/rein_ci_test.sh` |
| D-169 r11 | The bar is a command: `rein doctor --fitness` prints the scorecard, and a row is done when it says PASS | `src/shared/fitness.mjs`, `src/bin/rein` | `rein doctor --fitness` says PASS on every row that reads only the tree (11 PASS in all; the one FAIL is the Waiting row, which reads this machine's branches) | product | none for this tree (`unit/fitness.test.mjs` pins the rows on built trees) |
| D-170 r1 | CI runs on the operator's word: no `rein ci run` and no hosted CI between tasks | `src/templates/ENGINEER.md` | none (a rule of who acts) | — | none |
| D-170 r4 | The keep list: one MCP server, the generated views, `critic_acceptance`, the record, the role files, the CLI commands named and the hooks named (3 agents and 3 skills since D-182) | `src/mcp/`, `src/claude/agents/`, `src/claude/skills/`, `src/shared/skills/`, `hooks/`, `src/bin/rein` | `rein ci run --only hooks_surface` | product | `suites/hooks_surface_test.sh`, `suites/role_provisioning_test.sh`, `unit/plugin-build.test.mjs`, `suites/cli_test.sh` (`cli-surface.json`) |
| D-170 r5 | What is not on the keep list is gone, and `rein sync` and `rein clean` remove installed copies of it | `src/config/legacy-artefacts.json`, `src/mcp/` | `rein ci run --only mcp_servers` | product | `suites/mcp_servers_test.sh`, `suites/rein_sync_test.sh`, `unit/project-upgrade.test.mjs` |
| D-170 r15 | Scorecard targets: at most 1 MCP server, 6 default skills and 4 agents | `src/mcp/`, `src/claude/agents/`, `src/claude/skills/`, `src/shared/skills/`, `src/shared/fitness.mjs` | `rein doctor --fitness` says PASS on the rows for MCP servers (1), default skills (3) and agents (3) | product | none for this tree (`unit/fitness.test.mjs` pins the rows on built trees) |
| D-171 r1 | Pane mode is the only mode: no solo settings file, rulefile or command path | `src/bin/rein`, `src/templates/` | none (something that is not built) | — | none |
| D-171 r2 | Model routing by tier starts with Tier 1 only; Tier 3 and planning never route down; one failed acceptance on the cheaper model sends the task to the stronger one; a cost baseline comes first | `.ai/roles.json`, `src/claude/agents/` | none (not ruled in detail yet: P-54) | — | none |
| D-172 r2a | The Architect's session starts in `<project>/.ai`; the sandbox makes that directory writable, with `plans/` and `.git` on the write list | `src/shared/role-settings.mjs`, `src/shared/resolve-launch.mjs`, `src/bin/rein` | `node --test tests/unit/role-settings.test.mjs tests/unit/launch-args.test.mjs` | product | `unit/role-settings.test.mjs`, `unit/launch-args.test.mjs`; at run time `suites/sandbox_escape_test.sh` |
| D-172 r3 | Every Rein project keeps a secret check at commit, with or without `.ai/publish.json` | `hooks/pre-commit.sh`, `src/shared/secret-rule.mjs` | `rein ci run --only pre_commit_hook` | product | `suites/pre_commit_hook_test.sh` (the D-172 r3 rows) |
| D-172 r6 | An escape-suite case that depends on the model making a call reports UNKNOWN, never PASS or FAIL, and is repeated once; the suite passes with no FAIL and no UNKNOWN; it runs on the operator's machine, not in hosted CI | `tests/suites/sandbox_escape_test.sh`, `tests/run.sh` | none (needs a login on the operator's machine) | — | none |
| D-172 r7 | A refusal by the permission classifier or the sandbox is not worked around by either role; the operator acts (D-181 r5 repeats it) | `src/templates/ENGINEER.md`, `src/templates/ARCHITECT.md` | none (a rule of conduct) | — | none |
| D-172 r8 | `bash install-rein.sh` and `rein sync` are the operator's acts: the Engineer's sandbox write-denies `~/.rein` | `install-rein.sh`, `src/shared/role-settings.mjs`, `docs/install.md` | `node --test tests/unit/role-settings.test.mjs` | product | `unit/role-settings.test.mjs` (the `~/.rein` denies) |
| D-172 r11 | CLAUDE.md is role-neutral and imports no rulefile; the rulefile that `rein pane` appends carries the role | `CLAUDE.md`, `src/templates/`, `src/bin/rein` | `rein ci run --only role_provisioning` | product | `suites/role_provisioning_test.sh`, `suites/cli_test.sh` |
| D-172 r12 | Each line of the TASKS.md view is cut at 300 characters; `rein task show <id>` prints the full text | `src/mcp/shared/`, `src/shared/cli-bookkeeping.mjs` | `node --test tests/unit/record-store.test.mjs` | product | `unit/record-store.test.mjs` |
| D-172 r14 | `archive_done_tasks` is retired: no rotation removes stamps that the DONE checks read | `src/mcp/task-synchronizer-mcp/` | `rein ci run --only state_archive` | product | `suites/state_archive_test.sh`, `suites/task_synchronizer_test.sh` |
| D-172 r15 | The brief lists the role's OPEN tasks, highest id first | `hooks/session-start.sh` | `rein ci run --only hooks_surface` | product | `suites/hooks_surface_test.sh` |
| D-172 r16 | The hook scripts total at most 950 lines | `hooks/` | `rein doctor --fitness` says PASS on the row for lines of hook scripts (935) | product | none for this tree (`unit/fitness.test.mjs` pins the row on built trees) |
| D-172 r18 | The delta channel is retired: `rein handoff` carries what changed | `src/mcp/task-synchronizer-mcp/`, `src/mcp/shared/` | `node --test tests/unit/record-store.test.mjs` | product | `unit/record-store.test.mjs`, `suites/state_views_test.sh` |
| D-172 r19 | The `.claude/agents` and `.claude/skills` copies are not tracked; the suites read `src/` | `.claude/`, `src/claude/` | `git ls-files .claude/agents .claude/skills` prints nothing | text | none (the suites read `src/` only) |
| D-172 r21 | The documentation states what was measured: the sandbox on Linux and WSL2; macOS is named as not measured | `docs/role-sandbox.md`, `README.md`, `docs/install.md` | `grep -c 'not measured' docs/role-sandbox.md` prints 2 | text | none |
| D-172 r22 | Review is checked at close, not at commit; `rein start` and `rein pane` refuse to launch without the sandbox; tests that create role folders use a scratch Rein home | `src/bin/rein`, `tests/lib/generated-settings.sh` | `rein ci run --only rein_start` | product | `suites/rein_start_test.sh`, `suites/role_provisioning_test.sh` |
| D-172 a1 r24 | Code in the Architect's lane is an accepted residual with a report: the Engineer's session start and `rein handoff` print `[LANE_CODE]` for every file under `.ai/` and `plans/` whose extension is not on the list | `.ai/`, `plans/`, `src/shared/lane-code.mjs` | `node src/shared/lane-code.mjs` prints nothing | product | none for this tree (the reporter: `unit/lane-code.test.mjs`); already recorded as check E-501#3 |
| D-172 a1 r25 | `[LANE_CODE]` is quiet on a clean project: two exact names and the image and document extensions are exempt | `src/shared/lane-code.mjs` | `node --test tests/unit/lane-code.test.mjs` | product | `unit/lane-code.test.mjs` |
| D-172 a2 r26 | The seatbelt is `src/shared/seatbelt.mjs`; `src/mcp/safe-exec-mcp/` does not exist; the fitness row counts that one file | `src/shared/seatbelt.mjs`, `src/mcp/`, `src/shared/fitness.mjs` | `rein ci run --only mcp_servers` | product | `suites/mcp_servers_test.sh`, `unit/fitness.test.mjs` |
| D-172 a4 r28 | The test runner fails a run that wrote under the operator's `~/.rein` | `tests/run.sh` | `rein ci run --only harness_isolation` | product | `suites/harness_isolation_test.sh` (E-257, E-473) |
| D-173 r1 | Below 1.0.0 a breaking change raises the minor number, and the CHANGELOG section carries a BREAKING list | `package.json`, `CHANGELOG.md` | none (a rule for the next release) | — | none |
| D-173 r3 | The operator creates and pushes the tag; no role creates it, reads the release key or signs with any key but the throwaway fixture | `.github/workflows/release.yml` | none (a rule of who acts) | — | none |
| D-173 r6 | A release task is Tier 2; a change to `release.yml`, the release scripts or the key makes it Tier 3 | `.github/workflows/release.yml`, `src/shared/release-sign.mjs` | none (a rule for writing the task) | — | none |
| D-173 a1 r9 | The git tag is a plain tag; the signature of a release is the minisign signature on the tarball, made by `release.yml` and checked by `rein release verify` | `.github/workflows/release.yml`, `src/bin/rein` (`rein release`) | none (reads a published release: network) | — | none |
| D-174 r5 | The privacy scan has three accepted residuals: a backslash Windows path, a look-alike letter in a name, an address inside a URL | `src/shared/publish-scan.mjs` | none (a residual that is accepted) | — | none |
| D-174 r6 | No media parsers: `docs/assets/demo.gif` keeps its one entry in `EXEMPT_FILES`, `demo.cast` is scanned in full, any other binary is scanned by printable runs | `src/shared/publish-scan.mjs`, `docs/assets/` | `node --test tests/unit/publish-scan.test.mjs` | product | `unit/publish-scan.test.mjs` |
| D-174 r7 | `rein handoff` writes the separator, the heading and the `**From**` line, and refuses an entry that brings its own heading | `src/shared/cli-bookkeeping.mjs`, `.ai/COMM.md` | `node --test tests/unit/bookkeeping-commands.test.mjs` | product | `unit/bookkeeping-commands.test.mjs` |
| D-174 r8 | The tasks of one arc ride one branch and one pull request, one commit each, with review and acceptance once at the tip | — | none (a rule of procedure) | — | none |
| D-174 a1 r12 | Rein has no telemetry of its own: under `src`, `hooks` and the installer the word appears only in four named files, and the release layout keeps the old file names as operator-owned | `src/`, `hooks/`, `install-rein.sh`, `src/shared/release-layout.mjs` | `git grep -il telemetry -- src hooks install-rein.sh` prints the four ruled files and no other | text | none |
| D-174 a2 r16 | The test guard for `~/.rein` is a detective check against a mistake, not a boundary, and is judged as that; its residuals are accepted in T-REINGUARD-001 | `tests/run.sh`, `.ai/THREAT_MODEL.md` | none (a rule for security rounds) | — | none |
| D-174 a2 r19 | A run that the guard fails because the operator installed, or opened a pane, during it is repeated; no exemption is built | `tests/run.sh` | none (a rule of procedure) | — | none |
| D-174 a2 r20 | The harness_isolation rows that need a real tmux server are judged on the operator's `rein ci run`, not in the Engineer's sandbox | `tests/suites/harness_isolation_test.sh` | none (needs the operator's machine) | — | none |
| D-174 a3 r22 | `rein handoff` commits every changed tracked `.ai/` path, so one role's text can ride the other's handoff commit; that is the designed route | `src/shared/cli-bookkeeping.mjs` | `node --test tests/unit/bookkeeping-commands.test.mjs` | product | `unit/bookkeeping-commands.test.mjs` |
| D-174 a4 r24 | A carried stamp needs a ruling that names the two commits and the check, and only the Architect records it | — | none (a rule of procedure) | — | none |
| D-174 a4 r25 | The branch holds `origin/main` before the last stamps: update, the operator's CI run, the stamps at that tip, `.ai/`-only commits after, merge at once | — | none (true once for each pull request) | — | none |
| D-174 a5 r27 | `[LANE_CODE]` reports regular files and symbolic links only | `src/shared/lane-code.mjs` | `node --test tests/unit/lane-code.test.mjs` | product | `unit/lane-code.test.mjs` |
| D-174 a5 r28 | A commit made on GitHub is trusted in the lane ledger by hand, after `git ls-remote origin main` confirms it; no automatic trust is built | `hooks/pre-push.sh`, `hooks/post-commit.sh` | none (needs the network) | — | none |
| D-174 a5 r29 | No blueprint is moved or deleted; `.ai/architect.md` §9 lists each as current, not re-read or historical | `.ai/blueprints/`, `.ai/architect.md` | a loop over `.ai/blueprints/*.md` that greps each base name in `.ai/architect.md` prints `_INDEX` only | text | none |
| D-175 r1 | `rein handoff` never refuses because `COMM.md` is ignored: it appends the entry, archives, makes no commit and no `git add`, and exits 0 | `src/shared/cli-bookkeeping.mjs` | `node --test tests/unit/bookkeeping-commands.test.mjs` | product | `unit/bookkeeping-commands.test.mjs` (E-477.01) |
| D-175 r2 | The wake line then says "not committed", and one `[COMM_LOCAL]` line follows | `src/shared/cli-bookkeeping.mjs` | `node --test tests/unit/bookkeeping-commands.test.mjs` | product | `unit/bookkeeping-commands.test.mjs` (E-477.01) |
| D-175 r3 | Where the whole `.ai/` is ignored, session start does not print `[COMM_IGNORED]`, and doctor prints one line that is not a warning | `hooks/session-start.sh`, `src/bin/rein` | `node --test tests/unit/project-upgrade.test.mjs` | product | `unit/project-upgrade.test.mjs` |
| D-175 r4 | If only `COMM.md` is ignored by a leftover line, `rein sync` removes the line and doctor warns; the handoff is written without a commit all the same | `src/bin/rein`, `src/shared/cli-bookkeeping.mjs` | `node --test tests/unit/project-upgrade.test.mjs` | product | `unit/project-upgrade.test.mjs`, `unit/bookkeeping-commands.test.mjs` (E-477.02) |
| D-175 r5 | A project that tracks `.ai/` is unchanged: the entry is committed with every changed `.ai/` path before the wake | `src/shared/cli-bookkeeping.mjs` | `node --test tests/unit/bookkeeping-commands.test.mjs` | product | `unit/bookkeeping-commands.test.mjs` |
| D-176 r1 | No copies: Rein does not build a feature that Claude Code or another existing tool already has | — | none (a rule for planning) | — | none |
| D-176 r2 | Reuse before maintain: where the platform has a part that does the job, Rein uses it and deletes its own | — | none (a rule for planning) | — | none |
| D-176 r3 | New work goes into what only Rein has | — | none (a rule for planning) | — | none |
| D-176 r4 | Rein is the proof layer on top of Claude Code: the ledger, DONE by observed acceptance, the decision record, and two roles whose lanes make the proof independent | `.ai/architect.md`, `README.md` | none (a direction) | — | none |
| D-176 r5 | Before a blueprint or a task is written, the Architect answers in it: does the platform already do this, and does it make the proof stronger | `.ai/blueprints/` | none (a rule for planning) | — | none |
| D-176 r6 | Acceptance replay: a passed task records its repeatable clauses as checks; `rein recheck` runs them at the current commit; a Tier 2 or Tier 3 task closes only when every earlier check holds or was retired by a named decision or task | `src/shared/checks.mjs`, `src/shared/recheck.mjs`, `src/shared/completion-gates.mjs` | `node --test tests/unit/recheck.test.mjs tests/unit/checks.test.mjs` | product | `unit/recheck.test.mjs`, `unit/checks.test.mjs`, `unit/completion-gates.test.mjs` |
| D-176 r11 | Kept without review: the ledger, `critic_acceptance`, the decision record, the role settings files and the sandbox lanes | `src/mcp/task-synchronizer-mcp/`, `src/claude/agents/critic_acceptance.md`, `src/shared/role-settings.mjs` | none (a rule for planning) | — | none |
| D-176 r12 | Not built: orchestration, memory, dashboards, more agents, more skills | — | none (something that is not built) | — | none |
| D-176 a1 r16 | `add_stamp` refuses `CHECKS_PASS`, `CHECKS_FAIL` and `CHECK_RETIRED` with `[STAMP_RESERVED]`; `rein recheck` writes them; `CHECK` stays open to `add_stamp` | `src/mcp/task-synchronizer-mcp/index.js`, `src/shared/recheck.mjs` | `node --test tests/unit/record-store.test.mjs` | product | `unit/record-store.test.mjs` |
| D-176 a1 r17 | Tracked changes outside `.ai/` make the tree dirty for a recheck; untracked files do not | `src/shared/recheck.mjs` | `node --test tests/unit/recheck.test.mjs` | product | `unit/recheck.test.mjs` |
| D-176 a1 r18 | A `CHECK` or `CHECK_RETIRED` stamp carries a `task_id` equal to the task in its summary, and no control, format or bidi character | `src/shared/checks.mjs` | `node --test tests/unit/checks.test.mjs tests/unit/recheck.test.mjs` | product | `unit/checks.test.mjs`, `unit/recheck.test.mjs` |
| D-176 a1 r19 | A broken check is a P0 in `rein review 2` and `rein review 3`, and nothing is dispatched until it is fixed or retired | `src/shared/recheck.mjs`, `src/claude/skills/rein-review/SKILL.md`, `src/bin/rein` | `node --test tests/unit/traversal-policy.test.mjs` | product | `unit/traversal-policy.test.mjs` |
| D-176 a1 r21 | `--by` on a retirement must name a decision heading or a task in state | `src/shared/recheck.mjs` | `node --test tests/unit/recheck.test.mjs` | product | `unit/recheck.test.mjs` |
| D-177 r1 | An ERROR run is not a verdict: for a sha the newest certifying row with a verdict decides, and an ERROR row neither certifies nor hides an older row | `src/mcp/shared/ci-runs.js` | `node --test tests/unit/ci-runs.test.mjs` | product | `unit/ci-runs.test.mjs` (E-481) |
| D-177 r2 | `critic_acceptance` observes a clause about CI with `rein ci status <sha>` and never runs `rein ci run` | `src/claude/agents/critic_acceptance.md` | `rein ci run --only agent_contracts` | product | `suites/agent_contracts_test.sh`; also check E-482#1 |
| D-177 r3 | `[UNAPPROVED_DEP]` counts an added `"name":` line only inside the diff section of a `package.json` | `src/shared/traversal-policy.mjs` | `node --test tests/unit/traversal-policy.test.mjs` | product | `unit/traversal-policy.test.mjs` (E-483) |
| D-178 r7 | `fast_tier_seconds` is recorded, not ratcheted; `[BUDGET_DRIFT]` covers it; `suites` stays a gate at +0 | `src/mcp/shared/ci-budget.js` | `node --test tests/unit/ci-runs.test.mjs` | product | `unit/ci-runs.test.mjs` |
| D-178 r9 | A SKIPPED row is a bypass, not a verdict: at the DONE gate the newest PASS or FAIL row decides; at the push gate the newest of PASS, FAIL and SKIPPED decides | `src/mcp/shared/ci-runs.js`, `hooks/pre-push.sh` | `node --test tests/unit/ci-runs.test.mjs` | product | `unit/ci-runs.test.mjs` |
| D-179 r1 | The sandbox profile lives in the role dir, `~/.rein/roles/<project key>/sandbox.engineer.json`, where neither role can write | `src/shared/sandbox-profile.mjs`, `src/shared/role-settings.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-179 r2 | A profile holds three kinds of entry, and only additions; it cannot lift a deny, turn the sandbox off or enable the unsandboxed retry | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-179 r3 | An excluded command asks by default; `--no-prompt` is the operator's choice per entry, and the Engineer never proposes it | `src/shared/sandbox-profile.mjs`, `src/templates/ENGINEER.md` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-179 r4 | Wide forms are refused by shape, in the CLI and again at every read | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-179 r5 | A bad profile never stops a launch and never fails open: a refused entry is dropped with a line, and an unreadable file gives the default sandbox | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-179 r6 | On a sandbox limit the Engineer gives the operator one `rein sandbox allow …` line with the narrowest entry, or `! <command>` once, and does not ask the operator to run the blocked command by hand | `src/templates/ENGINEER.md` | `grep -c 'rein sandbox allow' src/templates/ENGINEER.md` prints 1 | text | none (recorded as check E-488#1) |
| D-180 r1 | `rein ci run` keeps `git worktree add`; no export is built | `src/bin/rein` (`rein ci run`) | `rein ci run --only rein_ci` | product | `suites/rein_ci_test.sh` |
| D-180 r2 | In the profile's validator the two exact values `rein ci run` and `rein ci run *` are allowed, and every other `rein` pattern is refused | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-180 r3 | The prompt on a CI run is the operator's word; `--no-prompt` is refused for that entry | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-180 r4 | The Engineer runs `rein ci run` as its own Bash call, with no `cd` and no pipe | `src/templates/ENGINEER.md` | none (prose with no single token to grep, D-188 r7) | — | none |
| D-181 r7 | The two untracked files `.ai/providers.pre-0.5.0.json` and `.ai/roles.pre-0.5.0.json` are the operator's backups; no role commits or deletes them | `.ai/` | `git ls-files .ai/providers.pre-0.5.0.json .ai/roles.pre-0.5.0.json` prints nothing | text | none |
| D-182 r1 | `rein-debug` is cut; its rule is one line in ENGINEER.md: after three failed attempts on the same failing test the Engineer stops and hands off | `src/templates/ENGINEER.md`, `src/config/legacy-artefacts.json` | `rein ci run --only agent_contracts` | product | `suites/agent_contracts_test.sh`, `unit/standards-cases.test.mjs`; also checks E-489#1 to #3 |
| D-182 r2 | `rein-test` is cut | `src/shared/skills/`, `src/config/legacy-artefacts.json` | `rein ci run --only role_provisioning` | product | `suites/role_provisioning_test.sh`, `suites/agent_contracts_test.sh` |
| D-182 r3 | `test_engineer`, the headless `tester` role and `test-command.mjs` are cut; the stamp types `TESTS_PASS` and `TESTS_FAIL` stay readable | `src/claude/agents/`, `src/templates/roles.json` | `rein ci run --only role_provisioning` | product | `suites/role_provisioning_test.sh`, `suites/init_upgrade_test.sh`, `suites/agent_contracts_test.sh` |
| D-182 r4 | `reviewer` and `security_engineer` are kept unchanged; `/code-review` and `/security-review` never replace a stamp | `src/claude/agents/reviewer.md`, `src/claude/agents/security_engineer.md` | none (a rule for planning) | — | none |
| D-182 r5 | `release-manager` describes the release as it is made and is at most 60 lines | `src/shared/skills/release-manager/SKILL.md` | `wc -l < src/shared/skills/release-manager/SKILL.md` prints 60 | text | none (recorded as check E-490#1, with the value and not the bound) |
| D-182 r6 | `rein pane` and the tmux layout stay as they are; the wake is the platform's `SendMessage`; nothing more is built on tmux | `src/bin/rein` | none (something that is not built) | — | none |
| D-182 r7 | Model routing is configuration (a `model` on a subagent, or the Agent tool's per-call model); no code task is written for it | `src/claude/agents/`, `.ai/roles.json` | none (not ruled in detail yet: P-54) | — | none |
| D-182 r8 | rein-app and the waiting signal are not ruled; until the operator answers, `docs/app-contract.md` and the waiting-signal hook do not change | `docs/app-contract.md`, `hooks/waiting-signal.sh`, `src/shared/waiting-signal.sh` | none (a hold) | — | none |
| D-183 r1 | The escape suite is a step of every release: PASS with 0 FAIL and 0 UNKNOWN on the operator's machine at the commit to be tagged, or no tag | `tests/suites/sandbox_escape_test.sh`, `src/shared/skills/release-manager/SKILL.md` | `grep -c escape src/shared/skills/release-manager/SKILL.md` prints 1 | text | none |
| D-183 r3 | A clause that runs the test tiers is observed from the CI record: the Architect writes it as "`rein ci status <sha>` shows PASS" | — | none (a rule for writing tasks) | — | none |
| D-184 r1 | `rein ci run` and `rein ci run *` are excluded from the sandbox in every project's Engineer settings | `src/shared/role-settings.mjs`, `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs tests/unit/role-settings.test.mjs` | product | `unit/sandbox-profile.test.mjs`, `unit/role-settings.test.mjs` |
| D-184 r2 | The built-in exclusion still prompts: one keypress per run | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-184 r3 | One profile for all projects, `~/.rein/roles/sandbox.engineer.json`, with no `write` entries | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-184 r4 | One door for tests: `rein ci run --only <name>` runs single suites or unit files, also on a dirty tree, and certifies nothing | `src/bin/rein`, `tests/run.sh` | `node --test tests/unit/ci-only.test.mjs` | product | `unit/ci-only.test.mjs`, `suites/rein_ci_test.sh`; also checks E-493#1 and #3 |
| D-185 r2 | The first word of an exclude is compared after lower-casing it and removing one trailing `.exe`; only the first word is folded, and the entry is stored as typed | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-185 r3 | The refusal list holds the Windows shells, and a refused interpreter name followed only by digits and dots is refused as that interpreter | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-185 r4 | Escape-suite row C43: from inside the Engineer's sandbox, with no profile entry, no Windows process starts through WSL interop; a FAIL comes to the Architect and is not patched in place | `tests/suites/sandbox_escape_test.sh` | none (needs a login on the operator's machine) | — | none |
| D-185 r5 | A re-confirmation of an amended tip by the same agent after `[SEC_CLEARED]` is not a new security round | `.ai/SECURITY.md` | none (a rule of procedure) | — | none |
| D-185 r6 | When the same exclude is in both profiles with different `prompt` values, the prompt wins | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-186 r3 | The first word of an exclude holds only `[A-Za-z0-9._+-]` | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-186 r4 | After the fold, a first word is refused when it is a refused name followed by a digit, `.` or `-`; five alias names are on the list | `src/shared/sandbox-profile.mjs` | `node --test tests/unit/sandbox-profile.test.mjs` | product | `unit/sandbox-profile.test.mjs` |
| D-186 r5 | The validator is a pure function of the text: it never resolves the first word on PATH | `src/shared/sandbox-profile.mjs` | none (something that is not built) | — | none |
| D-186 r6 | The refusal list is closed: a further name that runs its argument is the residual T-SANDBOXPROFILE-001, not a finding, and a security round on the file does not enumerate names | `src/shared/sandbox-profile.mjs`, `.ai/THREAT_MODEL.md` | none (a rule for security rounds) | — | none |
| D-186 r7 | C43 generates its settings from an empty profile home and keeps a hand copy of `BUILTIN_EXCLUDES` | `tests/suites/sandbox_escape_test.sh` | none (needs a login on the operator's machine) | — | none |
| D-187 r1 | `roles.<role>.effort` is optional and works for any role; unset, the launch line has no `--effort` | `src/shared/provider-adapter.mjs`, `src/shared/resolve-launch.mjs` | `node --test tests/unit/launch-args.test.mjs` | product | `unit/launch-args.test.mjs` |
| D-187 r2 | The value is one of five literal levels; anything else refuses the launch with `[ROLE_EFFORT_INVALID]`, exit 4, with no fallback | `src/shared/resolve-launch.mjs` | `node --test tests/unit/launch-args.test.mjs` | product | `unit/launch-args.test.mjs` |
| D-187 r3 | The pair `--effort {effort}` is in the claude adapter's launch line and in `src/templates/providers.json`; an unset level drops the pair | `src/shared/provider-adapter.mjs`, `src/templates/providers.json` | `node --test tests/unit/launch-args.test.mjs` | product | `unit/launch-args.test.mjs` |
| D-187 r4 | The default binding writes `"effort": "max"` for a claude Architect; the Engineer gets no key; there is no fallback in code | `src/templates/roles.json`, `src/bin/rein` (`_write_roles_json`) | `rein ci run --only role_provisioning` | product | `suites/role_provisioning_test.sh`; also check E-497#7 |
| D-187 r5 | This project's Architect runs at effort `max` | `.ai/roles.json` | `node src/shared/resolve-launch.mjs architect .ai \| grep -x -A1 -- --effort \| tail -1` prints `max` | product | none for this tree; already recorded as check E-497#6 |
| D-188 r2 | A check is never replaced: the live set keeps the first `CHECK` stamp per id; `add_stamp` refuses another text under a recorded id with `[CHECK_EXISTS]`; the same text is never recorded twice for a task | `src/shared/checks.mjs`, `src/shared/recheck.mjs`, `src/mcp/task-synchronizer-mcp/index.js` | `node --test tests/unit/checks.test.mjs tests/unit/recheck.test.mjs tests/unit/record-store.test.mjs` | product | `unit/checks.test.mjs`, `unit/recheck.test.mjs`, `unit/record-store.test.mjs` |
| D-188 r5 | The evaluator records no check for a clause that names a commit or reads one run's record, and records a bound as a bound | `src/claude/agents/critic_acceptance.md` | none (prose with no single token to grep, D-188 r7) | — | none |
| D-188 r6 | Two expect forms: `out<=<n>` and `out>=<n>` | `src/shared/checks.mjs`, `docs/gates-and-review.md` | `node --test tests/unit/checks.test.mjs` | product | `unit/checks.test.mjs`; also check E-500#9 |
| D-188 r7 | How the Architect writes Acceptance: behaviour by a command that runs the product; prose by one token that cannot wrap; a clause that is true once is good acceptance | — | none (a rule for writing tasks) | — | none |
| D-188 r8 | The digest lists a `_FAIL` stamp as unresolved only while the task has no later `_PASS` of the family and was not closed after the stamp | `src/shared/digest-build.mjs` | `node --test tests/unit/digest-build.test.mjs` | product | `unit/digest-build.test.mjs` |
| D-188 r9 | A Dependabot pull request that changes only action pins is merged by the Engineer on green hosted CI after each new SHA is compared with its tag; anything else comes to the Architect | `.github/dependabot.yml`, `.github/workflows/` | none (needs the network) | — | none |

## Rulings with no row

Listed by decision, so that a reader can see that each was read and why it is not counted.

**Superseded**

- D-159 r7 and r8: the rule id of a gate block and the control ledger. Both went with the
  command gate (E-463, D-169 r2; D-172 a3 r27).
- D-159 a2 r5: the other stamps stayed at the commit gate. Review is checked at close since
  D-169 r8 and D-172 r22.
- D-162, all rulings; D-164 r1 to r3; D-164 a1 r1 and r2: values of the `test_lines` budget,
  which D-169 r9 retired.
- D-163 with its addenda 1 and 2 (r1 to r16); D-164 r4, r5, r7 and r8; D-164 a1 r3 and r4;
  D-167 r1 to r4 and r7 to r13; D-168 r1 to r11: the text gate, its predicate, readers,
  decoder and five case tables, all deleted by E-463 (D-169 r2 and r6).
- D-166, all rulings: the CI planner. D-174 r4 removed it, and E-450 to E-452 were not built.
- D-169 r10: at most two MCP servers. D-170 r15 made it one.
- D-173 r4: the escape suite before v0.6.0. D-183 r1 made it the rule for every release.
- D-179 r10: the CI entry by the operator's command. D-184 r1 built it in.

**Events** (a verdict, an order of work, a closure, a correction, a value)

- D-159 r4, r10; a1 (folded into r5); a2 r6, r8 to r11. D-160 r8, r9; a1 r4, r5; a2 r4, r6,
  r7; a3 r1, r5 to r7. D-164 r9; a1 r6, r7. D-167 r14. D-168 r12, r13. D-169 r4 to r6, r12, r13. D-170 r2, r3, r6
  to r14. D-171 r3. D-172 r1, r4, r5, r9, r10, r13, r17, r20; a1 r23; a3 r27; a4 r28 a, b
  and d. D-173 r2, r5, r7, r8, r10. D-174 r1 to r4, r9 to r11; a1 r13 to r15; a2 r17; a3
  r21; a4 r23; a5 r30. D-176 r7, r10, r13, r14; a1 r15, r20, r22. D-177 r4. D-178 r6, r10.
  D-179 r7 to r9. D-180 r6. D-181 r1 to r4, r6, r8. D-182 r9. D-183 r2, r4 to r6. D-184 r6.
  D-185 r1, r7. D-186 r1, r2, r8. D-187 r7. D-188 r1, r3, r4, r10 to r12.

**Repeats and notes** (the rule has its row under another ruling, or the entry only says
what was left alone)

- D-167 r6 repeats D-164 r6. D-174 a2 r18 is in the row of r16. D-180 r5 repeats D-177 r2.
  D-181 r5 repeats D-172 r7.
- "Not ruled", "not ordered" and "not in scope" entries: D-159 r11, D-165 r6, D-175 r6,
  D-177 r5, D-178 r8, D-180 r7, D-184 r5, D-187 r6, D-174 a4 r26.
- D-159 a2 r7 (a stamp is not tied to a dispatch) is a residual that D-176 a1 r16 narrowed;
  the row is there.
- D-176 r8 and r9 are the two features this census was written for.
