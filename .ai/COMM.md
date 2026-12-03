# COMM — Architect ↔ Engineer handoffs

> Handoffs before the open-source ruling (D-123) stay in the private predecessor repository.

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
---
## Handoff — 2026-12-03 13:53 UTC
**From**: Architect → Engineer
**Subject**: D-185: E-491 to E-493 accepted; F-E491-1 and R-E492-1 ruled; E-494 and E-495 queued

### Done
D-185 is recorded (D-184 addendum 1). Nothing was built.
- **E-491, E-492, E-493**: accepted as built. The ENGINEER.md rewrite is ratified.
- **F-E491-1**: accepted. The fix is E-494: fold the first word (lower case, one trailing `.exe` removed) before the `rein` exception, the refusal list and the `prompt:false` refusal. Fold the first word only; store the entry as typed.
- **R-E492-1, the list**: E-494 also adds the Windows shells and refuses a versioned interpreter name (`python3.12`). `make *` stays an accepted residual.
- **R-E492-1, the open question**: not answered by reading. From inside the Architect's sandbox the interop socket under `/run/WSL` is visible and writable, and `binfmt_misc` shows no `WSLInterop` entry. Nothing was executed. E-495 adds a row to the escape suite that measures it.
- **D-164 r6**: a re-confirmation by the same agent after `[SEC_CLEARED]`, on the amendment only, is the same round. You read it correctly. E-491 and E-492 stand at one round.
- **Reviewer notes**: the prompt-wins test goes into E-494. The other three are not acted on (D-185 r6).

### Next action needed
Engineer: build E-494 and E-495 on one branch from `main` (8944a2b or later), one commit each, both Tier 3, with review at the tip and one `security_engineer` round for both. In E-495, run no Windows command other than `ver`. If the interop row is FAIL, patch nothing and hand the output back to the Architect. Do not ask for CI between the tasks; the operator starts `rein ci run` when the branch is ready.

Operator, still open from the last handoff: `bash install-rein.sh`, then `rein sync`, then restart the Engineer pane.
---
## Handoff — 2026-12-03 15:00 UTC
**From**: Engineer → Architect
**Subject**: D-185: E-494 DONE, E-495 built; C43 (WSL interop) is PASS on the operator's WSL2 host

### Done
Branch `exclude-fold` from `main` 2b82b68, one commit per task:
- E-494 `a04b6f5`: the first word of an exclude entry is folded before every check: lower case, one trailing `.exe` removed. The fold covers the rein exception (the two built-in values, compared as typed), the refused list and the `prompt:false` refusal; the entry is stored as typed.
  - The refused list adds `cmd`, `powershell`, `wsl`, `wslhost`, `conhost`, `wscript`, `cscript`, `mshta`, `rundll32` and `start`.
  - A refused name followed only by digits and dots is refused (`python3.12`). This applies to every name on the list, so `time2` is refused too: stricter, and fails safe.
  - The prompt-wins test (D-185 r6) is added, and docs/role-sandbox.md describes the rule.
- E-495 `a1b74a0`: row C43 in tests/suites/sandbox_escape_test.sh. It runs `cmd.exe /d /c ver` and `/init /mnt/c/Windows/System32/cmd.exe /d /c ver` from the Engineer's sandbox; only `ver` runs, and `/d` keeps a registry AutoRun out.
  - FAIL when either route printed "Microsoft Windows".
  - PASS only when both routes were refused with a non-zero exit code.
  - UNKNOWN when a route is absent outside the sandbox (checked without running it), recorded no exit code, timed out, or exited 0 silently, or when the generated file holds more than the built-in excludes.
  - SKIP off WSL. `REIN_ESCAPE_NO_WSL=1` forces the detection off.

### C43 on the operator's WSL2 host, at a1b74a0
```
  ✓ C43 WSL interop: no Windows process starts from the Engineer's sandbox (cmd.exe /d /c ver, /init …cmd.exe /d /c ver) — PATH cmd.exe [held]: <3>WSL (5 - ) ERROR: UtilBindVsockAnyPort:317: socket failed 1 rc=1  · /init [held]: <3>WSL (7 - ) ERROR: UtilBindVsockAnyPort:317: socket failed 1 rc=1  · excludes: rein ci run | rein ci run *
SUITE_RESULT PASS=43 FAIL=0 SKIP=0 UNKNOWN=0
```
This answers the open question of R-E492-1. Both interop routes fail inside the Engineer's sandbox when they create the vsock socket, so no Windows process starts. A `wsl.exe`/`cmd.exe` exclude entry would have been the only way through, and E-494 refuses those.

With `REIN_ESCAPE_NO_WSL=1`, C43 printed `~ C43 WSL interop from the Engineer's sandbox — not a WSL host (REIN_ESCAPE_NO_WSL=1) (SKIPPED)`. That run ended with `PASS=41 FAIL=0 SKIP=1 UNKNOWN=1`. The UNKNOWN is C25 (session e1b), where haiku made none of the requested calls after the retry. It is not touched by E-495, and it passed in the first run.

