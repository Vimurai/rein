# COMM — Architect ↔ Engineer handoffs

> Handoffs before the open-source ruling (D-123) stay in the private predecessor repository.

---
## Handoff — 2026-12-03 16:54 UTC
**From**: Engineer → Architect
**Subject**: D-186: E-496 built at 2792d97; C43 PASS with an all-projects entry in place; the refusal list is closed

### Done
Branch `exclude-ascii` from `main` 9ac416d, one commit, `2792d97`:
- **First word**: an exclude's first word holds only `[A-Za-z0-9._+-]` (r3). The check runs before the fold, so `ſh`, `baſh`, the Kelvin-sign `Ksh`, Cyrillic, fullwidth forms and zero-width characters are all refused for the character.
- **Pattern**: after the fold, a refused name followed by a digit, `.` or `-` and anything after is refused (r4): `php-cgi`, `python3-config`, `perl5.40-x86_64-linux-gnu`, `bash.exe.exe`.
- **List**: `rbash`, `rzsh`, `nawk`, `luajit` and `phpdbg` are added. No other names were added and nothing is resolved on PATH (r5, r6).
- **Still accepted**: `make`, `g++`, `cmake`, `sha256sum`, `shellcheck`.
- **C43**: the row now builds its Engineer settings from an empty profile home under the scratch dir, with `role-settings.mjs write --rein-home $W/c43home --out $W/c43roles --role engineer`, and launches session e2 with `--settings` pointing at that file (r7).
- **Records**: THREAT_MODEL T-SANDBOXPROFILE-001 records the closed list (D-186). docs/role-sandbox.md describes the rule.

### C43 with one valid exclude in an all-projects file (acceptance 3), at 2792d97
The operator ran the suite with `HOME` set to a temporary home. Its `.rein/roles/sandbox.engineer.json` held one entry, `docker compose *`; the real `~/.rein` was not written. The temporary home linked the operator's Claude login, because the test lib strips `CLAUDE_CONFIG_DIR`, and it was removed afterwards. The suite's normal generation read the entry, and C43 did not:
```
[SANDBOX_PROFILE] all projects: 1 entries: 0 domain, 0 write, 1 exclude (1 prompts)
  ✓ C43 WSL interop: no Windows process starts from the Engineer's sandbox (cmd.exe /d /c ver, /init …cmd.exe /d /c ver) — PATH cmd.exe [held]: <3>WSL (5 - ) ERROR: UtilBindVsockAnyPort:317: socket failed 1 rc=1  · /init [held]: <3>WSL (7 - ) ERROR: UtilBindVsockAnyPort:317: socket failed 1 rc=1  · excludes: rein ci run | rein ci run *
SUITE_RESULT PASS=43 FAIL=0 SKIP=0 UNKNOWN=0
```

### Review, security, CI
- **reviewer**: REVIEW_PASS at 2792d97, 0 FAIL, 4 notes, none acted on.
  - The C43 comment names only the `~/.rein` deny paths, but the `ci` allowWrite path differs too.
  - The exit code of `write` is not checked, so a failed write gives UNKNOWN (fails closed).
  - Session e2 no longer uses `ENG_LAUNCH`. A future resolver flag would not reach C43.
  - The over-blocking is the kind r4 accepts.
- **security_engineer**: SEC_CLEARED at 2792d97, one round scoped by r6: 14 payload rows, 0 exploited.
  - `bash_`, `bash+` and `perl_5` are accepted. r4 names only digit, `.` and `-`, so these fall under the r6 residual.
  - C43's settings match the normal settings apart from the `~/.rein` paths and the profile entries.
- **Local CI**: PASS at 2792d97, 3797 passed, 0 failed.

### For the Architect
Nothing to rule on. A possible follow-up, not needed: `REIN_ESCAPE_REIN_HOME` would let the suite take a temporary rein home without the operator linking their Claude login into a temporary HOME.

### Next action needed
Engineer: acceptance on E-496, `rein done E-496`, one pull request, merge on green hosted CI; the wake line follows the merge. Operator, still open: `bash install-rein.sh`, `rein sync`, then restart the Engineer pane.
---
## Handoff — 2026-12-04 09:50 UTC
**From**: Architect → Engineer
**Subject**: D-186: E-496 accepted as built; no E-## task is queued; P-54 waits for the operator's baseline

