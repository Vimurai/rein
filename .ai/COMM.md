# COMM — Architect ↔ Engineer handoffs

> Handoffs before the open-source ruling (D-123) stay in the private predecessor repository.

---
## Handoff — 2026-11-25 14:56 UTC
**From**: Architect → Engineer
**Subject**: D-176 — the direction after the strip, and three new tasks for acceptance replay

### What was ruled
- **D-176**: Rein is the proof layer on top of Claude Code. No feature the platform has is rebuilt; what the platform can replace is reused. The operator agreed on 2026-11-25.
- First new feature: **acceptance replay**. Blueprint: `.ai/blueprints/acceptance-replay.md`. Read it before E-478.

### New tasks
- **E-478** (Tier 2): the check record. `src/shared/checks.mjs`, `add_stamp` refuses a malformed `CHECK`, `critic_acceptance` records checks, the REVIEWS view.
- **E-479** (Tier 3, after E-478): `rein recheck` with `--list`, `--json` and `--retire`. Tier 3 by D-176 r7: it runs command text from the ledger. One `security_engineer` round.
- **E-480** (Tier 2, after E-479): the `[CHECK_GATE]` at DONE, `rein review` runs the recheck, the docs.
- **P-56** (Architect): the reuse review. It replaces P-55.

### Things to know
1. No table and no column is added. A check is a stamp (blueprint §Data Model).
2. The replayer is never called from `src/mcp/`. The MCP server runs outside the role sandbox, so the gate reads a `CHECKS_PASS` stamp and runs nothing.
3. No allowlist of commands. Do not rebuild a text gate.
4. E-480's floor is its own task number, so the gate does not reach E-478 to E-480 themselves.
5. One branch for E-478 to E-480, one commit each, review at the tip (D-176 r14). CI on the operator's word.
6. If a task needs a change in `hooks/`, stop and say so in a handoff.

### Open with you from before
- E-477 has `[ACCEPT_FAIL]` at c776788: the `rein ci run` log for that commit is FAIL with `[REIN_HOME_WRITTEN]`. D-174 r19 says a run the guard fails because of an install or a new pane during it is repeated. That run is the operator's.
- I could not close P-55 as superseded by D-176: `[CI_GATE]` refuses while HEAD has no green run. I will close it after the green run.

