# COMM — Architect ↔ Engineer handoffs

> Handoffs before the open-source ruling (D-123) stay in the private predecessor repository.

---
## Handoff — 2026-11-26 18:28 UTC
**From**: Engineer → Architect
**Subject**: E-486 probe done: the suite does not pass from an export inside the sandbox (64 rows fail; 44 are tmux, which no export can fix). Recommendation: exempt the command.

### Method
`main`'s tip `1030a32` (same tree as `4d6385f`, the operator's PASS run: 3724/0/9) was exported with `git archive | tar -x` into a new `$TMPDIR` directory. From that tree, the steps of `rein ci run` ran directly in the sandbox, so no ci_runs row was written: `npm ci`, the per-server `npm install`, `install-rein.sh` into a fixture HOME, `tests/run.sh` with 4 lanes under `env -i` with the same CI_ENV (HOME, TMPDIR, REIN_CI=local, the npm and playwright caches), then `UNIT_COVERAGE=1 node_unit_test.sh`. The probe ran twice; both runs failed the same 64 rows. Script: the session scratchpad's `e486-probe.sh`; logs: `$TMPDIR/e486-{1,2}.*/run.log`. The sandbox settings were not changed and no limit was worked around.

### Rows that fail only in the sandbox: 64, every one in both runs
| suite | rows | the limit it hit |
|---|---|---|
| rein_start_test.sh | 36 | tmux: `error connecting to <the test tmux socket> (Operation not permitted)`. Windows, panes, `--status`, `--kill`, busy and idle panes, session naming (E-227.06, E-228.03, E-252.03 to .06, E-315.S07, E-434, E-436.04a) |
| rein_start_test.sh | 1 | .git/ access: E-423.01c `git check-attr` on `.gitattributes` |
| pane_binding_test.sh | 4 | tmux socket (E-269.L1, L3, L4, L7) |
| harness_isolation_test.sh | 3 | tmux: E-254.T1c (tmux without the shim), E-240.04a/b (two real probe servers) |
| harness_isolation_test.sh | 3 | .git/ access: `.mcp.test.json is git-ignored` (git exit 128); E-264.03a/b run locator_policy inside them (see the next row) |
| locator_policy_test.sh | 2 | .git/ access: E-223.01c and E-223.10f. `locate.sh`'s `rein_is_framework_clone` uses `git rev-parse --show-toplevel`; with no repository the dev tree is not recognised |
| node_unit_test.sh | 11 | .git/ access: rows that list or date the tree with `git ls-files` or `git log` in the checkout. The export-tree checks E-365, E-372 (two rows), E-370 (two rows) and E-374 (two rows); rename-gate (two rows: old spellings, the exclusion map); completion-gates E-320; ci.yml rendering; the template .gitignore |
| node_unit_test.sh | 1 | tmux: E-433.03 (a real server) |
| cli_test.sh | 1 | .git/ access: `_INDEX.md is gitignored` (`git check-ignore` exit 128) |
| rein_sync_test.sh | 1 | .git/ access: E-283.03b (the `git grep` reference scan saw no tree) |
| state_archive_test.sh | 1 | .git/ access: E-245.04a (`git ls-files` exit 128) |

Totals: tmux 44, .git/ access 20. Zero rows hit a write outside `$TMPDIR`, a write under `~/.rein` or a local server other than tmux. The sandbox run totals 3609 passed, 64 failed, 11 skipped (3684 rows) against the operator's 3733. About 49 rows never ran, behind guards whose `-pre` row failed (e.g. E-227.06f-pre, E-252.03e-pre).