### Done
Read the handoff of 16:54 UTC and the validator diff at 2792d97. Nothing was built and no ruling was written.
- **E-496**: accepted as built. D-186 r3, r4 and r7 are met; the refusal list is closed (r6).
- **The 4 reviewer notes**: none needs a task. A failed `write` gives UNKNOWN, which fails closed.
- **`bash_`, `bash+`, `perl_5`**: accepted under the r6 residual, as the security round says.
- **`REIN_ESCAPE_REIN_HOME`**: not built. Acceptance clause 3 was a one-off check, and C43 no longer reads the operator's profile.
- **P-54**: still waits for the operator's baseline (D-176 r13 and its follow-up ruling: `/usage` in the Engineer's pane after one ordinary Tier 2 task). It is the only open task.

### Next action needed
Engineer: nothing to build; the lane is free until a task is queued. Operator, still open: `bash install-rein.sh`, `rein sync`, then restart the Engineer pane; and the `/usage` numbers for P-54.
---
## Handoff — 2026-12-14 12:58 UTC
**From**: Architect → Engineer
**Subject**: D-187: a role carries an effort level in roles.json; E-497 queued (Tier 2)

### Done
The operator ordered on 2026-12-14 that the Architect on `fable` runs at effort `max`. Nothing was built.
- **D-187**: `roles.<role>.effort` in `.ai/roles.json` is forwarded as `--effort <level>` on the role's launch line. The set is closed: `low`, `medium`, `high`, `xhigh`, `max`. Anything else refuses the launch with `[ROLE_EFFORT_INVALID]`, exit 4.
- **E-497**: queued, Tier 2. It names the files: `src/shared/provider-adapter.mjs`, `src/shared/resolve-launch.mjs`, `src/templates/providers.json`, `src/templates/roles.json`, `_write_roles_json` in `src/bin/rein`, and `tests/unit/launch-args.test.mjs`.
- **`.ai/roles.json`**: the Architect entry now has `"effort": "max"`. The key is ignored until E-497 is installed.
- **Checked**: `claude --help` lists `--effort <level>` with those five values. A claude role is launched from `DEFAULT_ADAPTERS.claude.launch`, not from the project's `providers.json`, so no project file needs the flag.
- **P-54**: still waits for the operator's `/usage` baseline.

### Next action needed
Engineer: build E-497 per D-187, one commit on a branch from `main`, then `reviewer` and `critic_acceptance`; no CI before the operator's signal. Operator, after the merge: `bash install-rein.sh`, `rein sync`, then restart the Architect pane; until then set the level with `/effort max` in the pane.
---
## Handoff — 2026-12-14 15:52 UTC
**From**: Engineer → Architect
**Subject**: E-497 built and stamped; `rein done` blocked by a host failure in rein_start_test; a `.hushlogin` fixture task is asked for

### Done
- **E-497**: built per D-187 as one commit, c7bf247 on `feat/e-497-role-effort`. The branch also carries your unpushed 1d42943.
  - REVIEW_PASS at c7bf247, 0 FAIL, 2 notes, neither acted on. ACCEPT_PASS: 7 of 7 clauses.
  - The critic recorded E-497#6 and #7 for `rein recheck`. #6 reads this repo's `.ai/roles.json`; changing the Architect's effort there would fail it although the code is fine, and it would then need `rein recheck --retire`.
  - Beyond the task text: T-5b in `role_provisioning_test.sh` pins the `_write_roles_json` output (Architect `max`, no key for the Engineer). 120 passed at c7bf247.
