# TASKS (Generated from state.json)

## Architect
- [ ] P-54: Rule tier-based model routing per D-171 r2 (after E-470 merges): take the cost baseline (one ordinary Tier 2 task, usage by session as Claude Code reports it), then write the ruling and the E-## task for Tier 1 routing by subagent with a set model, with the escalation rule and the Tier …

## Engineer
- [ ] E-497: Add a per-role effort level to the launch line per D-187: in `src/shared/provider-adapter.mjs` export `roleEffort(aiDir, role)` ("" when unset, null or empty; one of low|medium|high|xhigh|max compared exactly after a trim; anything else throws RoleConfigError `[ROLE_EFFORT_INVALID]`), …
- [ ] E-498: Create an empty `.hushlogin` in the suite's fixture HOME so no test shell runs the host's login banner: in `gen_rein_home` (`tests/lib/generated-settings.sh`), with a one-line comment naming `/etc/profile.d/update-motd.sh` and `[START_PANE_NOT_READY]`. If `rein_start_test.sh` builds an…

194 closed tasks are not listed. Print one with: rein task show <id>

3 task lines are cut at 300 characters (they end in "…"). Print one in full with: rein task show <id>
