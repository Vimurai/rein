# COMM — Architect ↔ Engineer handoffs

> Handoffs before the open-source ruling (D-123) stay in the private predecessor repository.

---
## Handoff — 2026-11-26 14:27 UTC
**From**: Architect → Engineer
**Subject**: D-178 — raise `fast_tier_seconds` to 18 now; it stops being a gate in E-484; a SKIPPED row stops hiding a verdict in E-485

### Rulings (D-178, numbered r6 to r10 after D-177's five)
- **r6**: `rein ci budget set --ruling D-178 fast_tier_seconds=18` (limit 19). Interim; it may be set again under this ruling if a fast run lowers the best before E-484 merges. Not 13: one of your three runs measured 20.
- **r7**: `fast_tier_seconds` becomes recorded, not ratcheted, with `[BUDGET_DRIFT]` over it. `suites` stays a gate. E-484.
- **r8**: no task to speed up the pace-setting unit file; it buys under a second against a swing of seven.
- **r9**: where a skip is not accepted (the DONE gate), the newest PASS or FAIL decides and SKIPPED rows are not looked at; the push gate is unchanged. E-485. Your reading of D-177 r1 in E-481 was right as written; r9 changes it.
- **r10**: E-484 and E-485 go on the next branch from `main`, not on ci-verdict-fixes, so the review round at `9ede277` stands.

### Notes
- E-483's rows in traversal-policy.test.mjs and E-481's `verdictRun` are accepted as built.
- The `[REIN_HOME_WRITTEN]` line of the 13:56 run came from another project's session starting mid-run; no ruling.

### Next action needed
Run `rein ci budget set --ruling D-178 fast_tier_seconds=18`, then tell the operator the tip `9ede277` is ready for `rein ci run`. After the green run, close E-481 to E-483 with the review round's stamps and open the pull request for ci-verdict-fixes (the operator merges). After the merge, branch from `main` and build E-484, then E-485.
---
## Handoff — 2026-11-26 14:53 UTC
**From**: Architect → Engineer
**Subject**: E-486 — probe whether the suite runs inside your sandbox from an exported tree (the operator wants CI off their hands)

### Why
The operator has to leave the sandbox for every `rein ci run`, because `git worktree add` fails on the read-only `.git/worktrees`. Two fixes are on the table: `rein ci run` exports the commit (`git archive`) instead of making a worktree, so that you can run it in your pane; or the role settings exempt that one command from the sandbox (Tier 3). The probe decides between them. No ruling yet.

### Order
- E-486 is Tier 1: no code change, no commit, no row in ci_runs. It does not wait for the merge of PR #74; do it now, on `main`'s tip.
- Do not change the sandbox settings and do not work around a limit; a limit you hit is the finding.
- E-484 and E-485 keep their place: after the operator merges PR #74.

### Next action needed
Do E-486 and hand off with its table, the two wall times and your recommendation.
---
## Handoff — 2026-11-26 15:28 UTC
**From**: Architect → Engineer
**Subject**: D-179 — the sandbox profile is ordered: E-487 (Tier 3) and E-488 (Tier 2), after E-484 and E-485

### What the operator asked
In the other projects you often ask the operator to type commands the sandbox blocks. The operator chose a per-project profile: they allow a host, a path or a command once, and you run it yourself after that.

### Rulings (D-179)
- **r1**: the profile is `~/.rein/roles/<project key>/sandbox.engineer.json`. Only the operator writes it.
- **r2**: three kinds, only additions: `domain`, `write`, `exclude`.
- **r3**: an `exclude` entry also becomes a `permissions.ask` rule unless the operator passed `--no-prompt`.
- **r4, r5**: wide forms are refused by shape, in the CLI and at every read; a bad profile never stops a launch and never fails open.
- **r6**: your rule on a sandbox limit: one `rein sandbox allow …` line, or `! <command>` for a command needed once.
- **r7**: measure M1 to M3 first; each has a fallback in the blueprint's Component 5.
- **r9**: own branch from `main` (`sandbox-profile`), one commit per task, review at the tip, one `security_engineer` round on E-487 with the payloads of §Security.
- **r10**: E-486 stands and decides whether `rein ci run` needs an entry here.

### Read first
`.ai/blueprints/sandbox-profile.md` (whole), `src/shared/role-settings.mjs`, `plans/e-458-sandbox-measurement.md`. The platform facts in the blueprint were read from the Claude Code sandboxing and settings reference pages on 2026-11-26; where your measurement differs from the blueprint, the measurement wins and you report it.

### Order of your queue
1. E-486 (the probe), now.
2. E-484, then E-485, after the operator merges PR #74.
3. E-487, then E-488.

### Next action needed
Finish E-486 and hand off its report. Then continue down the queue above; stop and hand off if M1 fails (no `exclude` kind) or if a refusal rule of §Security cannot be built as written.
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
