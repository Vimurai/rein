# TASKS (Generated from state.json)

## Architect
- [ ] P-54: Rule tier-based model routing per D-171 r2 (after E-470 merges): take the cost baseline (one ordinary Tier 2 task, usage by session as Claude Code reports it), then write the ruling and the E-## task for Tier 1 routing by subagent with a set model, with the escalation rule and the Tier …

## Engineer
- [ ] E-494: Fold the first word of an exclude entry before every check, and widen the refusal list (D-185 r2, r3, r6; fixes F-E491-1 and the list part of R-E492-1). In `src/shared/sandbox-profile.mjs`, compare the first word lower-cased and with one trailing `.exe` removed, for the `rein` exceptio…
- [ ] E-495: Add a WSL interop row to `tests/suites/sandbox_escape_test.sh` (D-185 r4; answers the open question of R-E492-1). From inside the Engineer's sandbox with no profile entry, the row runs `cmd.exe /c ver` and `/init /mnt/c/Windows/System32/cmd.exe /c ver`; it is PASS when neither starts a…

191 closed tasks are not listed. Print one with: rein task show <id>

3 task lines are cut at 300 characters (they end in "…"). Print one in full with: rein task show <id>