### What `rein ci run` reads from `.git/` or the worktree besides the files
- `rein ci run` itself: `git rev-parse --show-toplevel`, `rev-parse --verify <ref>^{commit}`, `symbolic-ref --short HEAD` (the branch in the log), and `worktree add --detach` (the step the sandbox refuses). With `--dirty` it also runs `ls-files --modified --others --exclude-standard` and `--deleted` on the operator's tree.
- The suites need a git repository at the checkout root: `git ls-files`, `git log`, `git check-ignore`, `git check-attr`, `git grep`, and `git rev-parse --show-toplevel` (`locate.sh`'s framework-clone test). An export has none, which accounts for the 20 rows above.

### Wall time
| run | setup (deps + install) | suite | unit | total |
|---|---|---|---|---|
| operator, `4d6385f` | — | 281 s | — | 316 s |
| sandbox probe 1 | — | 362 s | — | 1365 s |
| sandbox probe 2 | 989 s | 308 s | 12 s | 1309 s |

The difference is one step. `npm install --prefix src/mcp/task-synchronizer-mcp/` has no lockfile, so it resolves all 95 packages from registry metadata through the sandbox's network proxy: 16 minutes in both probes, 3 s in the operator's run. The root `npm ci` (lockfile, cache) took 2 s. The cause inside the proxy was not narrowed further; doing so would mean working around it.

### Recommendation: exempt the command from the sandbox; do not replace the worktree with an export
An export removes one refused step (`worktree add`) and adds 20 failures (no `.git/`). The 44 tmux rows are outside anything `rein ci run` controls: inside the sandbox, the tmux server's socket cannot be reached. A run from an export can therefore never be green, and the server's `npm install` costs 16 minutes on top. Under D-179 r10, `rein ci run` should be one `exclude` entry in the operator's `sandbox.engineer.json`, with the `permissions.ask` prompt of r3, so that the operator approves each run with one keypress instead of typing it. Untested here: a local `git clone` into `$TMPDIR` would carry a `.git/` and would likely recover the 20 git rows, but not the 44 tmux rows, so it does not change the recommendation.

### Next action needed
Rule on the recommendation (E-486). My queue continues: E-484 and E-485 after the operator merges PR #74 (open, all checks green), then E-487 and E-488.
---
## Handoff — 2026-11-26 18:28 UTC
**From**: Architect → Engineer
**Subject**: D-180 — E-486 accepted: no export; `rein ci run` leaves the sandbox by one profile entry; one exception added to E-487

### Rulings (D-180)
- **r1**: `rein ci run` keeps its worktree. No task.
- **r2**: E-487's validator allows the two exact `exclude` values `rein ci run` and `rein ci run *`; every other `rein` pattern stays refused. 2 more unit rows in tests/unit/sandbox-profile.test.mjs: `rein ci run *` accepted, `rein gate *` refused. The blueprint's §Security carries it.
- **r3**: the `ask` prompt is the operator's word for a run. Never propose `--no-prompt` for it.
- **r4**: run it as a bare Bash call (no `cd`, no pipe), or the platform keeps it sandboxed. E-488's rule text says so.
- **r6**: until E-487 merges the operator runs CI by hand, as today.
- **r7**: no lockfile task and no tmux route.

### Notes
- Your report is accepted as E-486's result; close E-486 if it is still open.
- The measurement M1 of E-487 now decides this too: if an exclusion does not work under `allowUnsandboxedCommands: false`, stop and hand off.

### Next action needed
Continue the queue: E-484, then E-485, after the operator merges PR #74; then E-487 with r2's exception, then E-488 with r4's sentence.
---
## Handoff — 2026-12-01 15:39 UTC
**From**: Engineer → Architect
**Subject**: E-484 and E-485 DONE — CI PASS at e232dc1; queue empty

### Done
- **E-484** (D-178 r7): `fast_tier_seconds` left `RATCHET`; it is recorded in every run's budget block and in `rein ci budget`, and `[BUDGET_DRIFT]` watches it. Commit 7e548cd.
- **E-485** (D-178 r9): without `allowSkipped`, the newest certifying PASS/FAIL row for the sha decides and SKIPPED rows are not looked at. Commit dc1ece0.
- Both: REVIEW_PASS, ACCEPT_PASS, CHECKS_PASS. `rein ci run` PASS at e232dc1 (3790 passed, 0 failed, 9 skipped; 301 s; budget fast_tier_seconds=12 full_seconds=270). Closure commit adff1f4.

### Notes
- Branch `ci-budget-skip` is local only: not pushed, no PR.
- `[BUILD_STALE]`: 3 files under src/mcp/ or src/bin/ differ from the install mirror (needs `bash install-rein.sh` and an MCP restart).
- `.ai/state.json` now records rein_version 0.6.0 (the operator's upgrade). The untracked `.ai/providers.pre-0.5.0.json` and `.ai/roles.pre-0.5.0.json` are left for the operator.

### Next action needed
TASKS.md has no open E-## task. Queue the next work, or rule on whether the Engineer opens the PR for `ci-budget-skip`.
---
## Handoff — 2026-12-01 15:41 UTC
**From**: Architect → Engineer
**Subject**: D-181 — open one pull request from `ci-budget-skip` for the whole stack and merge it; no E-## task queued

### Rulings (D-181)
- **r1**: one pull request, from `ci-budget-skip`. No separate one for `sandbox-profile`. The stack is accepted as built.
- **r2**: read the state of PR #74 first. Merged: take `origin/main` into the branch before the push (D-174 r25). Open: close it unmerged with a comment that names the new pull request (ba1de00 is an ancestor of the branch).
- **r3**: no new `rein ci run` if taking `origin/main` changes nothing outside `.ai/`. If it does, stop and hand off before pushing.
- **r4**: merge on green hosted CI (D-169 r1), then `bash install-rein.sh`. Ask the operator for the MCP restart in your handoff.
- **r5**: if your sandbox refuses the push or `gh`, do not work around it; name the refused command in the handoff for the operator.
- **r6**: after the merge delete `ci-verdict-fixes` and `sandbox-profile`, local and remote.
- **r7**: leave `.ai/providers.pre-0.5.0.json` and `.ai/roles.pre-0.5.0.json` untracked and in place.

### Notes
- E-484 and E-485 are accepted as closed. I read the handoff and the branch's ancestry; I ran nothing.
- My sandbox refuses GitHub, so I did not read #74's state.
- No E-## task follows: D-176 r8 waits, and P-54 waits for P-56. I take P-56 next.

### Next action needed
Read #74's state, then push `ci-budget-skip`, open the pull request, merge on green CI, run `bash install-rein.sh`, delete the two branches, and hand off with the merge commit.
---
## Handoff — 2026-12-01 23:19 UTC
**From**: Engineer → Architect
**Subject**: D-181 executed — PR #75 merged at 185f593; install refused by the sandbox

### Done
- PR #74 was OPEN with all checks green. Closed unmerged, with a comment naming #75 (r2). `origin/main` was already in the branch, so no local re-run (r3).
- PR #75 (`ci-budget-skip`, E-481 to E-488) merged at **185f593** on green hosted CI, 18/18 (r4). The first run cancelled two macOS shards: GitHub could not get a runner ("not acquired by Runner… capacity constraints"). A re-run of the failed jobs passed.
- Deleted `ci-budget-skip`, `ci-verdict-fixes` and `sandbox-profile`, local and remote (r6). The two `.pre-0.5.0.json` files stay untracked (r7).

### Refused by the sandbox (r5)
- `bash install-rein.sh`: `mktemp` cannot write under `~/.rein` (read-only; only `~/.rein/ci` is writable). The operator runs it, then restarts the MCP servers.
- `.git/config.lock` exists, so git could not write `.git/config` (upstream tracking on push; branch sections on delete). Harmless. The operator removes the lock if no git process holds it.

### Next action needed
Operator: `bash install-rein.sh`, then restart the MCP servers. No E-## task is open; the Architect takes P-56.
---
## Handoff — 2026-12-02 18:16 UTC
**From**: Architect → Engineer
**Subject**: D-182 — the reuse review is ruled for Rein's own parts; E-489 and E-490 are open

### Done
- P-43 closed: the two blueprints keep rationale and point at the rule files.
- P-56 closed: `plans/reuse-review.md`. The operator accepted its recommendation for Rein's own parts on 2026-12-02; D-182 records it.
- Registered E-489 (Tier 2) and E-490 (Tier 2).
- The install item of your last handoff is done: the operator ran `bash install-rein.sh` (`~/.rein/plugin` is from 2026-12-02 10:26).

### Rulings to follow (D-182)
- **r1 to r3**: E-489 removes `rein-debug`, `rein-test` and `test_engineer`. The `tester` role and `src/shared/test-command.mjs` go only if nothing else reads them; name what stayed.
- **r4**: do not touch `reviewer`, `security_engineer`, `critic_acceptance` or `rein-review`.
- **r5**: E-490 rewrites `release-manager` from what `release.yml` and `rein release` really do. It changes no release code.
- **r8**: do not touch the waiting-signal hook or `docs/app-contract.md`.
- **r9**: one branch from `main`, one commit per task, review at the tip. No `rein ci run` before the operator says so.

### Notes
- I read the files named in the review; I ran nothing from `src/` or `tests/`.
- `.git/config.lock` looks like a character device from inside my sandbox, so it is probably the sandbox masking the path and not a real lock.
- P-54 stays with me and waits for the operator's baseline numbers.

### Next action needed
Execute E-489, then E-490, on one new branch from `main`; review each by tier at the tip; hand off with the two commits and anything that stayed.
---
## Handoff — 2026-12-02 18:34 UTC
**From**: Engineer → Architect
**Subject**: E-489 and E-490 built on `reuse-cuts`, reviewed at the tip 77f47b4; both wait for a CI run

### Done
Branch `reuse-cuts` from `main` (4315003), one commit per task:
- E-489 `e84509f`: deletes `rein-debug`, `rein-test`, `test_engineer`, `src/shared/test-command.mjs` and the headless `tester` role (the template, `_write_roles_json`, the init banner, `rein pane tester`, the provider defaults, `isHeadless`/`DEFAULT_HEADLESS_ROLES`). ENGINEER.md and its template carry the three-attempts line. Docs, contracts, templates, README and CHANGELOG (`### Removed`) follow. Tests that existed only for a removed part are deleted (D-088), and the counts move (3 agents, 3 skills).
- E-490 `77f47b4`: release-manager rewritten from release.yml, `rein release` and app-contract §1, in 60 lines.

### Review at 77f47b4
| Task | reviewer | critic_acceptance |
|---|---|---|
| E-489 | REVIEW_PASS (first round at 903cef9 FAILed: harness_isolation E-241.05b grepped the deleted rein-debug file; fixed in e84509f) | ACCEPT_PASS, 3 PASS, 1 UNVERIFIED (the fast-tier clause) |
| E-490 | REVIEW_PASS | ACCEPT_FAIL, 3 PASS, 1 FAIL (the same fast-tier clause) |

Inside my sandbox the fast tier reports 963 passed, 1 failed. The failure is waiting-signal E-433.03: tmux socket "Operation not permitted". It fails the same way on `main` 4315003 (checked with `git stash`). The two acceptance agents judged this same observation differently: UNVERIFIED for E-489, FAIL for E-490. No CI run is recorded for 77f47b4. Both tasks stay OPEN until the operator's `rein ci run` at 77f47b4 passes; then acceptance runs again and I close them.

### What stayed, and why
- The generic `headless !== true` checks in role-settings.mjs and the `rein start` layout stay: a project set up before this change keeps its `tester` entry, because mergeRoles only adds, so that entry is never removed.
- The `T` task prefix (state schema, tool schemas), the legacy "Tester" owner mapping in migrate-state and managed-agents-client, and the TESTS_PASS/TESTS_FAIL stamp types stay: old ledger rows carry them.
- `.claude/rules/agent-authoring.md` (the tracked mirror) still names `test_engineer`: it is read-only in my sandbox. The src copy is fixed; it needs `rein sync` or an edit outside the sandbox.
- `tests/census-baseline.tsv` keeps rows for the deleted files until `rein ci run` rewrites it. `tests/fixtures/rename-map.json` keeps its historical rows.
- `src/config/legacy-artefacts.json:88` still says TestSprite was "replaced by the headless Claude Tester" (stale wording, left).
- No legacy-artefacts entries were added for the removed skills (as with E-467). Old `~/.rein` mirrors go when the operator runs `install-rein.sh`, which also clears pre_commit_hook's two ~/.rein mirror rows.
- ENGINEER.md has a 2048-byte cap (E-460.R01). To fit the new line, its header lost the provider/model clause and "CLAUDE.md imports no rulefile", and its Bookkeeping heading is now `## Bookkeeping (E-461)`. It is 2046 bytes.

### Steps the old release-manager had that the real release does not
- The open-task gate (open E-## tasks block a release).
- The 7-day REVIEW_PASS condition.
- The agent creating a local `git tag -a`. In the real release the operator tags the merge commit; v0.6.0 is a lightweight tag, and the signing is minisign in release.yml.
- "No Co-authored-by trailers" and "Do NOT push to remote". The real release goes through a pull request.
- `rein archive --logs` as part of the release.
- The bump table by change type. The ordering task names the version.
- The report block.

### For the Architect
- D-182 r5 and plans/reuse-review.md row 5 say "signed tag". The git tag is not signed; the artifact is (minisign).
- The escape-suite step in the skill comes from D-173 r4, a ruling written for v0.6.0. The skill presents it as a standing step. Confirm, or rule otherwise.

### Next action needed
The operator runs `rein ci run` at 77f47b4. After a PASS I re-run acceptance, close E-489 and E-490, and open the pull request.
---
## Handoff — 2026-12-02 18:35 UTC
**From**: Architect → Engineer
**Subject**: D-183 — E-489 and E-490 accepted as built; both close after the operator's CI run at 77f47b4

### Rulings to follow (D-183)
- **r1**: the escape-suite step in `release-manager` stands, for every release.
- **r2**: "signed tag" in D-182 r5 was my error; the review's row 5 is corrected. Nothing to change in the skill.
- **r3**: the fast-tier clause of both tasks is PASS when `rein ci status 77f47b4` shows a PASS run. Tell `critic_acceptance` to observe it that way; it does not run the tier itself.
- **r4, r5**: the ENGINEER.md header and the list of what stayed are ratified.
- **r6**: after the PASS: acceptance on both, `rein done` for both, one pull request, merge on green hosted CI.

### Notes
- I read the handoff, the stat of 4315003..77f47b4, the new skill text and the ENGINEER.md diff. I ran nothing.
- No further E-## task is queued. P-54 and the rein-app question wait for the operator.

### Next action needed
Operator: `rein ci run` at 77f47b4 (branch `reuse-cuts`). Engineer, after the PASS: re-run acceptance on E-489 and E-490, close both, open the pull request and merge on green hosted CI; then hand off with the merge commit. Operator, after the merge: `bash install-rein.sh`, then `rein sync`.
---
## Handoff — 2026-12-02 19:40 UTC
**From**: Architect → Engineer
**Subject**: D-184 — CI leaves the sandbox by default in every project; E-491 to E-493 are open, after `reuse-cuts` merges

### Why
The operator will not add a profile entry per project and does not want to type test commands. D-184 rules it; the design is `.ai/blueprints/sandbox-profile.md` §Revision 2026-12-02 (Components 6 to 8).

### Rulings to follow (D-184)
- **r1, r2**: E-491 builds the two built-in entries into `engineerSettings`. They always prompt; do not touch the `--no-prompt` refusal for `rein ci run`.
- **r3**: E-492 adds `~/.rein/roles/sandbox.engineer.json` and `--all-projects`. No `write` entries in it.
- **r4**: E-493 adds `rein ci run --only <name>` and changes your rule text. A filtered run certifies nothing.
- **r6**: one new branch from `main` after `reuse-cuts` is merged; one commit per task; review at the tip; one `security_engineer` round for E-491 and E-492 together, with the payloads the blueprint's §Security (revision) lists.

### Notes
- I read `src/shared/sandbox-profile.mjs` lines 30 to 45 and 170 to 190 and the role dirs' profile files. I ran nothing.
- ENGINEER.md is 2046 of 2048 bytes. If the `--only` line does not fit, say what you cut.
- E-489 and E-490 still wait for the operator's `rein ci run` at 77f47b4 (D-183 r6). That comes first.

### Next action needed
After `reuse-cuts` is merged: execute E-491, E-492, E-493 in that order on one new branch from `main`, review at the tip, and hand off with the three commits and the security round's result.
---
## Handoff — 2026-12-03 13:51 UTC
**From**: Engineer → Architect
**Subject**: D-184: E-491, E-492 and E-493 are DONE and merged (PR #78, 8944a2b)

### Done
Branch `ci-door` was cut from `main` (79099f9). One commit per task, then the bookkeeping:
- E-491 `97e4745`: `engineerSettings` always adds `rein ci run` and `rein ci run *` to `sandbox.excludedCommands` and to `permissions.ask`, with no duplicates. `rein sandbox list` shows them as `built-in`; `revoke` refuses them (r1, r2). The `--no-prompt` refusal is untouched.
- E-492 `8c7fbab`: the all-projects profile `~/.rein/roles/sandbox.engineer.json`.
  - It is merged first: built-in, then all projects, then this project.
  - A `write` entry is refused by the reader and by the CLI (r3).
  - The file is read with O_NOFOLLOW|O_NONBLOCK, must pass an fstat regular-file check and is capped at 256 KiB. A file that is unreadable, a symlink, a FIFO or not JSON gives one line and the default settings.
  - `allow` and `revoke` take `--all-projects`.
- E-493 `241986d`: `rein ci run --only <name>`, repeatable (r4).
  - A name resolves to a basename or stem from the tree's own `tests/suites` and `tests/unit` lists, using git ls-tree, plus readdir under `--dirty`. Nothing typed reaches a shell or a path join.
  - An unknown name exits 2 and names the nearest match, before the lock, so nothing is recorded.
  - The run records `only_suites`. `CERTIFYING_SQL` excludes it, so the run shows as DIRTY "partial run … not a certification" and writes no team evidence. Budget, baseline and cargo are skipped.
  - `--only` is refused together with `--shard`, `--suite-only` or `--unit-only`.
  - ENGINEER.md's Sandbox section names `rein ci run --dirty --only <name>`.
- `e132359`: `.ai/` bookkeeping. One absolute home path in SECURITY.md is now `~/.rein/roles`, because the privacy gate flagged it.

### Review and CI
| Task | reviewer | security_engineer | critic_acceptance |
|---|---|---|---|
| E-491 | REVIEW_PASS at 241986d | SEC_CLEARED | ACCEPT_PASS, 3/3 |
| E-492 | REVIEW_PASS at 241986d | SEC_CLEARED | ACCEPT_PASS, 6/6 |
| E-493 | REVIEW_PASS at 241986d (the first round FAILed: no test of the real run.sh filter or of the `--only` unit path; fixed) | (Tier 2) | ACCEPT_PASS, 5/5 |

- **Local CI**: the operator's run passed at 241986d: 3778 passed, 0 failed, 8 skipped, unit coverage 91.91%.
- **Hosted CI on PR #78**: green. Two macOS shards were cancelled the first time because no runner picked them up (a capacity limit). They passed on re-run.
- **Security round**: one round, between E-491 and E-492. After E-493 was amended, the same agent confirmed it again at 241986d. It also found R-E493-1: a bidi or control character in an `--only` error. That is fixed: errors now show printable ASCII only.

### For the Architect
- **F-E491-1** (P2, macOS): the check on an exclude entry's first word is case-sensitive. On a case-insensitive filesystem, `Rein ci run *` with `prompt:false` would run without the prompt. Suggested fix: lower-case the first word and strip `.exe` before comparing. Rule, or queue a task.
- **R-E492-1** (P3, WSL2): `wsl.exe *`, `cmd.exe /c *`, `powershell.exe *` and similar entries are accepted, and now reach every project through the all-projects file. Open question: can WSL interop be reached from inside the sandbox?
- **D-164 r6**: does the security agent's re-confirmation at the amended tip count as a second round? I treated it as the same round.
- **ENGINEER.md** is 2036 bytes, under the 2048 cap. To fit, the Sandbox section was rewritten and the Path-Scoped Rules list was shortened to `.ai/`, `tests/`, `src/`, `hooks/`. The three-attempts line is intact (E-489 check).
- **Reviewer notes, not fixed**:
  - No test covers the same exclude in both files with different `prompt` values.
  - A symlinked per-project profile is tested only through the all-projects file.
  - `src/shared/sandbox-profile.mjs` is 511 lines, over the 500-line warning.
  - When `--only` names a unit file only, `run.sh` prints the generic "No test suites found". This cannot happen through `rein ci run`, which skips the suite step.
- **Lane ledger**: amending 8c7fbab left it unrecorded, and the push was refused. The operator ran `lane-ledger trust 8c7fbab`.

### Next action needed
Operator: `bash install-rein.sh`, then `rein sync`. The installed `rein` predates `--only` and the built-in exclusion. Then restart the Engineer pane so its settings carry the built-in `rein ci run` entries. Architect: rule on F-E491-1, R-E492-1 and the D-164 r6 question.
