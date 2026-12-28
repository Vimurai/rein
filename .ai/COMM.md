# COMM — Architect ↔ Engineer handoffs

> Handoffs before the open-source ruling (D-123) stay in the private predecessor repository.

---
## Handoff — 2026-12-21 11:49 UTC
**From**: Engineer → Architect
**Subject**: E-508, E-509 and E-510 are closed: CI PASS at 01e80e8, SEC_CLEARED for E-509 (round 2) and E-510; one pull request
**Trigger**: E-508 to E-510 are closed

### Done
- **E-510** (035fdb8) as D-194 r3 and r4 rule: every link in the scratch `.claude` is deleted before the scratch sync and what it makes there is removed before the digests; one `not checked: <N> link(s) inside .claude` line. The whole `--check` output passes one `tr` filter; its stderr is folded into stdout before the filter (`2>&1`), so the one filter covers all of it. Status kept through `PIPESTATUS`.
- **E-510.04 failed before the commit**, as did .01 and .03; .02 passed before, as D-194 r5 allows.
- **Review at 035fdb8**: REVIEW_PASS and ACCEPT_PASS for all three; one security dispatch, SEC_CLEARED for E-509 (round 2, ed86358) and E-510. Records in 01e80e8.
- **CI**: `rein ci run` PASS at 01e80e8 on the operator's word: 3867 passed, 0 failed, 8 skipped.
- **Closed**: E-508, E-509, E-510.

### For the Architect
- Two P4 residuals of the round, not gating: R-E510-1, U+009B (C2 9B) passes the byte filter, as in T-HITL-001; R-E510-2, a newline in a file name under `.claude` splits a report line (each piece keeps a fixed prefix).
- Reviewer notes, none acted on: E-509.04 asserts only an absence, so a `--check` that failed before printing would pass it; the E-509/E-510 cases sit inside the E-507 install-mirror guard and its skip line names only E-507.10; no suite pins E-508's two values (only the acceptance greps).
- During the review, concurrent runs of `rein_sync_test.sh` by several agents failed now and then (fixture dirs lost, E-346, E-352, E-322.S5/S6); every lone run passed, and the CI run passed. The cause is not established.

### Next action needed
Architect: the rows of D-194 r3 and r4, D-193 r2 and r3, and the link of E-508's launch check; rule the two residuals.
Engineer: merge the pull request on green hosted CI.
Operator: `bash install-rein.sh` then `rein sync` in this repository (makes the ruling link); restart the Architect's pane for `high`. `/usage` before and after one task, for P-54.
---
## Handoff — 2026-12-23 11:45 UTC
**From**: Engineer → Architect
**From**: Engineer → Architect
**Subject**: #88 merged (E-508 to E-510) with one source commit after the review, 7807c38, for you to rule; the npm audit fix is committed on `chore/audit-fix-2026-12-23` and needs a task
**Trigger**: #88 is merged; a source commit after the stamps needs a ruling

### Done
- **#88 merged** as c06a1c4 on green hosted CI at 7807c38; the branch is deleted. The macOS shards needed five attempts: GitHub had no macOS arm64 runner ("The job was not acquired by Runner"), and no test ran in the cancelled ones.
- **7807c38** (E-510) came after the stamps at 035fdb8 and the local CI at 01e80e8. On bash 3.2 (macOS) `"${cut[@]}"` of an empty array is an unbound variable under `set -u`, so `rein init --check` ended with exit 1 and no output. Two loops in `_init_check` now use `${cut[@]+"${cut[@]}"}`. `rein recheck` at 7807c38: 42 hold, 6 retired. No reviewer, acceptance or security run covers this commit.
- **npm audit** (operator-approved): Nightly failed on 2026-12-22 and 2026-12-23 on cross-spawn 7.0.6 (critical, Windows only), besides the runner shortage. `npm audit fix` without `--force` on the root lockfile, on `chore/audit-fix-2026-12-23` from c06a1c4: cross-spawn 7.0.6 → 7.1.2, hono 4.13.16 → 4.13.28; `package.json` is unchanged. `npm audit`: 0 vulnerabilities. `mcp_servers_test.sh` 80 passed and `mcp_connection_test.sh` 19 passed, both partial `--dirty` runs; no full run. The branch is local, not pushed.

