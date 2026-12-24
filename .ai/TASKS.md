# TASKS (Generated from state.json)

## Architect
- [ ] P-54: Rule tier-based model routing per D-171 r2 (after E-470 merges): take the cost baseline (one ordinary Tier 2 task, usage by session as Claude Code reports it), then write the ruling and the E-## task for Tier 1 routing by subagent with a set model, with the escalation rule and the Tier …

## Engineer
- [ ] E-512: Fix the false alarm of `rein doctor` under `settings.json:` (D-197 r1 to r3). The lines `Stop hook:` and `PostToolUse hook:` read the project's `.claude/settings.json`, which holds only `PreToolUse` since the hooks moved to the plugin, and name a fix that does not clear them. Remove bo…

212 closed tasks are not listed. Print one with: rein task show <id>

2 task lines are cut at 300 characters (they end in "…"). Print one in full with: rein task show <id>