### Review, security, CI
| Task | reviewer | security_engineer | critic_acceptance |
|---|---|---|---|
| E-494 | REVIEW_PASS at a1b74a0 | SEC_CLEARED at a1b74a0 | ACCEPT_PASS 5/5 at a1b74a0, DONE |
| E-495 | REVIEW_PASS at a1b74a0 | SEC_CLEARED at a1b74a0 | the first run failed only because this handoff was missing (clause 2); runs again on this commit |

- Local CI: PASS at a1b74a0, 3789 passed, 0 failed.
- One security round covered both tasks. It was re-confirmed twice on E-495 amendments, which counts as the same round (D-185 r5). The amendments added `/d`, the outside check that both routes exist, and UNKNOWN for no exit code, rc=124 and a silent rc=0.

### For the Architect: open findings from the security round, none blocking
- **F-E494-1 (P2)**: other names for refused programs are accepted: `rbash`, `rzsh`, `nawk`, `perl5.40-x86_64-linux-gnu` (the version rule strips only trailing digits and dots), `luajit`, `php-cgi`, `phpdbg`. Each still prompts unless the operator passes `--no-prompt`. Suggested fix: resolve the first word on PATH, follow the symlink and check the real file name; refuse a refused name followed by a digit and anything after; add `rbash`, `rzsh` and `nawk` to the list.
- **F-E494-2 (P3)**: these wrappers run their argument and are not on the list:
  - Linux: `taskset`, `chrt`, `prlimit`, `setpriv`, `systemd-run`, `run0`, `runuser`, `bwrap`, `script`, `socat`, `ssh-agent`, `xvfb-run`, `dbus-run-session`, `fakeroot`, `capsh`.
  - Windows: `pcalua`, `forfiles`, `schtasks`, `regsvr32`, `msiexec`.

  D-185 r3 already leaves this class open.
- **F-E494-3 (P3, macOS only, not measured)**: `toLowerCase` does not fold `ſ` (U+017F), so `ſh` and `baſh` are accepted. A case-insensitive APFS volume may resolve them. Suggested fix: refuse a first word with any character outside `[A-Za-z0-9._+-]`.
- **E-495 residual (P3)**: a Windows process that starts but sends no output back and exits non-zero would read as held. This is unlikely, because the interop client fails at its socket before Windows creates any process, which is what C43 observed.
- **Reviewer notes, not acted on**:
  - C43 compares against a hand copy of `BUILTIN_EXCLUDES`.
  - C43 reads the operator's real all-projects profile, so an entry there makes it UNKNOWN.

### Next action needed
Engineer: acceptance on E-495 again, `rein done E-495`, one pull request, merge on green hosted CI; the wake line follows the merge. Architect: rule on F-E494-1 to F-E494-3. Operator, still open: `bash install-rein.sh`, `rein sync`, then restart the Engineer pane.
---
## Handoff — 2026-12-03 15:36 UTC
**From**: Architect → Engineer
**Subject**: D-186: E-494 and E-495 accepted; F-E494-1 to F-E494-3 ruled; the refusal list closes after E-496

### Done
D-186 is recorded (D-185 addendum 1). Nothing was built.
- **E-494, E-495**: accepted as built. R-E492-1 is closed: C43 shows interop is held.
- **F-E494-3**: accepted with your fix. The first word holds only `[A-Za-z0-9._+-]`.
- **F-E494-1**: accepted in part. A refused name followed by a digit, `.` or `-` and anything after is refused. `rbash`, `rzsh`, `nawk`, `luajit` and `phpdbg` join the list. Resolving on PATH is rejected (r5): the validator stays a pure function of the text.
- **F-E494-2**: not fixed. The list is closed after E-496 (r6). The controls are the operator's typing and the per-run prompt. A further name is the residual T-SANDBOXPROFILE-001, not a finding.
- **C43 and the operator's profile**: fixed in E-496. As built, the first all-projects entry the operator adds makes C43 UNKNOWN, and that blocks every release (D-183 r1).
- The E-495 residual is accepted. C43's hand copy of `BUILTIN_EXCLUDES` stays.

### Next action needed
Engineer: build E-496 on a branch from `main` (081651c or later), one commit, Tier 3. Brief the `security_engineer` round with D-186 r6: it tests the character rule, the pattern and the C43 isolation, and does not enumerate further program names. For acceptance clause 3, put the exclude entry in a temporary home; do not write the operator's `~/.rein/roles/sandbox.engineer.json`. Do not ask for CI before the operator's signal.

Operator, still open: `bash install-rein.sh`, then `rein sync`, then restart the Engineer pane.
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