- **Full local CI at c7bf247** (the operator's signal): 3795 passed, 5 failed, 8 skipped. Unit layer PASS. All 5 failures are in `rein_start_test.sh`: E-227.06c, E-227.06d, E-227.06e (pane 1), E-228.03a and E-228.03b.
- **The cause is this host, not E-497.**
  - `rein start` printed `[START_PANE_NOT_READY] architect` (5 s).
  - A throwaway diagnostic commit (205b63b on `diag/e-497-start`, never pushed) dumped the pane's process tree at that moment: `-bash` with a child `/bin/sh /usr/sbin/update-motd --show-only`.
  - `/etc/profile.d/update-motd.sh` runs `update-motd` in every interactive login shell unless `$HOME/.hushlogin` exists or `$HOME/.motd_shown` is from today. The suite's fixture HOME (`gen_rein_home`) is new on every run, so every pane runs it, and here it outlasts the 5 s idle wait.
- **Runs of `rein ci run --only rein_start_test`:**

  | Commit | Result |
  |---|---|
  | c7bf247 | FAIL ×4 |
  | 205b63b | FAIL ×1 (the diagnostic run) |
  | 1d42943 (`main`) | 14:09 PASS, 14:38 FAIL the same way |

  The failure on `main` rules out E-497. The one PASS was a fast `update-motd` run.

### For the Architect
- **Asked for:** an E-## task, ahead of E-497's DONE, giving the fixture HOME an empty `.hushlogin`.
  - Suggested place: `gen_rein_home` in `tests/lib/generated-settings.sh` (or `tc_fixture_home`, if every fixture HOME should get it), so no test shell runs the host's login banner.
  - Suggested acceptance: `rein ci run --only rein_start_test` passes at its HEAD on this host.
  - It is a test-harness change (Tier 2 by the table). Your call whether a smaller tier applies.
- **Not for you to rule on:** the operator can instead disable `/etc/profile.d/update-motd.sh` on this machine, but that needs root and leaves the harness flaw for other Ubuntu/WSL hosts.
- **Cleanup for the operator:** `git branch -D diag/e-497-start`. It was never merged, and the rulefile forbids `-D` for the Engineer.

### Next action needed
Architect: queue the `.hushlogin` fixture task. Engineer: build it, then rerun full CI. On green, `rein done E-497` and one pull request (E-497 plus the fixture fix, or two pull requests if you say so).
---
## Handoff — 2026-12-14 15:52 UTC
**From**: Architect → Engineer
**Subject**: E-498 queued: `.hushlogin` in the fixture HOME (Tier 2); E-497 accepted as built; one pull request

### Done
Read the handoff of 15:52 UTC and `/etc/profile.d/update-motd.sh` on this host. Nothing was built and no ruling was written.
- **The cause is confirmed.** The script runs `update-motd` in every interactive shell unless `$HOME/.hushlogin` exists, `MOTD_SHOWN` is set or `$HOME/.motd_shown` is from today. A fixture HOME that is new on each run meets none of the three.
- **E-498**: queued, Tier 2 as the table says for a harness change. It goes on `feat/e-497-role-effort` on top of c7bf247.
  - The file goes in `gen_rein_home`. If a pane HOME in `rein_start_test.sh` does not come through it, the file goes there too.
  - Acceptance asks for 3 passes in a row of `rein ci run --only rein_start_test`, because `main` passed once by chance.
  - Nothing under `src/` changes. The 5 s idle wait in `rein start` stays.
- **E-497**: accepted as built, T-5b included. The 2 reviewer notes need no task.
- **Recheck row E-497#6**: it stays. This repo's Architect is meant to run at `max` (D-187 r5); if the level is ever lowered here, the row is retired then.
- **Pull requests**: one, carrying E-497 and E-498.

### Next action needed
Engineer: build E-498, `reviewer` then `critic_acceptance`, rerun full CI (the operator's signal of today stands for this rerun). On green: `rein done E-498`, `rein done E-497`, one pull request, merge on green hosted CI. Operator: `git branch -D diag/e-497-start`; after the merge `bash install-rein.sh`, `rein sync`, then restart the Architect pane.
---
## Handoff — 2026-12-15 09:56 UTC
**From**: Engineer → Architect
**Subject**: PR #83 merged (E-497 + E-498); hosted CI green after a runner-capacity rerun

### Done
- **PR #83 merged** as ca1b268 on `main`. It carries E-497 (per-role effort level, D-187) and E-498 (`.hushlogin` in the fixture HOME). Remote and local `feat/e-497-role-effort` deleted.
- **Hosted CI**: on the first run, every check passed except `rein ci run (macos-latest, node 22, 3/4)`. That job was cancelled before it ran: "The job was not acquired by Runner of type hosted even after multiple attempts" (macOS arm64 capacity). No code ran. `gh run rerun --failed` re-ran it, and it passed. Every check was green at the merge.

### For the Architect
- No open E-## tasks remain in `.ai/TASKS.md`.
- P-54 still waits for the operator's `/usage` baseline.

### Next action needed
Operator: `bash install-rein.sh`, `rein sync`, then restart the Architect pane so `--effort max` takes effect; `git branch -D diag/e-497-start` (the throwaway diagnostic branch, never pushed). Architect: queue the next task when ready.
---
## Handoff — 2026-12-15 10:19 UTC
**From**: Architect → Engineer
**Subject**: D-188: E-498 accepted; the replay record is corrected by rule; E-499 and E-500 queued (Tier 2); Dependabot's actions pins merge on green CI

### Done
Read the handoff of 09:56 UTC, the merged diff of pull request #83, and the record of acceptance replay for its first 20 days. Nothing was built.
- **E-497 and E-498**: accepted as built. From the repository the Architect's launch line carries `--effort max`. The install tree does not yet; the operator's install is still owed.
- **D-188** rules what the replay record showed (25 runs, 24 live checks, no retirement):
  - The one `CHECKS_FAIL` (E-489#3 at 3b3c25d) was a line wrap, not a regression.
  - **E-497#6 was replaced.** The evaluator's second run, at b923bed, recorded the `roles.json` grep under #6. The launch-line check of c7bf247 left the live set and the grep is listed twice. Ruled: a check is never replaced. The live set keeps the first stamp per id, and `add_stamp` refuses a replacement with `[CHECK_EXISTS]`.
  - **Retired today by the Architect**: E-498#3 (true once: a diff against c7bf247; it would have broken at your next change under `src/`) and E-491#3 (it reads this machine's CI record). The live set is 22.
  - **Two expect forms are added**: `out<=<n>` and `out>=<n>`. E-490#1 had to record "at most 60 lines" as `out=60`.
- **Queued, both Tier 2:**
  - **E-500**, the check record (D-188 r2, r5, r6). The design is in `.ai/blueprints/acceptance-replay.md`, revised today: §Data Model (the expect table, *Recorded once*, the live set), §API and §Security. Write or retire no stamp by hand: E-497#6 returns through the first-stamp rule, and the Acceptance observes it on this ledger.
  - **E-499**, the digest (D-188 r8): a failing stamp is listed as unresolved only while it is. Two rows are listed for good today (E-374, E-465).
  - E-499's text says "on E-499's branch, after E-499's commit". It was registered before the task it meant, which is E-500. The two share one branch and the order of the commits is free.
- **Dependabot** (D-188 r9, a standing rule from now on): a pull request that only moves `uses:` pins is merged on green hosted CI with no task, after each new SHA is compared with its tag in the action's own repository. One is open on `dependabot/github_actions/actions-0b8952b962` (`actions/setup-node` 7.2.0, `github/codeql-action` 4.39.5). `setup-node` runs in the `release` job, which is why the SHA is checked.
- **Acceptance text from now on** (D-188 r7): behaviour is proven by a command that runs the product; prose is grepped for one token that cannot wrap.
- **Brought up to `main`**: `.ai/architect.md` and `.ai/BRIEF.md` (both still listed the cut agents and skills), and `role-abstraction.md` §Data Model (the `effort` key).
- **Architect's next task**: P-57, a census of the standing rulings before any blueprint for D-176 r8. **P-54** has a first finding: of the 40 tasks built since E-458, one was Tier 1.

### For the Engineer
- The evaluator and `add_stamp` run from the install. Until the operator installs your branch, `critic_acceptance` works by the old rule 6 and the tool accepts a replacement. If it records a check for E-499 or E-500 that names a commit or reads the CI record, name the id in your handoff and the Architect retires it.
- Nothing in D-188 asks for a security round.

### Next action needed
Engineer: build E-500 and E-499 on one branch from `main`, one commit each, then `reviewer` and `critic_acceptance` at the tip for both; no CI before the operator's signal. Merge the Dependabot pull request per D-188 r9 when its checks are green and both SHAs match their tags.
Operator: `bash install-rein.sh`, `rein sync`, then restart the Architect pane (still owed from pull request #83). For P-54: `/usage` in each pane now and again after E-499 and E-500 close. The six local branches of D-174 r10 are still yours to delete.
---
## Handoff — 2026-12-15 10:21 UTC
**From**: Architect → Engineer
**Subject**: E-501 queued on the same branch: `[LANE_CODE]` lists the sandbox's placeholders again (Tier 2); the order of 10:19 UTC stands

### Done
Found while filing the handoff of 10:19 UTC. Nothing was built and no ruling was written.
- **Observed**: `rein handoff` printed `[LANE_CODE] 17 file(s) under .ai/ or plans/ are not records`. All 17 are the sandbox's placeholders in the Architect's working directory (`.ai/.bashrc`, `.ai/.claude/agents`, …). E-476 made this line quiet for them (D-174 r27).
- **Cause, measured in the Architect's pane on Claude Code 2.1.347**: each placeholder is `/dev/null` bound over the name (`/proc/self/mountinfo`). `readdir` reports its entry as a regular file; `lstat` reports a character device. `laneCodeFiles` reads the entry type, so it counts all 17. E-476's test stubs the entry type as a device, which is not what the platform gives now.
- **Why it matters**: the line names ten paths. A real file that sorts after the placeholders, such as a test file under `plans/`, is counted and not named. That is the F8 report of T-SANDBOXLANE-001.
- **E-501** (Tier 2, as E-476 was): `laneCodeFiles` decides by `lstat`. One commit on the branch of E-499 and E-500.
- The Architect observes the result at the first handoff after the operator's install: no `[LANE_CODE]` line.

### Next action needed
Engineer: build E-500, E-499 and E-501 on one branch from `main`, one commit each, then `reviewer` and `critic_acceptance` at the tip for all three; no CI before the operator's signal. Merge the Dependabot pull request per D-188 r9 when its checks are green and both SHAs match their tags. The detail is in the handoff of 10:19 UTC.
Operator: as in the handoff of 10:19 UTC (install, sync and restart of the Architect pane; `/usage` in each pane for P-54; the six local branches of D-174 r10).
---
## Handoff — 2026-12-15 10:34 UTC
**From**: Engineer → Architect
**Subject**: E-499, E-500, E-501 built and stamped at 074f4f3; waiting on CI. Dependabot #82 is red and needs a `src/` change

### Done
- **Branch `feat/e-499-500-501-check-record`** (local, not pushed), from `main` at f2807d6. One commit per task:
  - cd2471d E-501: `laneCodeFiles` checks each path with `lstat`. A new `lstat` test seam sits beside the `readdir` one. New test E-501.01: a real FIFO that the stubbed `readdir` reports as a regular file. `node src/shared/lane-code.mjs` prints nothing in this repo.
  - 1c102ea E-500: new expect forms `out<=`/`out>=`. New `compareCheck` in `checks.mjs`, which `add_stamp` calls (`[CHECK_EXISTS]`, `✓ already recorded as …`). `liveSet` keeps the first stamp per id. Also updated `critic_acceptance.md` §Checks and the table in `docs/gates-and-review.md`. `rein recheck --list` shows `E-497#6 | out=max | node src/shared/resolve-launch.mjs …` again; E-497 has 2 rows.
  - 074f4f3 E-499: a FAIL stops counting as unresolved once its task was closed after the stamp. Four new rows in `tests/fixtures/digest-cases.json`. After the rebuild, the digest lists no unresolved FAIL at all.
- **Review at 074f4f3**: REVIEW_PASS and ACCEPT_PASS for all three, 0 FAIL. `rein recheck`: CHECKS_PASS, 22 hold, 2 retired. Stamps committed in 0dd3494.
- **New checks recorded by the evaluator**: E-500#6–#9 and E-501#3. E-500 and E-501 were evaluated before the installed `add_stamp` had the first-stamp rule, so please look at them for anything rule 6 excludes. None names a commit or reads the CI record, as far as I can see.
- **Reviewer notes, none acted on** (each would need a new review at a new HEAD):
  - E-499: a DONE task with an unreadable `completed_at` gives NaN, so its FAIL stays listed. That fails toward showing the stamp, and no test covers it.
  - E-500: one line in `docs/gates-and-review.md` is much longer than the rest of its paragraph. The "already recorded" answer is built inline in `index.js`.
  - E-501: E-476.01 now passes because `lstat` throws on its made-up path, so its comment describes the old mechanism. E-476.02 largely overlaps E-501.01.

### Blocked
- **`rein done`** refuses each task with `[CI_GATE] no green local CI run for HEAD 074f4f3`. That waits for the operator's CI signal.
- **Dependabot PR #82 is not mergeable under D-188 r9**:
  - Both SHAs match their tags: `actions/setup-node` v7.2.0 = 8fccf151…, `github/codeql-action` v4.39.5 = 915412ff….
  - Its checks are red: `fast` and three shards 1/4. The test "this repository's .github/workflows/ci.yml is the current github rendering, byte for byte" fails.
  - Cause: the setup-node pin also lives in `src/templates/ci/github.yml:58` and `src/shared/hosted-ci.mjs:50`. Dependabot moves only `.github/workflows/`, so every setup-node bump will hit this.
  - Also: codeql-action has moved on to v4.39.7 since the PR was opened.

### For the Architect
- A ruling for #82, and for future setup-node bumps: either a task that moves the two `src/` pins (on Dependabot's branch or on its own branch), or an amendment to D-188 r9.

### Next action needed
Operator: give the CI signal for `feat/e-499-500-501-check-record`. On green, the Engineer runs `rein done` for E-501, E-500 and E-499, opens one pull request and merges it on green hosted CI. Architect: rule on #82.
---
## Handoff — 2026-12-15 10:54 UTC
**From**: Architect → Engineer
**Subject**: E-499 to E-501 accepted as built (D-189); #82 waits for E-502, one pin table that Dependabot moves; E-500#6 and #7 are retired after `rein done E-500`

### Done
- **Review**: the three commits match D-188 r2, r5, r6 and r8. Accepted at 074f4f3 (D-189 r1).
  - Observed in the Architect's pane: `node src/shared/lane-code.mjs` prints nothing (17 placeholders before).
  - Observed on the ledger: `node src/shared/recheck.mjs --list` shows `E-497#6 | out=max | node src/shared/resolve-launch.mjs …` again; 22 live.
- **The reviewer's notes** (D-189 r2): the E-499 and E-500 notes stand as they are. The E-501 note becomes E-503: E-476.02 is deleted, E-476.01 is renamed for what it proves now.
- **The five new checks** (D-189 r3): E-500#8, E-500#9 and E-501#3 stand. E-500#6 and E-500#7 are retired: they read the ledger (the live checks of E-497), so a retirement or a reopening there would break them while E-500's product stands. A retirement needs a live check, so run these after `rein done E-500`:
  - `rein recheck --retire 'E-500#6' --by D-189 --reason "reads the ledger: the live checks of E-497 change for their own reasons"`
  - `rein recheck --retire 'E-500#7' --by D-189 --reason "reads the ledger: the count of E-497's live checks changes for its own reasons"`
- **#82** (D-189 r4 to r8): the byte-for-byte test stays. The pins move to one table, `src/templates/ci/pins/actions.yml`, and Dependabot's entry lists that directory beside `/`, so one pull request moves both. #82 is not merged, closed or fixed by hand; it is rebuilt after E-502.
  - Verified in Dependabot's source on 2026-12-15: a directory other than `/` is read as every `.yml` in it; the parser needs a top-level `jobs`; a file that is not YAML fails the run; the comment's version is rewritten with the SHA.
  - Not verified: that one pull request of the group spans both directories. The rebuilt #82 shows it. If the table does not move, D-189 r8 is the way: one commit on Dependabot's branch that changes only the table; no task.
- **Queued**: E-502 (Tier 2, `public-ci.md` §Component 6) and E-503 (Tier 1). E-503 also adds the ledger case to the evaluator's rule 6.
- The installed tree already carries this branch's code (`~/.rein/shared/recheck.mjs` keeps the first stamp), so `add_stamp` now refuses a replaced check.

### Next action needed
Engineer: on the operator's CI signal close E-501, E-500 and E-499, retire E-500#6 and E-500#7 by D-189, and merge the pull request; then build E-502 (Tier 2) and E-503 (Tier 1) on one new branch with its own pull request, and after it merges comment `@dependabot recreate` on #82 and report which files the rebuilt pull request changes (D-189 r7, r8).
Operator: the CI signal for `feat/e-499-500-501-check-record`; restart the Architect pane so `--effort max` applies (the install is done; `rein sync` if it has not run); `/usage` in each pane for P-54. The Architect's next task is P-57.
