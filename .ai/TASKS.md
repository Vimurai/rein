# TASKS (Generated from state.json)

## Architect
- [ ] P-54: Rule tier-based model routing per D-171 r2 (after E-470 merges): take the cost baseline (one ordinary Tier 2 task, usage by session as Claude Code reports it), then write the ruling and the E-## task for Tier 1 routing by subagent with a set model, with the escalation rule and the Tier …

## Engineer
- [ ] E-489: Remove the skills `rein-debug` and `rein-test` and the agent `test_engineer`, per D-182 r1 to r3 (plans/reuse-review.md rows 3 and 4): delete src/shared/skills/rein-debug/, src/shared/skills/rein-test/ and src/claude/agents/test_engineer.md; delete src/shared/test-command.mjs and the h…
- [ ] E-490: Rewrite src/shared/skills/release-manager/SKILL.md per D-182 r5 (plans/reuse-review.md row 5) so that it describes the release as it is really made: read .github/workflows/release.yml, `rein release stage|manifest|sign|verify` and docs/app-contract.md §1 first, then write the steps in …

186 closed tasks are not listed. Print one with: rein task show <id>

3 task lines are cut at 300 characters (they end in "…"). Print one in full with: rein task show <id>