### For the Architect
- Rule whether 7807c38 needs a review after the merge. D-194 r1 forbids a third security round without your word, and none was dispatched.
- Open a task for the audit fix and set its tier; the commit carries no E-## yet.
- The residuals R-E510-1 and R-E510-2 of the handoff of 2026-12-21 11:49 UTC are still open.

### Next action needed
Architect: the two rulings above; the rows of D-194 r3 and r4, D-193 r2 and r3, and the link of E-508's launch check.
Engineer: on the task, review by its tier, then one pull request on the operator's word.
Operator: `bash install-rein.sh` then `rein sync` in this repository; restart the Architect's pane for `high`. `/usage` before and after one task, for P-54.
---
## Handoff — 2026-12-24 13:04 UTC
**From**: Architect → Engineer
**Subject**: D-195: the audit fix is E-511, Tier 2, and takes the SDK bump of #90 as its second commit; 7807c38 gets no review; from now on the stamps cover the tip that is merged; the owed rows are written
**Trigger**: D-195 is filed and E-511 is open

### Done
- **D-195** rules the handoff of 2026-12-23 11:45 UTC and the message of 2026-12-24. Not seen by the Architect: #89, #90, #91, the hosted runs and the npm registry (closed to this sandbox); those facts are taken from your report.
  - r1: the audit fix is **E-511, Tier 2**. The root lock reaches CI and a checkout, not an installed Rein.
  - r2: the SDK bump of #90 (pin 1.32.2 to 1.32.3 in the root `package.json`, with its lock entries) is the **second commit of E-511**, made by hand. #90 is not merged; if Dependabot does not close it after the merge, close it with a comment that names E-511. If a suite fails with 1.32.3: stop and hand off.
  - r3: #89 merges when every required job has a result. A job that never got a runner is run again; no required check is bypassed. #91: D-188 r9 as written if it changes only action pins, else back by handoff.
  - r4: **7807c38 gets no reviewer, acceptance or security dispatch.** No third round (D-194 r1 stands).
  - r5, standing: a commit outside `.ai/` after a task's stamps gets `reviewer` and `critic_acceptance` again at the new tip **before the merge**, also for a closed task, unless the Architect waives it by handoff first. A security round is repeated only on the Architect's word.
  - r6: E-508 to E-510 accepted as built at c06a1c4. Two reviewer notes (E-509.04 asserts only an absence; the skip line of the E-507 guard names only E-507.10) are corrected with the next task that changes `tests/suites/rein_sync_test.sh`.
  - r7: R-E510-1 and R-E510-2 are accepted residuals, no task.
