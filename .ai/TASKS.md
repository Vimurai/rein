# TASKS (Generated from state.json)

## Architect
- [ ] P-54: Rule tier-based model routing per D-171 r2 (after E-470 merges): take the cost baseline (one ordinary Tier 2 task, usage by session as Claude Code reports it), then write the ruling and the E-## task for Tier 1 routing by subagent with a set model, with the escalation rule and the Tier …

## Engineer
- [ ] E-508: Add the effort routing of D-193 r3: the Architect is launched at `high`, and a design turn runs at `max` through the blueprint skill. No code is built: two values and one line. (1) `src/claude/skills/blueprint-writer/SKILL.md`: the frontmatter gains the line `effort: max` (the platform…
- [ ] E-509: Fix `rein init --check` and the ruling link for a linked `.claude` (F-E507-5 and F-E507-4 in `.ai/SECURITY.md`, "E-507 round 2"; D-193 r1 and r2). (1) `_init_check` in `src/bin/rein` reads and writes nothing behind a link: where `.claude` or `.claude/rules` of the project is a link, th…

208 closed tasks are not listed. Print one with: rein task show <id>

3 task lines are cut at 300 characters (they end in "…"). Print one in full with: rein task show <id>
