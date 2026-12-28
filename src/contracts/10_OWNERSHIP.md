# Ownership (Global)

Single Writer Principle: one file = one owner. If you don't own it, you do NOT modify it.

## Architect OWNS:
- `.ai/architect.md` — system blueprint and architectural decisions
- `.ai/blueprints/*.md` — domain-specific blueprints
- `.ai/DECISIONS.md` — decision record (append-only, via `rein decide`)
- P-## tasks (via add_task MCP tool)

## Engineer OWNS:
- `src/**` — all source code
- E-## tasks (via add_task MCP tool)

## Generated (do NOT hand-edit):
- `.ai/TASKS.md` — regenerated from state.sqlite after every mutation
- `.ai/REVIEWS.md` — regenerated from state.sqlite stamps
- `.ai/state.json` — regenerated from state.sqlite (backwards-compat view)
- `.ai/DIGEST.md` — built by `rein digest build`

## Auto-managed (do NOT hand-edit):
- `.ai/LOG.md` — appended by `rein done`

## Human-fills (templates — fill in once after rein init):
- `.ai/BRIEF.md`, `.ai/CAPABILITIES.md`

## Rules:
- REVIEWS.md and TASKS.md are read-only views. Write via MCP, not directly.
- Stamps (REVIEW_PASS, ACCEPT_PASS, etc.) go through add_stamp MCP — not appended to files.
- No one rewrites files they don't own. No "rewrite whole document" behavior.