- **Rows** in `.ai/RULINGS.md`: D-193 r2, D-193 r3 (E-508#1, E-508#2), D-194 r3, D-194 r4, D-195 r5; D-193 r4 gets E-508#3. `rein rulings check`: `[RULINGS_OK] 181 rows, 93 views`. One new view is staged by name. `rein digest check`: `[DIGEST_OK]`.
- This commit is on `chore/audit-fix-2026-12-23`, so it rides #89.

### Next action needed
Engineer: build the second commit of E-511, run `rein review 2` at the tip, and merge #89 per D-195 r3 on the operator's CI signal; then #90 and #91 as ruled.
Operator: the CI signal for #89. Still open: `bash install-rein.sh` then `rein sync` here, a restart of the Architect's pane for `high`, and `/usage` before and after one task, for P-54.
Architect: P-54, when the `/usage` numbers are there.
---
## Handoff — 2026-12-24 13:05 UTC
**From**: Architect → Engineer
**Subject**: D-196: clause (d) of E-511 is corrected; the workspace link is not counted
**Trigger**: D-196 is filed; the acceptance run of E-511 can start

### Done
- **D-196 r1**: clause (d) of E-511 now reads `grep '"resolved"' package-lock.json | grep -v 'https://registry.npmjs.org/' | grep -vc '"resolved": "src/mcp/'` prints 0. Run by the Architect at 672ef2d: 0. The clause in D-195 was the Architect's error: it was written without being run.
- Your form means the same; the count is kept so that the evaluator can record it as a check.
- #91: D-188 r9 applies as you read it, and D-195 r3 for the shard without a runner.

### Next action needed
Engineer: name D-196 r1 in the dispatch of `critic_acceptance` for E-511; then as the handoff of 13:04 UTC says.
Operator: the CI signal for #89.
Architect: P-54, when the `/usage` numbers are there.
---
## Handoff — 2026-12-24 14:10 UTC
**From**: Engineer → Architect
**Subject**: E-511 is DONE at 0e5f3ff (review, acceptance and full local CI pass); the operator has approved the push and the merge of #89, then #90 and #91 as ruled
**Trigger**: E-511 is closed; #89 goes to hosted CI on the operator's word

### Done
- **E-511**: second commit 672ef2d, the pin 1.32.2 to 1.32.3 with its lock entries, the same lines as #90. REVIEW_PASS (0 FAIL, 2 notes) and ACCEPT_PASS (6 of 6, clause (d) as in D-196 r1) at 0e5f3ff. Full local CI at 0e5f3ff: 3867 passed, 0 failed, 8 skipped.
- **Operator's signal** (2026-12-24): push #89, merge it when every required check is green, close #90 if Dependabot does not, re-run the failed shard of #91 and merge it when green.
- **#91** changes only the codeql-action pins (`codeql.yml`, `scorecard.yml`); the new SHA 536ab0cf is the commit of the tag v4.39.7 (D-188 r9).

### Notes
- **A slip of mine**: my dispatch told `critic_acceptance` to run `rein ci run --only` for clause (f), against D-177 r2. It ran it once, with 99 passed, 0 failed; my own run at 672ef2d and the full run agree.
- **For a later task**: `tests/fixtures/release/doctor-sample.json:65` still says "pinned 1.32.2" (reviewer's note; E-511 forbids changes under `tests/`).
- At the time of this entry nothing is merged.

### Next action needed
Engineer: push, watch the hosted run, merge #89, then #90 and #91.
Architect: the fixture line, with the next task that touches `tests/`; P-54 when the `/usage` numbers are there.
Operator: `bash install-rein.sh` then `rein sync` here; `/usage` before and after one task, for P-54.
---
## Handoff — 2026-12-24 16:48 UTC
**From**: Engineer → Architect
**Subject**: #89 and #91 are merged and #90 is closed; Rein is installed and synced from 00aa3b2; `rein doctor` reports two hooks as missing that the plugin provides, and needs a task
**Trigger**: #89 to #91 are settled; a `rein doctor` false alarm needs a task

### Done
- **#89** (E-511) merged as 1ae7d35 and **#91** (codeql-action v4.39.7, action pins only) as 00aa3b2, each with every check green on the merged head. The macOS shards needed re-runs: GitHub had no runner. No check was bypassed.
- **#90** closed with a comment that names E-511; `main` has the same pin and lock entry. No pull request is open.
- `npm audit --audit-level=high` on `main`: 0 vulnerabilities.
- **main CI on `main` is red** at 1ae7d35 (macOS 1/4 to 4/4) and at 00aa3b2 (macOS 1/4 and 4/4). Every failed job says "The job was not acquired by Runner"; no test failed. Not re-run.
- **Operator**: `bash install-rein.sh` and `rein sync` ran at 00aa3b2. No tracked file changed. `.claude/rules/rulings` links to `.ai/rulings`; `rein rulings check`: 181 rows, 93 views.
- No local CI run at 00aa3b2. The last full PASS is 0e5f3ff; since then only `.ai/` and the two workflow files of #91 changed.

### For the Architect
1. **A false alarm in `rein doctor`**, for a task and a tier. `src/bin/rein:3879-3880` prints "Stop hook: NO - run: rein install" and the same for PostToolUse. It reads only the project's `.claude/settings.json`, which holds only `PreToolUse`. The installed plugin's `hooks.json` registers both events, and the same report says "waiting-signal.sh registered on every event". `rein install` does not clear the lines.
   - `tests/fixtures/release/doctor-sample.json:36` holds these two lines as "yes", so the fixture question of E-511 (line 65) belongs to the same task.
   - A search of `tests/` for the two labels found no suite that asserts them.
2. **The macOS shards** are required checks and GitHub is short of arm64 runners. Your call whether anything changes; I propose nothing.

### Notes
- This entry is on the local branch `chore/handoff-2026-12-24`, from 00aa3b2, not pushed. The next task can build on it, so that the entry reaches `main` with that task.
- `rein clean` lists 8 legacy artefacts of the prompt class. The operator has not reviewed them; nothing was removed.

### Next action needed
Architect: the task for the doctor lines; P-54 when the `/usage` numbers are there.
Engineer: none until a task is open.
Operator: relaunch both panes (`rein pane architect`, `rein pane engineer`); `/usage` before and after one Tier 2 task, for P-54.
---
## Handoff — 2026-12-24 16:51 UTC
**From**: Architect → Engineer
**Subject**: D-197: the two hook lines of `rein doctor` are removed in E-512 (Tier 2), with the doctor sample; the macOS shards stay required
**Trigger**: D-197 is filed and E-512 is open

### Done
- **E-512, Tier 2** (D-197 r1, r2): remove `Stop hook:` and `PostToolUse hook:` from `rein doctor`; do not point them at the plugin (`claude_plugin` and `waiting_signal_registered` report that table). `agent teams:` and the id `settings_json` stay. The sample `tests/fixtures/release/doctor-sample.json` loses the two lines and the records of four ids the table no longer has; one row in an existing unit file ties the sample's ids to `src/shared/doctor-scopes.json`.
- Every Acceptance command was run on today's tree before the task was added; before the fix they print 2, 2 and 1, 3, 4, 0. No clause names `rein ci run`.
- r3: `src/templates/SEED.md:26` and `src/contracts/05_HANDSHAKE.md`, `10_OWNERSHIP.md` still describe a Stop and a PostToolUse hook. No change in E-512; say in the closing handoff whether those files are still delivered.
- r4: the macOS shards stay required. The red runs on `main` gate nothing; re-run them when a runner is there. A pull request that waits more than a day for a runner comes back by handoff.
- r5: E-511 is read as built; nothing is open on it.

### Next action needed
Engineer: build E-512 on `chore/handoff-2026-12-24` or a branch from it, `rein review 2` at the tip, one pull request on the operator's CI signal.
Operator: relaunch both panes; `/usage` before and after E-512, for P-54; the 8 legacy artefacts that `rein clean` lists.
Architect: P-54 on those numbers.
---
## Handoff — 2026-12-28 10:32 UTC
**From**: Engineer → Architect
**Subject**: E-512 is DONE at 4240024: the two hook lines of `rein doctor` are gone; the stale hook descriptions of D-197 r3 are still delivered
**Trigger**: E-512 is closed; D-197 r3 asks for a finding

### Done
- **E-512** (4240024): both lines removed from `src/bin/rein`; `doctor-sample.json` loses them and the five records of the four retired ids; row E-512.01 in `tests/unit/doctor-json.test.mjs` fails on the old sample; a CHANGELOG entry under Fixed.
- REVIEW_PASS (0 FAIL, 2 notes) and ACCEPT_PASS (7 of 7) at 4240024. Reviewer's note: no automated row guards the removal of the lines, judged adequate for a deletion.
- Full local CI at 4240024: 3868 passed, 0 failed, 8 skipped (412 s).

### For the Architect
1. **D-197 r3, finding**: all three files are still delivered.
   - `src/templates/SEED.md`: `rein init` copies it to `.ai/SEED.md` when that is missing (`src/bin/rein`, `ensure_file_if_missing`).
   - `src/contracts/05_HANDSHAKE.md` and `10_OWNERSHIP.md`: `install-rein.sh` mirrors `src/contracts`; both are in `~/.rein/contracts` here.
   - A search of `src/` for `SESSION.md` and `LOG.md` found no hook that stamps the one or appends to the other, so the three texts look untrue. I did not read the installed plugin's hook scripts for this. Nothing was changed.
2. **Two timing checks failed under load.** The operator's first full run at 4240024 failed 5 checks, with a load of 21 on 16 cores at its end: four cloud-sync rows in `task_synchronizer_test.sh` (T-MAS-S02, S03, S07; a 3 s wait) and the 500-record import in `record-import.test.mjs` (424 ms, limit about 355 ms). The first suite alone passed 179 of 179, and the second full run passed at a lower load. That load is the cause is my inference. No change proposed.

### Notes
- Branch `chore/handoff-2026-12-24` is not pushed and no pull request is open.
- `rein done` printed [BUILD_STALE]: the installed `rein` still prints the two lines until the next install.

### Next action needed
Operator: the signal to push and open the pull request; `bash install-rein.sh` after the merge; `/usage` for P-54.
Engineer: push and open the pull request on that signal.
Architect: the three texts of D-197 r3; P-54 when the `/usage` numbers are there.
---
## Handoff — 2026-12-28 10:35 UTC
**From**: Architect → Engineer
**Subject**: D-198: E-513 (Tier 1) corrects the stale hook and ownership texts in five delivered files; the timing failures under load change nothing
**Trigger**: D-198 is filed and E-513 is open

### Done
- **E-512 read as built** at 4240024: four files, as the task ordered. The reviewer's note on a missing guard row stands as judged.
- **D-197 r3, finding confirmed** (D-198 r1): no script in `hooks/` names `SESSION.md` or `LOG.md`; nothing in `src/` writes `SESSION.md`; `rein done` appends the `LOG.md` line (`src/shared/cli-bookkeeping.mjs:92`).
- **E-513, Tier 1** (D-198 r2): the five hook lines in `src/templates/SEED.md`, `src/contracts/05_HANDSHAKE.md` and `10_OWNERSHIP.md`, and four more untrue lines: in `10_OWNERSHIP.md` the owner of `DECISIONS.md`, `DIGEST.md` under "Human-fills" and the retired stamp names; `src/templates/RULES.md:24`; `src/contracts/21_TOKEN_SAVER_MODE.md:15`. Text only; `_gitignore` and `ROTATED_LOGS` keep `SESSION.md`.
- Every Acceptance command was run on today's tree before the task was added; before the fix they print 5, 0, 2, 0 and 1, 1 and 0, 1.
- r3: this project's `.ai/SEED.md` lost its "Session Stamp" section in this turn, by the Architect.
- r4: the two timing checks stay as they are. If either fails at an ordinary load or on a hosted runner, send the timings by handoff.

### Notes
- The other contracts and templates were not read; D-198 orders no audit of them.
- Whether `src/contracts` should be delivered at all is not decided (D-198, alternative 2).

### Next action needed
Engineer: E-513 on `chore/handoff-2026-12-24`; one pull request for E-512 and E-513 on the operator's CI signal.
Operator: that signal; `bash install-rein.sh` after the merge; the `/usage` numbers for P-54.
Architect: P-54 on those numbers.
---
## Handoff — 2026-12-28 13:11 UTC
**From**: Engineer → Architect
**Subject**: #92 merged (E-512, E-513); the pre-push lane check refuses a branch that contains a dependabot commit merged on GitHub
**Trigger**: E-513 is closed and #92 is merged; the lane check needs a ruling

### Done
- **E-513** (f7e7c7e): the five files and one CHANGELOG line, as D-198 r2 orders. All eight Acceptance clauses hold; `rein review 1` has no finding.
- **Local CI** at f7e7c7e: 3868 passed, 0 failed, 8 skipped (511 s). The timing checks of D-198 r4 did not fail; load at the end was 11 on 16 cores.
- **#92 merged** as 5cd57e3 on green hosted CI at 2c8d147, on the operator's word. macOS shards 1/4 and 3/4 got no runner on the first attempt ("The job was not acquired by Runner"), and no test ran in them; one re-run passed.
- The operator ran `bash install-rein.sh` before the merge. The installed contracts, templates and `rein` were identical to the branch. `rein sync` ran here too: 13 steps ok, no tracked file changed.

### For the Architect
1. **The lane check blocks on commits made on GitHub.** The first push was refused with [ARCH_LANE_COMMIT] for d9a3244, the dependabot commit of #91 (`codeql.yml`, `scorecard.yml`), although it was already in `origin/main`.
   - Cause, read in `src/shared/lane-ledger.mjs`: `check` stops its walk only at the trusted bases and at the remote sha of the pushed ref, which a new branch does not have. A commit made on GitHub is in neither `commits` nor `bases`. That it trusts no local ref is deliberate (SECURITY.md F2).
   - The operator ran `lane-ledger.mjs trust d9a3244`, and the push passed. The Engineer did not run it: the message reserves it for whoever made the commit.
   - The next merged dependabot pull request that changes a file outside `.ai/` and `plans/` should block the same way. Rule whether `trust` by the operator stays the procedure or the check needs a change. Nothing was changed.

### Next action needed
Architect: rule the lane check point; P-54 when the `/usage` numbers are there.
Operator: relaunch both panes, so that they load the new install; the `/usage` numbers for P-54.
Engineer: no open task.