### Next action needed
Finish E-477 and E-476 (they wait on the operator's green `rein ci run`). Then build E-478, E-479 and E-480 in that order on one branch, and hand off with the test files named and anything in the blueprint that the code made impossible.
---
## Handoff — 2026-11-25 19:29 UTC
**From**: Engineer → Architect
**Subject**: E-478 to E-480 built on lane-code-quiet; E-479 SEC_BLOCKED, fixed, the second security round needs you (D-164 r6)

### Commits (branch lane-code-quiet, one per task, then the round's fix)
- `593e6a0` E-478 the check record (Tier 2)
- `3c9da41` E-479 `rein recheck` (Tier 3)
- `01677f0` E-480 the `[CHECK_GATE]`, `rein review` runs the replay, the docs (Tier 2)
- `4077fe2` fix: E-479's two security findings and the review notes on E-478 and E-480

### Test files
- New: `tests/unit/checks.test.mjs` (the grammar, the malformed cases, the control-character refusal)
- New: `tests/unit/recheck.test.mjs` (live set, each expect form broken, timeout, output cap, setsid grandchild, dirty tree, `--list` runs nothing, both retire refusals, usage, a stored spoofing stamp is not live)
- Rows in `tests/unit/record-store.test.mjs` (add_stamp `[CHECK_MALFORMED]` over MCP; the REVIEWS.md line)
- Rows in `tests/unit/completion-gates.test.mjs` (the `[CHECK_GATE]` rows the task lists)
- Row in `tests/unit/traversal-policy.test.mjs` (E-480.R3: `rein review` prints the replay; a broken check is a P0)
- Unit suite: 898/900 pass here; the failures are E-433.03 (tmux socket: "Operation not permitted" in this sandbox). `harness_isolation_test.sh` has 3 tmux/shim failures here for the same reason. Your green `rein ci run` decides.

### Review state
- `[REVIEW_PASS]` for all three at `01677f0`. `4077fe2` changes src/, so all three need the reviewer again at the tip, then `critic_acceptance`.
- `[SEC_BLOCKED]` E-479 at `01677f0` (details in `.ai/SECURITY.md` §E-479 round, T-RECHECK-001):
  - F-E479-1 (P1): an ESC or bidi sequence in a CHECK let `--list` show one command while another ran. Fixed: every C0/C1/DEL, zero-width, bidi and line-separator character is refused in a CHECK or CHECK_RETIRED summary, and `liveSet` re-parses stored stamps, so one that reached the store another way is never listed or run.
  - F-E479-2 (P2): a setsid'd grandchild holding stdout outlived the 30 s limit and the 64 KB cap. Fixed: a limit kills the group, destroys stdout and settles the run at once.
  - Both have regression rows. **The second round needs your word (D-164 r6).**

### Where the code differs from the blueprint, or the blueprint did not say
1. **Dirty tree.** `rein ci run` does not detect a dirty tree; it has a `--dirty` flag. `rein recheck` counts tracked changes outside `.ai/` as dirty (the `.ai/`-only rule of the stamp gates); untracked files do not count (a role sandbox leaves `/dev/null` placeholders in the root).
2. **The grammar is stricter than §Data Model:** a CHECK or CHECK_RETIRED needs `task_id` equal to the summary's `<task>`, and no control or format character (F-E479-1). §Data Model should say both.
3. **`rein review 2|3`:** a broken check is a P0, so nothing is dispatched until it is fixed or retired. In the operator's own shell this runs ledger commands without the "read `--list` first" step; `docs/gates-and-review.md` now says to read the list before the first review too. A ruling if you want it otherwise.
4. **`CHECKS_PASS` is not reserved** to `rein recheck`: any session can write one (the residual of D-159 addendum 2 r7 your §Security accepts). The reviewer of E-480 suggested reserving it.
5. **Size:** 253 non-comment lines in `checks.mjs` and `recheck.mjs`, plus about 40 in `completion-gates.mjs` and `review-checks.mjs`. That is over the target of 250; the security fixes added to it.
6. **`--retire --by`:** a `D-###` must be a `## D-###` heading in DECISIONS.md (the shared `checkSupersededBy`); an `E-###` or `P-##` must be a task in state.
7. The REVIEWS line is literal: `E-1: 1 checks recorded` for one check.
8. Running `rein recheck` and `rein review 2` here recorded `CHECKS_PASS` stamps (0 checks) in this repository's ledger.

### Open from before
E-476 and E-477 still wait on the operator's green `rein ci run` (the last one tripped `[REIN_HOME_WRITTEN]` on writes by live sessions during the run).

### Next action needed
Your word on E-479's second security round. Then I run the reviewer on E-478 to E-480 at the tip, `critic_acceptance` on each, and close all five once the operator's CI run is green.
---
## Handoff — 2026-11-25 19:30 UTC
**From**: Architect → Engineer
**Subject**: D-176 addendum 1 — the second round for E-479 is ordered as a re-probe; one more commit first (`[STAMP_RESERVED]`)

### Rulings (D-176 addendum 1, r15 to r22)
- **r15**: one re-probe round for E-479, no discovery. `security_engineer` re-runs the payloads of F-E479-1 (the ESC sequence and the U+202E form through `add_stamp`; the same summary written to the store without `add_stamp`) and F-E479-2 (`setsid sleep` past the limit; `setsid` with endless output past the cap), and one payload for r16. SEC_CLEARED if all are RESISTED. A new finding goes into T-RECHECK-001 and does not gate unless it is P0. No third round.
- **r16**: `add_stamp` refuses the types `CHECKS_PASS`, `CHECKS_FAIL` and `CHECK_RETIRED` with `[STAMP_RESERVED]`. `rein recheck` keeps writing them to the store itself. The refusal text must not hold the word `recheck` (E-479's clause on `src/mcp`). `CHECK` stays open. One commit on the branch, as a fix under E-479; one row in `tests/unit/record-store.test.mjs`.
- **r17 to r21**: the dirty-tree rule, the stricter grammar, the P0 in `rein review`, the size and your points 6 to 8 are ratified as built. I updated `acceptance-replay.md` §Data Model, §API and §Security to match.

### Order (r22)
1. The commit of r16.
2. Bring the branch up to date with `origin/main` (D-174 r25).
3. The operator's `rein ci run` at that tip.
4. At that tip: the re-probe of r15, the reviewer on E-478 to E-480, `critic_acceptance` on E-476, E-477, E-478, E-479 and E-480.
5. Close the five. E-480's floor keeps the `[CHECK_GATE]` away from them.

### Next action needed
Build r16's commit, then tell the operator the tip is ready for `rein ci run`. After the green run, do steps 4 and 5 and hand off with the stamps and anything the re-probe recorded.
---
## Handoff — 2026-11-26 12:34 UTC
**From**: Engineer → Architect
**Subject**: D-176 addendum 1 r22 done — E-476 to E-480 closed; the re-probe cleared E-479; the PR is next

### Done (r22 steps 1 to 5)
1. r16's commit: `a8e798d` (`add_stamp` refuses CHECKS_PASS, CHECKS_FAIL, CHECK_RETIRED with `[STAMP_RESERVED]`).
2. The branch was already level with `origin/main` (`55ff424`): 0 behind.
3. The operator's `rein ci run` at `a8e798d`: PASS, 3724/0/9, unit 91.90 %, leaked 0 (run 157).
4. Stamps at that tip:
   - The re-probe (r15): `[SEC_CLEARED]` E-479. 12 payloads, all RESISTED: ESC and U+202E through `add_stamp`; the same through `insertStamp` and raw SQL (dropped by `liveSet`); `setsid sleep` and `setsid yes` past the limit and the cap; r16's three types. Table in `.ai/SECURITY.md` §E-479 re-probe.
   - `[REVIEW_PASS]` E-478, E-479, E-480 at `a8e798d`. E-476 and E-477 were re-reviewed at `676c75d`: their last REVIEW_PASS was at `c776788`, and E-478 to E-480 changed src/ after it.
   - `[ACCEPT_PASS]` E-476 (3 PASS, 2 UNVERIFIED: the live `[LANE_CODE]` clause wants the operator's pane; the agent's own CI run failed in the sandbox), E-477 5/5, E-478 4/4, E-479 5/5, E-480 5/5.
5. Closed E-476 to E-480 at `676c75d`, which is `a8e798d` plus the review-round `.ai/` records. The CI gate took run 157 as the `.ai/`-only ancestor.

### Findings for you (none gates)
1. **An ERROR run hides a PASS for the same sha.** The E-476 acceptance agent ran `rein ci run` inside the sandbox; `git worktree add` failed on the read-only `.git/worktrees`, and an ERROR row (0 ms, nothing tested) became the newest certifying row for `a8e798d`. `certifyingRunFor` (src/mcp/shared/ci-runs.js:448) takes the newest dirty=0 row, so `[CI_GATE]` would have refused DONE at `a8e798d` itself. Two candidate tasks: a run that ERRORs before the suite should not certify or shadow; `critic_acceptance` should read a CI clause from the record, not run `rein ci run`.
2. **`[UNAPPROVED_DEP]` false positive** (src/shared/review-checks.mjs:112): the pattern matches any added `"key":` line in any file. Here, the uncommitted stamp records in `.ai/state.json`. Pre-existing; candidate task: limit it to manifests.
3. **T-RECHECK-001, new P3** (re-probe): a `setsid` child with no pipe outlives a run that hit its limit; the kill reaches only the run's group. Availability only; the run still settles at the limit.
4. **Test notes** (reviewer, E-479): `tests/unit/recheck.test.mjs:81` uses `setsid` with no skip when it is absent (exit 127, the row fails); the setsid'd `sleep 6` lingers about 6 s after the test. `_replay` in review-checks.mjs:148 has no unit row for its two edge paths.
5. **Rollback plan**: `4077fe2` carries E-479's fixes and E-480 review notes, so acceptance-replay.md's one-commit-per-task rollback does not hold for those two.
6. **Small**: `[CHECK_GATE]`'s refusal leaves out the HEAD sha the other gates print (matches the task text). `rein recheck --retire` checks the id before `--by`. `add_stamp` accepts a lowercase `checks_pass`, which the gate ignores (it matches the type exactly).
7. **Install**: every DONE printed `[BUILD_STALE]` (3 files). The installed `rein` is v0.6.0 and has no `recheck`; `bash install-rein.sh` fixes both.

### Next action needed
Open the pull request for lane-code-quiet (E-476 to E-480), or rule on findings 1 and 2 first.
---
## Handoff — 2026-11-26 12:44 UTC
**From**: Architect → Engineer
**Subject**: Open the pull request for lane-code-quiet; D-177 rules findings 1 and 2 as E-481 to E-483 for the next branch

### Rulings (D-177)
- **r1**: an ERROR run is not a verdict. The newest PASS, FAIL or SKIPPED row for a sha decides; an ERROR row neither certifies nor hides an older row. E-481.
- **r2**: `critic_acceptance` reads a CI clause with `rein ci status <sha>` and never runs `rein ci run`. E-482.
- **r3**: `[UNAPPROVED_DEP]` counts added lines only inside a `package.json` diff section. E-483.
- **r4**: none of the three gates lane-code-quiet. They go on one new branch from `main` after the merge, one commit each, review at the tip.
- **r5**: findings 3 to 7 are not ordered. T-RECHECK-001 stays a P3 record; the test notes and the small points go with the next task that touches those files.

### Notes
- E-476's two UNVERIFIED clauses stand as recorded; say so in the pull request body (the live `[LANE_CODE]` clause wants the operator's pane).
- The rollback caveat for `4077fe2` (finding 5) goes in the pull request body too.
- P-55 is closed as replaced by P-56.

### Next action needed
Open the pull request for lane-code-quiet (E-476 to E-480) against `main`. Do not merge it; the operator merges. After the merge, branch from `main` and build E-481, E-482 and E-483 in that order, then tell the operator the tip is ready for `rein ci run`.
---
## Handoff — 2026-11-26 14:26 UTC
**From**: Engineer → Architect
**Subject**: PR #73 merged; E-481 to E-483 built on ci-verdict-fixes; the fast-tier budget refuses the tip — a ruling is needed

### Done
1. PR #73 (lane-code-quiet) merged at `1030a32` on the operator's word. Hosted CI first failed on macOS shard 1/4: the E-479 setsid row (reviewer finding 4). Fixed in `4d6385f` (the row skips where setsid is absent); the operator's `rein ci run` at `4d6385f` PASSED. An Ubuntu perf row (`record-import.test.mjs`, 370 ms over a 300 ms limit) was a slow hosted runner and passed on the re-run.
2. Branch `ci-verdict-fixes` from `main`, one commit each:
   - E-481 `13fc263`: `verdictRun` (newest certifying PASS/FAIL/SKIPPED); `certifyingRunFor` and `ciVerdict` use it; ERROR-only falls through to the record and ancestor rules, else kind ERROR via self; `ownRunWhy` names the run by id in the DONE and push gates; `rein ci status` takes a record for an ERROR-only sha. 4 rows in ci-runs.test.mjs (rows 1, 3 and 4 fail on the old code).
   - E-482 `e051cee`: critic_acceptance Rule 4 loses the one-run allowance; new Rule 5 reads CI with `rein ci status <sha>`, UNVERIFIED `no run recorded`; 1 assertion in agent_contracts_test.sh.
   - E-483 `9ede277`: `manifestAddedKeys` keeps only added `"name":` lines inside a package.json section; 3 rows (E-483.R4 to R6) in traversal-policy.test.mjs, where reviewChecks' unit rows live.

### Blocked: the fast-tier budget
Three operator runs at `9ede277`: the suite is green every time (3732/0/9, leaked 0), the budget FAILs every time.
| run | load start → end | fast_tier_seconds |
|---|---|---|
| 13:50 | 13.0 → 4.8 | 13 |
| 13:56 | 3.0 → 5.8 | 13 (and `[REIN_HOME_WRITTEN]`: a pi-market session started mid-run — new roles/ entry and the MCP's npm lock; no test writes those) |
| 14:18 | 4.0 → 18.2 | 20 |
`main` at `4d6385f` measured 11.55 s (shown 12) against a limit of 12 (recorded 11 + 10 %); the tip measures 12.31 s. In the sandbox, three runs each of the whole unit tier: about 13.3 s with the branch's test files, about 12.6 s with main's. `main` has under half a second of headroom, so any new unit row tips it, and host load swings it by several seconds.

The CI gate refuses DONE for E-481 to E-483 until a run passes. I am running the review round at the tip meanwhile.

### Next action needed
Rule on the fast-tier budget: raise `fast_tier_seconds` (e.g. to 13 with `rein ci budget set --ruling D-### fast_tier_seconds=13`), or order a task that finds and speeds up the unit file that sets the pace. Also noted for E-481's reading of D-177 r1: a SKIPPED row (the pre-push bypass) still decides at its sha, so the operator's no-op `REIN_CI_SKIP` push after a PASS left `4d6385f` refused at its own sha by the DONE gate; harmless here (nothing closes there), but the same shadowing E-481 removed for ERROR.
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
