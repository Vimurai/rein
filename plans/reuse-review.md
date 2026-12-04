# Reuse review: which Rein parts the platform already ships (P-56, D-176 r10)

**Date**: 2026-12-02. **By**: the Architect. **Status**: a review for the operator to rule on.
Nothing is removed before that ruling (D-176 r10).

**How it was read.** Rein's side: the agent and skill files under `src/`, `docs/how-it-works.md`,
`docs/app-contract.md`. rein-app's side: its README, `docs/operator-guide.md` (outline),
`.ai/blueprints/desk.md` and `review.md`, and its two requests to rein. The platform's side: a
documentation subagent fetched the pages on code.claude.com on 2026-12-02 and reported what
each says; I did not open the pages myself. Two long pages (sub-agents, desktop) were read in
part, so "none found" means "not in the pages read". Page names below are
`https://code.claude.com/docs/en/<name>.md`.

**The test applied** (D-176 r5): does the platform already do this, and does the part make the
proof stronger? A part that fails both is cut. A part the platform covers is reused.

## 1. The eight parts

| # | Part | What it does | Native equivalent | Read from | Verdict | Why |
|---|---|---|---|---|---|---|
| 1 | `reviewer` agent | Reads the diff against the task text and the blueprint, applies the test rules, records one `REVIEW_PASS` or `REVIEW_FAIL` stamp bound to HEAD | `/code-review` finds correctness bugs in a diff and prints findings. It takes no task id, compares with no order and gives no verdict. No built-in reviewer subagent | `code-review-local`, `ultrareview`, `code-review`, `sub-agents`, `hooks` | **keep** | The stamp against the order is proof. Checklist part C (general correctness) overlaps `/code-review`; parts A and B (the order, the test rules) do not |
| 2 | `security_engineer` agent | One round for a Tier 3 task: reviews the change, runs payloads against a copied fixture, records `SEC_CLEARED` or `SEC_BLOCKED` | `/security-review` reviews the branch diff for injection, auth and data exposure. The Claude Security plugin scans and verifies findings. Neither runs payloads or records a verdict | `commands`, `claude-security` | **keep** | The probe and the stamp are proof. The agent's "Produce SECURITY.md" checklist is the passive review `/security-review` already does and can shrink to a pointer |
| 3 | `rein-debug` skill | Hypothesis, test, observe; three cycles, then a handoff to the Architect | None. `/debug` reads the session's debug log; `/verify` runs the app | `commands`, `sub-agents`, `hooks` | **cut** | It proves nothing and records nothing. It is 170 lines telling the model how to debug. The one rule worth keeping, "three failed attempts, then hand off", is one line in ENGINEER.md |
| 4 | `rein-test` skill | Finds and runs the project's test command; `--generate` dispatches the `test_engineer` agent | None as a wrapper. `/verify`, `/run` and `/batch` run or test in passing | `commands`, `workflows` | **cut** | The model runs a test command without a skill. No gate reads `TESTS_PASS` (Tier 2 needs `REVIEW_PASS` and `ACCEPT_PASS`). `test_engineer` goes with it; the `reviewer` already fails a changed behaviour with no test |
| 5 | `release-manager` skill | Bumps the version, writes CHANGELOG from DONE tasks, prepares the tag (corrected by D-183 r2: the tag is the operator's and is not signed; the release artifact is, with minisign in `release.yml`) | None found | `commands`, `skills`, `workflows`, the docs map | **keep**, rewrite short | No native part. The signed artifact is release proof. The text is stale ("sprint", a 7-day review stamp) and does not name `rein release stage\|manifest\|sign\|verify` or `release.yml`, which do the real work |
| 6 | The tmux panes | `rein pane <role>` starts a session with its own settings file, sandbox write scope and rulefile; `rein start` lays two of them out in tmux | Separate sessions each take `--settings`, a sandbox write scope and `--append-system-prompt`. Agent-team teammates cannot have their own permission mode, subagents have no sandbox or settings field, and teams are experimental and not restored by `/resume`. Background sessions stop after about an hour idle | `sandboxing`, `headless`, `agent-teams`, `sub-agents`, `agent-view` | **keep** `rein pane`; tmux is optional | Two sessions with separate write scopes are the lane (D-176 r11), and only separately launched sessions can have them. tmux itself adds only the layout; two terminal tabs give the same lane |
| 7 | The wake line | `rein handoff` prints a `SendMessage` line; the session sends it to the other pane | `SendMessage` and `ListAgents` between local sessions: a message starts a turn in an idle session or arrives between tool calls | `cross-session-messaging` | **reuse** (done) | Rein already uses the native part. What Rein adds is the record in `.ai/COMM.md` and the commit, which is proof |
| 8 | Model routing by tier (P-54) | Planned: Tier 1 work on a cheaper model, by a subagent with a set model | `model` in a subagent's frontmatter, the Agent tool's per-call model, `CLAUDE_CODE_SUBAGENT_MODEL`, `effort`. No automatic routing by difficulty | `sub-agents`, `model-config`, `workflows`, `fast-mode` | **reuse** | A model setting on a subagent does the routing, so by D-176 r13 P-54 is configuration and no E-## task for code is written. What remains is a ruling: which model, the escalation rule and the baseline |

Also found while reading, not one of the eight: the **waiting signal** (`@rein_waiting`, E-433,
app contract §6) has one reader, rein-app's E-81, which rein-app froze on 2026-11-24. The
platform's agent view shows "Needs input" for background sessions (`agent-view`) and Remote
Control forwards permission prompts (`remote-control`). If rein-app's lanes stay frozen, the
hook has no reader and is a **cut** candidate.

## 2. rein-app, feature by feature

rein-app's own Architect ruled on 2026-11-24 (rein-app D-075) that the window stops being a
place to run agents, "Claude Code's own surfaces do that", and becomes a Review Desk. The Desk
rows below were therefore already stopped on its side; this review agrees with that.

### Named in the README

| Feature | What it does | Native or existing equivalent | Read from | Verdict | Why |
|---|---|---|---|---|---|
| Install a signed release | Fetches a `rein` release, verifies signature and hashes, writes `~/.rein`, runs `rein install` and the install check | None found in the platform. In Rein itself: `bash install-rein.sh` from a clone, and `rein release verify` | none found (`commands`, `skills`, docs map) | **cut** (park) | No release of rein-app exists and the only user installs from a clone (operator, 2026-10-29: sole operator). An installer for nobody is maintenance without proof |
| Update and rollback | Newest tag, changelog, install on confirm; snapshots, keep two | None found. `git pull` and `bash install-rein.sh`; `git checkout <tag>` to go back | none found | **cut** (park) | Same reason |
| Profile settings (`profiles apply`) | Writes `enabledPlugins`, `extraKnownMarketplaces`, `attribution` in a Claude profile | None found in the pages read; the plugin pages were not read | none found | **cut** (park) | Three keys, set once by hand or by `rein install` |
| Install channels (Homebrew, `.deb`, Windows launcher into WSL2) | Planned, none published | None | none found | **cut** (park) | Distribution for users who do not exist yet. Windows support is wanted later, not now |
| Desktop window (test build): tabs over the project's tmux sessions | Terminal tabs, themes, sessions that outlive the window | The desktop app's Code tab: session sidebar, live transcript, permission mode, a Changes card, OS notifications. Remote Control from the web and phone | `desktop`, `remote-control` | **cut** | A copy of a platform surface (D-176 r1). rein-app D-075 already gives it "no new work" |
| Health segment and badge | Draws `rein doctor --json` | None found | none found | **cut** | `rein doctor` in the terminal says the same |

### Named in the Desk blueprint (`desk.md`)

| Feature | What it does | Native equivalent | Read from | Verdict | Why |
|---|---|---|---|---|---|
| U1 Answer a waiting agent | A row per waiting pane; one click brings the pane to front | Agent view lists sessions that need input and has a reply box. Remote Control keeps a forwarded permission prompt open until answered, with push notifications | `agent-view`, `remote-control` | **cut** | The platform does it. Superseded on rein-app's side (E-111) |
| U2 Orders (Continue, Message, Interrupt, Run the queue, Start, Review, Plan) | Fixed sentences typed into a pane | Agent view's reply box; Remote Control; typing in the pane | `agent-view`, `remote-control` | **cut** | Orchestration (D-176 r12). Superseded (E-110) |
| U3 The operator's to-do list | Reads "Next action needed" for lines addressed to the operator | None found | none found | **cut** from the app | The need is real (see ask 3 below) but a window is not needed to meet it |
| U4 Changes feed | Finished tasks, failed reviews, handoffs since the last look | None found: the platform shows sessions, not a ledger | none found (`desktop`, `agent-view`) | **cut** | A dashboard over `.ai/` (D-176 r12). `rein` prints the same from the store |
| Task board | Next, doing, blocked, done for every open project | A shared task list exists only inside agent teams | `agent-teams` | **cut** | A dashboard (D-176 r12); `.ai/TASKS.md` is the view |
| Header tiles and scope chips | Counts and a project filter over the rows above | None | none found | **cut** | Goes with the rows it counts |
| Project strip | The same four sections beside the terminal | None | none found | **cut** | Goes with the window |
| The look (L1 to L9) and the reader | One line per row, three sizes, five state colours; long text in one reader | None | none found | **keep** only if the Review Desk is kept | `review.md` builds on both |
| The Desk's data in the core (E-106, built) | The `stamps` parse and row model | None | none found | **keep** only if the Review Desk is kept | `review.md` builds on the stamps parse |

### Not asked by P-56, but it decides the recommendation: the Review Desk (`review.md`)

A queue of finished tasks. Each opens as a case: the acceptance clauses, what the acceptance
agent says it observed, the files that show it, what the app found missing, and the operator's
Accept or Send back with a record of what they opened. Native equivalent: none found. The
desktop app shows a diff and `/code-review` findings (`desktop`); nothing shows per-clause
evidence or records a human verdict. This is the one rein-app feature that passes both
questions of D-176 r5: the platform does not do it, and it makes the proof stronger.

## 3. Recommendation to the operator

1. **Cut `rein-debug` and `rein-test` (with `test_engineer`).** One line replaces `rein-debug`
   in ENGINEER.md. About 300 lines of prompt and one agent go.
2. **Keep `reviewer` and `security_engineer`**, and let each point at `/code-review` and
   `/security-review` for the general pass in place of its own checklist text. Small.
3. **Keep `release-manager`, rewritten** to about 30 lines around `rein release` and the tag.
4. **Keep `rein pane`; keep the wake as it is.** tmux stays as the default layout because it
   costs little; I would not build anything more on it.
5. **P-54 becomes configuration.** I write the ruling (model per tier, escalation, baseline)
   and no code task.
6. **rein-app: park everything except the Review Desk**, and decide the Review Desk on one
   question: does the operator want to give a verdict per task by looking at evidence? If yes,
   the part that belongs in Rein comes first and works without any window: an operator stamp
   in the ledger (ask 3 of rein-app's review request). The window is then only a viewer for
   pictures beside claims. If no, rein-app stops entirely.
7. **The waiting signal** is cut if item 6 parks the lanes for good.

Each cut needs a ruling and an E-## task (a removal changes behaviour: Tier 2). I have
registered none.

## 4. Answers to the open asks of `rein-app/plans/rein-desk-request.md`

rein-app withdrew asks 2 and 3 on 2026-11-24 (`rein-review-request.md`). They are answered
here because P-56 orders it and so that the record is closed.

- **Ask 1, the commit of E-433.** On main: `d71bc61` (the signal and
  `tests/fixtures/release/pane-options.json`), fixed by `b23d5eb`.
- **Ask 2, a summary of what the agent asks, and a way to answer.** No. E-433 stores no prompt
  text on purpose, and the platform already carries the whole prompt to another device and
  takes the answer there (`remote-control`). Building a second path would be a copy (D-176 r1).
- **Ask 3, a machine-readable record of what the operator owes.** Not as a record for a Desk
  that is no longer built. The need is real: on 2026-12-02 the session brief still showed
  "Operator: `bash install-rein.sh`" after the operator had run it, because nothing marks such
  a line done. If it is built, it is a small ledger entry that `rein handoff` writes and
  `rein` closes, shown in the session brief. It gets its own ruling, after the operator rules
  on this review.

### The three asks of `rein-review-request.md` (written 2026-11-24, not yet sent)

Views, not rulings; they matter only if the Review Desk is kept.

1. **The clause table as fields** (`n`, text, result, method, evidence): yes in principle.
   E-478 already records repeatable clauses as `CHECK` stamps; `method` (ran, read, opened) is
   the missing fact and it strengthens the proof with or without an app.
2. **The evidence folder in the contract** (`.ai/screens/<task>/`): yes, one sentence in
   `docs/app-contract.md`, once the operator keeps the Review Desk.
3. **A verdict the agents can read** (an operator stamp): yes, and first. It is proof by the
   one party that is not an agent.

## 5. For the rein-app Architect

Sections 2 and 4 are yours. The rein-app Architect's session was not running on 2026-12-02, so
this was not delivered by message; the file is the delivery. Nothing here is a ruling: the
operator rules on section 3 first.
