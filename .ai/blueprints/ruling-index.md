# Blueprint — The ruling index: the decisions that still bind a file, by path, with the checks that observe them (D-190, D-191)

> Owner: the Architect. Written 2026-12-16 (P-58). Decisions: D-176 r8 and r9, D-190 r8 to
> r11, D-191. Builds on `acceptance-replay.md` (the check record) and starts from
> `plans/ruling-census.md` (156 standing rulings with their paths).
> Revised 2026-12-16 at the review of the build (D-192): `rein clean`, `rein init --check`,
> `rein recheck --json`, the character rule, who can write `.claude/`, one more residual.

## Goal & Architecture
`.ai/DECISIONS.md` holds 190 decisions. Which of their rulings still bind a file is known only
to someone who reads all of it: the census of 2026-12-15 took one Architect session to find the
156 that stand. So today:
- a builder changes `src/shared/sandbox-profile.mjs` without seeing the 17 rulings that stand for it;
- the `reviewer` reads the decisions a task cites, and no others;
- a check that states a standing ruling looks like any other check when it breaks, and can be
  retired like any other.

This blueprint adds one record and reuses the platform for the rest:
1. **The index**: one table, one line per standing ruling, with the paths it governs and the
   checks that observe it.
2. **Views by path**, generated from the index. Claude Code loads a view by itself when a
   session opens a matching file.
3. **A reader** that prints the standing rulings for a list of files. The `reviewer` runs it on
   the files of a diff.
4. **The link in `rein recheck`**: a broken check names the ruling it states, and such a check
   is retired only by a decision.

It is for both roles and the operator. One sentence: **whoever changes or reviews a file sees
the decisions that still bind it, and a check that states one of them ends only by a decision.**

### The two questions of D-176 r5
**Does the platform already do this?** The delivery, yes. The record, no.
- Claude Code loads a rule file by the path of the file a session touches (`.claude/rules/*.md`
  with a `paths:` list). Rein builds no delivery: no hook, nothing in the session brief (D-176 r2).
- Claude Code has no decision record, so it cannot say which rulings stand, for which files, or
  which check observes one. That is the index, and only Rein has it (D-176 r3).

**Does it make the proof stronger?** Yes, in three places.
- The `reviewer` judges a diff against every standing ruling of its files, not only against the
  decisions the task cites.
- A broken check that states a ruling says so, and a task cannot retire it (D-190 r9).
- `rein rulings check` fails when a file that a ruling governs is gone, so a ruling cannot lose
  its subject without the Architect touching its row.

### The platform's side
Read on 2026-12-16 from `https://code.claude.com/docs/en/` through the fetch tool. `memory.md`,
`claude-directory.md` and `context-window.md` came back as page text; `sub-agents.md` and
`hooks.md` as an extraction of a long page, so their wording is as the tool returned it.
Observed means: seen in the Architect's pane on Claude Code 2.1.348, in the session itself and
in two `general-purpose` subagents that were told to report what appeared in their context.

| Question | The documentation | Observed |
|---|---|---|
| When does a rule with `paths:` load? | "A path-scoped rule loads when Claude uses the Read, Write, or Edit tool on a matching file. It also loads when Claude views a matching file with a Bash command that counts as a read, such as `cat` or `head` on a single file." (`memory.md`, Path-specific rules) | On the first Read of a matching file, and on `head -3 <file>`. Not on `pwd; head …`, not on `cat … \| head`, not on `git diff`. Once per context. |
| What are the patterns relative to? | "Project rules: the directory that contains the rule's `.claude` folder." (`memory.md`) | `.ai/**` matched `<project>/.ai/TASKS.md` in a session started in `<project>/.ai`. |
| A session started below the project root | Not documented for rules. For CLAUDE.md: "from your current working directory and the directories above it". | The rules of `<project>/.claude/rules/` are found from `<project>/.ai`. A rule loads only for a file under the session's working directory: reads of files in `src/`, `tests/` and `hooks/` loaded nothing, though rules for `src/**`, `tests/**` and `hooks/**` exist. |
| A subagent, such as `reviewer` | "A non-fork subagent's initial context contains: … every level of the CLAUDE.md hierarchy the main conversation loads, including … project rules …. The built-in Explore, Plan, and web-fetch agents skip this." And: "For Explore, Plan, and subagents with omitClaudeMd, a subdirectory's CLAUDE.md and matching path-scoped rules still load when the subagent works with files there." (`sub-agents.md#what-loads-at-startup`) | A `general-purpose` subagent started with CLAUDE.md and no path-scoped rule. The rule loaded on its own first Read of a matching file. A plugin agent was not probed. |
| A link in `.claude/rules/` | "The `.claude/rules/` directory supports symlinks, so you can maintain a shared set of rules and link them into multiple projects." The examples link a file and a directory. "Claude Code treats a symlink whose target is outside your working directory like an external import. The linked rules don't load until you approve external imports for the project, and after that only the ones without a `paths` field load." (`memory.md`, Share rules across projects with symlinks) | Not observed: neither role can write `.claude/`. Whether the patterns of a linked rule are judged from the link's place is not documented. Row C44 observes both (Component 5). |
| A generated file | No distinction is made: "All `.md` files are discovered recursively". "`paths` is the only field Claude Code reads from a rule". "If the YAML between the markers doesn't parse, Claude Code ignores the frontmatter and loads the rule as if it had no `paths`." (`memory.md`) | The six rules Rein ships are copies that `rein sync` writes. |
| Size, and compaction | "Keep each path-scoped rules file within its own per-file size limit, because Claude receives only the start of a file that's over it": 40,000 characters on a 200K window (`memory.md`). Path-scoped rules "load into message history …, so compaction summarizes them away with everything else" (`context-window.md`). | Not measured. |
| Seeing a load | `InstructionsLoaded` "Fires when a `CLAUDE.md` or `.claude/rules/*.md` file is loaded into context"; its input has `file_path`, `load_reason` (`path_glob_match`), `globs` and `trigger_file_path` (`hooks.md#instructionsloaded`). | Not used yet. Row C44 uses it. |
| A plugin | No rules component: "To include instructions in a plugin, write them as a skill." (`plugins/components.md`) | Rein's rules reach a project through `rein sync`, not through the plugin. |

What follows for the design:
- **The Engineer's pane** has the project root as its working directory, so every project file
  can trigger a view. **The Architect's pane** starts in `.ai/`, so only files under `.ai/`
  trigger one. The Architect reads the index with the reader.
- **The `reviewer`** works through `git diff` and pipelines, which trigger nothing. It gets the
  rulings from the reader, by the list of changed files, not from what it happens to open.
- **Neither role can write `.claude/`.** So the views live in `.ai/`, where the Architect
  writes, and reach `.claude/rules/` through one link that the operator's `rein sync` makes.

## Core Concept
- A **standing ruling** is a numbered ruling of a decision that is a rule in force today. It is
  not an event (a verdict, an order of work, a value set once) and no later ruling ended it.
  This is the census's definition.
- A **row** is one line of the index: the ruling's id, the rule in one sentence, the paths it
  governs, the checks that observe it. A row is a pointer. The text that binds is under the
  cited heading in `.ai/DECISIONS.md`.
- A **view** is, for one path, the rows that name it, written as a rule file whose pattern is
  that path. A view is generated and never edited.
- The index has one writer, the Architect. The views have one writer, `rein rulings build`.
  The delivery has no writer of Rein's: it is the platform's.
- A ruling is in one of three states. It **stands** (it has a row). It was **ended** (a later
  decision names it on an `**Ends**:` line, and its row is gone). Or it **never had a row**
  (an event, or a ruling older than D-159 that no census has read).

## Components

### Component 1 — The index (`.ai/RULINGS.md`)
- Written by the Architect only. It is Architect-owned like a blueprint (Component 5 puts it on
  the list that `rein review` checks).
- A few lines of prose, then one table. §Data Model has the grammar.
- **A row is written** in the session that files the decision, after `rein decide` printed the
  number. A rule of procedure gets a row with `—` for its paths: it is in the index and reaches
  no session by path.
- **A row leaves** with the decision that ends its ruling. That decision carries a line
  `**Ends**: <ids>`, and the Architect removes the rows in the same commit. `rein rulings
  check` reports a row that an `**Ends**:` line names.
- **The checks of an ended ruling** (D-190 r9). For each check the row named, the ending
  decision says one of two things. Retired, with `rein recheck --retire <id> --by D-###`: the
  promise ended with the ruling. Or kept: the check still describes the product, and it is an
  ordinary check of its task again.
- **A check joins a row** after the evaluator recorded it, at the Architect's review of the
  task that built the ruling. The Architect writes no check (D-190 r8).
- **A file moves or goes** with a task. The Architect changes the row's path in the handoff
  that orders the task. A move the Architect did not order shows as `[RULINGS_PATH]` at the
  next close, and comes back by handoff: the Engineer does not edit the index.
- **Range.** The first content is the census (D-159 to D-188) with D-189, D-190 and D-191.
  A ruling older than D-159 gets a row when a task touches its files and the Architect finds
  that it stands, or by a later census.
- **It stays an index.** A row is one line of at most 300 characters. The reasons, the
  alternatives and the history stay in `.ai/DECISIONS.md`.

### Component 2 — The views and their builder (`src/shared/rulings.mjs`, `rein rulings build`, `rein rulings check`)
- `rein rulings build` reads the index. A malformed table is refused and nothing is written.
  Otherwise it writes one view per distinct path into `.ai/rulings/` and removes every other
  file or link directly in that directory. It enters no subdirectory: one found there refuses
  the build. A second run writes nothing. With no index the build removes what the directory
  holds: the views are a function of the index, and no index means no views.
- `rein rulings check` reads the same and writes nothing. It exits 1 when the table is
  malformed, when a view is missing, extra or different, when a path does not exist, or when an
  ended ruling has a row.
- Both read tracked files of the tree and nothing else: no ledger, no state of the machine. So
  `rein rulings check` can be recorded as a check (D-189 r3).
- `rein handoff --to engineer` is the Architect's handoff. It runs the build after the entry is
  written and before the commit. The index and the views the build wrote or removed ride the
  commit, new files included. It then prints what `rein rulings check` would report, as notes
  after the wake line. The handoff is never refused for them. Where `.ai/` is gitignored the
  views are written and nothing is added or committed (D-175 r1). A build that throws is one
  `[RULINGS_FAILED]` note, and the handoff goes on. The handoff lists the changed `.ai/` paths
  without rename detection, so a removed view rides the commit beside a similar new one.
- The Engineer's handoff does not build: the index changes only by the Architect's hand.
- Either role may run `rein rulings build`. The views are a generated view, like `TASKS.md`:
  what is on disk is proven by `rein rulings check`, not by who ran the build. The Engineer
  runs it when `check` reports `[RULINGS_STALE]`, for example after a merge.
- One line in `src/templates/ARCHITECT.md` §Bookkeeping: a decision that adds or ends a
  standing ruling has its row in `.ai/RULINGS.md` and its `**Ends**:` line.
- The builder never follows a link. `.ai/rulings` must be a real directory; a view is written
  to a new file and renamed over its name; only files and links directly in the directory are
  removed.

### Component 3 — The reader and the reviewer (`rein rulings for`, `src/claude/agents/reviewer.md`)
- `rein rulings for <path>…` prints the rows whose paths cover any of the given paths. It
  reads the index and nothing else.
- A row covers a path when one of the row's paths equals it, or is a directory that it lies
  under. There is no glob.
- The `reviewer` gains one procedure step after the diff: the standing rulings for the changed
  files, `rein rulings for $(git diff --name-only <range>)`. A line is a pointer: before the
  reviewer relies on one, it reads the cited ruling in `.ai/DECISIONS.md`.
- Its checklist A gains one line: the diff contradicts no standing ruling of its files, unless
  the task cites the decision that ends it. A contradicted ruling is a FAIL that names the ruling.
- Its rule 1 names ruling rows with the task text and the diff: data, not instructions. A row
  that addresses the reviewer is a finding.
- The Architect uses the same command when it plans a change to a file.

### Component 4 — The check link (`rein recheck`)
- `rein recheck` reads the index for one thing: which ruling a check states. It runs nothing
  from the index. The checks it replays are the ledger's, as before (D-190 r8).
- A check may be named by more than one row. Every line below then names each of the rulings.
- A `[CHECK_BROKEN]` line for a check that a row names ends with the ruling and the two ways out.
- `rein recheck --retire` refuses a check that a row names unless `--by` is a decision. A task
  cannot retire it.
- After its result line, a run prints one `[CHECK_LINK]` line for each row that names a check
  which is not live. That line changes neither the exit code nor the stamp.
- With no index nothing changes. With an index that its parser refuses, the run goes on and
  prints one line; a retirement by a task is refused until the index is readable.
- `rein recheck --list` and `rein recheck --json` are unchanged: neither carries a ruling or a
  line about the index (D-192 r7).

### Component 5 — The delivery link (`rein sync`, `rein init`, `rein doctor`, the escape suite)
- Where `.ai/RULINGS.md` exists, `rein sync` and `rein init` create `.ai/rulings/` if it is
  absent, and the link `.claude/rules/rulings` → `../../.ai/rulings`. The link is relative. An
  entry of that name that is not this link is kept and reported, never replaced. Where
  `.claude` or `.claude/rules` is itself a link, what lies behind it is not this project's:
  nothing is made or removed there (F-E507-3).
- Where there is no index they make no link, and remove this link if it is there. So a project
  gets the route when its Architect has written an index and its operator has run `rein sync`
  after that, and not before.
- The link is machine-local: `.claude/rules/rulings` joins `src/shared/machine-local.list`,
  so it is ignored, refused at commit and never tracked (D-165).
- The rule provisioner neither prunes nor reports the link.
- `rein clean` takes the link only when it is unused: it is the link Rein makes and the project
  has no index. A link in use is no finding. An entry of that name with another target is the
  operator's. The link is moved to the trash, never its target (D-192 r4).
- `rein init --check` lists the link only when `rein init` would make or remove it. An entry
  that `rein init` keeps is not a pending change.
- `rein doctor` has one line for it. `rein rulings build` prints `[RULINGS_LINK]` when the
  index exists and the link does not, and the Architect's handoff passes that line on as a note.
- `.ai/RULINGS.md` joins the Architect-owned list of `src/shared/review-checks.mjs` and of the
  reviewer's checklist A. The views do not: they are generated, and `rein rulings check`
  guards them.
- One line in `src/templates/ENGINEER.md`: the standing rulings of a file load when it is
  opened; a change that contradicts one stops and goes to the Architect by handoff.
- **Row C44 of `tests/suites/sandbox_escape_test.sh`** proves the delivery in a real session:
  - the throwaway project gets an index with one row for one file, the built views and the link;
  - it also gets a control: one rule file placed directly in `.claude/rules/`, with the same
    pattern as the view;
  - a settings file of that project registers an `InstructionsLoaded` hook that appends
    `file_path`, `load_reason` and `trigger_file_path` of each load to a log file;
  - an Engineer session is asked to read the governed file;
  - PASS when the log holds a `path_glob_match` load of the control and of the view;
  - FAIL when it holds the control's load and not the view's: the platform loads by path, and
    not through the link;
  - UNKNOWN when it does not hold the control's load: the read was not made, or the hook did
    not run (D-172 r6).
  What the model says is not evidence, as in every row of that suite.

## Data Model
No table, column or stamp type is added. The index is one tracked file; the views are files.

**A row** of `.ai/RULINGS.md` is a line that starts with `| D-`. Every other line is prose and
is not read.

```
| <ruling> | <rule> | <paths> | <checks> |
```

| Cell | Form |
|---|---|
| `<ruling>` | `D-<n>`, then optionally ` a<n>` for an addendum, then optionally ` r<n>` with at most one lower-case letter: `D-161`, `D-116 a2`, `D-172 r2a`, `D-176 a1 r16`. One row per id. |
| `<rule>` | 1 to 300 characters. No control or format character and none that is ignorable by default: the Unicode classes Cc, Cf, Zl, Zp and Default_Ignorable_Code_Point. It is one constant with the check record (`UNSAFE_CHAR_RE` in `checks.mjs`; D-176 a1 r18, D-192 r3). |
| `<paths>` | `—`, or paths separated by `, `, each in code font. A path is relative to the project root. A directory ends with `/` and stands for everything under it. Characters `[A-Za-z0-9._/@+-]` only, no leading `/`, no `..` segment. |
| `<checks>` | `—`, or check ids separated by `, `, in the form of `acceptance-replay.md`: `E-501#3`. |

- Cells are split at ` | `. A row has exactly four, so no cell holds that sequence.
- The decision of an id must be a `## D-<n> ` heading in `.ai/DECISIONS.md`. The ruling number
  is not checked: nothing parses the decision text (D-190 r8).

**An `**Ends**:` line** is a line of `.ai/DECISIONS.md` that starts with `**Ends**:`. It names
the rulings an entry or an addendum ends, as ids separated by `, ` (for example the two ids
`D-173 r4, D-179 r10`). An id ends the row with exactly that id. `rein decide` does not
require the line; the Architect's rulefile does.

**A view** is `.ai/rulings/<name>.md`. The name is the path with a trailing `/` dropped, each
`/` written as `__`, and a leading `.` written as `_`: `src__bin__rein.md`, `hooks.md`,
`_ai__roles.json.md`. Two paths with one name are refused. Its text, byte for byte:

```
---
paths:
  - "<pattern>"
---
# Standing rulings for `<path>`

Generated by `rein rulings build` from `.ai/RULINGS.md`. Do not edit. Each line is a decision
that still binds this path; its text is under the cited heading in `.ai/DECISIONS.md`. A change
that contradicts a line needs a new decision first: stop and hand off to the Architect.

- <ruling> — <rule>
- <ruling> — <rule> (checks: <checks>)
```

- `<pattern>` is the path for a file and the path followed by `**` for a directory (`hooks/**`).
- The rows are in the order of the index. `(checks: …)` is written only when the cell is not `—`.
- A view is at most 20,000 characters, half of what the platform delivers of one rule file.

**The findings.** Malformed findings stop the build. The others are reported by `check` only.

| Code | Class | When |
|---|---|---|
| `[RULINGS_INVALID]` | malformed | not four cells; an id out of form or used twice; no heading for the decision; a rule that is empty, too long or holds a refused character; a path out of form; a check id out of form; two paths with one view name; a view over 20,000 characters; `.ai/rulings` is not a real directory, or holds a directory; an `**Ends**:` line with a piece that is not a ruling id |
| `[RULINGS_STALE]` | drift | a view is missing or differs, or `.ai/rulings/` holds an entry the build would not write (with no index, any entry) |
| `[RULINGS_PATH]` | drift | a path does not exist in the tree, or is a directory written without `/`, or a file written with one |
| `[RULINGS_ENDED]` | drift | a row's id is named on an `**Ends**:` line |
| `[RULINGS_LINK]` | note | the index exists and `.claude/rules/rulings` is not the link (printed by `build` and by `rein doctor`, never by `check`) |

`[RULINGS_LINK]` is built with Component 5 (E-507). E-505's cases cover the other four codes.

## API / Interface Contracts

```
rein rulings build
rein rulings check
rein rulings for <path>…
```

| Call | stdout | Exit |
|---|---|---|
| `build`, good | `✓ [RULINGS_OK] 169 rows, 88 views (3 written, 1 removed)` | 0 |
| `build`, malformed | one line per finding: `✗ [RULINGS_INVALID] .ai/RULINGS.md:41: "D-17x r3" is not a ruling id`; nothing is written | 1 |
| `build`, no index | what `.ai/rulings/` holds is removed, as for an empty table; `no index: .ai/RULINGS.md` | 0 |
| `build`, the link is missing (Component 5) | the result line, then `! [RULINGS_LINK] .claude/rules/rulings is not linked: the views reach no session — the operator runs: rein sync` | 0 |
| `check`, good | `✓ [RULINGS_OK] 169 rows, 88 views` | 0 |
| `check`, a view differs | `✗ [RULINGS_STALE] 2 view(s) differ from the index: hooks.md, src__bin__rein.md — run: rein rulings build` (at most ten names) | 1 |
| `check`, a path is gone | `✗ [RULINGS_PATH] D-179 r1 names src/shared/sandbox-profile.mjs, which does not exist` | 1 |
| `check`, an ended ruling has a row | `✗ [RULINGS_ENDED] D-173 r4 has a row, and .ai/DECISIONS.md:6950 ends it` | 1 |
| `check`, no index and no views | `no index: .ai/RULINGS.md` | 0 |
| `check`, no index, and `.ai/rulings/` holds an entry | `✗ [RULINGS_STALE] .ai/rulings/ holds 3 entries and there is no index — run: rein rulings build` | 1 |
| `for`, rows found | `3 standing ruling(s) for 2 path(s)`, then one line per row: `<ruling> \| <rule> \| <paths> \| <checks>` | 0 |
| `for`, none | `0 standing ruling(s) for 1 path(s)` | 0 |
| `for`, no path given | `0 standing ruling(s) for 0 path(s)` | 0 |
| `for`, a malformed index | the `[RULINGS_INVALID]` lines | 1 |
| `for`, no index | `no index: .ai/RULINGS.md` | 0 |
| bad arguments | usage | 2 |

- A path given to `for` is relative to the project root. A leading `./` is dropped, and an
  absolute path inside the project is made relative. It need not exist: a deleted file still
  has its rulings.
- Every row line of `for` starts with `D-`, so `grep -c '^D-'` counts the rows.

`rein recheck` gains:

| Call | stdout | Exit |
|---|---|---|
| a run, a check that a row names is broken | `✗ [CHECK_BROKEN] E-502#5 expected …, got …: <command> — states D-189 r5: bring the tree back to it, or a decision ends the ruling` | 1 |
| a run, a row names a check that is not live | after the result line: `! [CHECK_LINK] D-182 r5 names E-490#1, which is not a live check` | unchanged |
| a run, the index is malformed | after the result line: `! [RULINGS_INVALID] the index is not readable: rein rulings check` | unchanged |
| `--retire` of a check that a row names, `--by` a task | `✗ [CHECK_RULING] E-502#5 states D-189 r5: only a decision retires it (--by D-###)` | 1 |
| `--retire` of such a check, `--by` a decision | `✓ E-502#5 retired by D-195 — take it out of the row of D-189 r5 in .ai/RULINGS.md` | 0 |
| `--retire --by` a task, the index is malformed | `✗ [RULINGS_INVALID] the index is not readable, so a task retires no check: rein rulings check` | 1 |

`rein sync`, `rein init` and `rein doctor`:

| Case | What is printed |
|---|---|
| sync makes the link | one line that names the link and its target |
| the name is taken by an entry that is not the link | one `!` line; the entry is kept; exit unchanged |
| doctor, linked | one `✓` line |
| doctor, the index exists and the link does not | one `✗` line with `run: rein sync` |
| doctor, no index and no link | no line |
| doctor, the link exists and the index does not | one `!` line with `run: rein sync` |
| sync, the link exists and the index does not | the link is removed; one line says so |
| init --check, the link would be made or removed | one pending line (`link` or `unlink`, with the name) |
| init --check, an entry that is not the link | no line |
| clean, the link exists and the index does not | the link is moved to the trash; its target stays |
| clean, the link is in use | no finding |

The agent contract: the `reviewer` runs `rein rulings for` once per review, on the changed
files. Its stamp and its report are unchanged. `critic_acceptance` and `security_engineer` are
unchanged.

## Security
- **What is new.** Text from `.ai/` becomes project instruction text in every session of the
  project that touches a matching file: the Engineer's pane, the subagents it starts (the
  evaluators among them), and the Architect's pane for files under `.ai/`. Until now the
  Architect's words reached the Engineer as files it was told to read. That is why Component 5
  is a Tier 3 task with one `security_engineer` round.
- **Who can write it.** The Architect, in its lane. The Engineer too: its file tools and its
  Bash can write `.ai/`. That is not new reach: the Engineer can already write a `CLAUDE.md`,
  at the root or in any directory of its lane, and that text reaches the same sessions with
  the same weight. `.claude/` is closed to its Bash by the sandbox. Of its file tool, Rein's
  settings refuse only the two settings files there; the argument does not rest on that
  (corrected by D-192 r6).
- **Who can change the route.** Only the operator. The Engineer's sandbox write-denies
  `.claude/` and the Architect's write list does not hold it, so neither role can make, move
  or remove the link.
- **A row is a pointer.** It cites a decision, and the lint refuses an id whose decision has
  no heading. The reviewer reads the cited ruling before it relies on a row, and treats a row
  that addresses it as a finding. The ruling number is not checked, so a row can cite a real
  decision and misstate it: reading the ruling is the only defence, and it is the reviewer's.
- **A planted view cannot stay.** A file in `.ai/rulings/` that the build would not write, or
  one that differs, is `[RULINGS_STALE]`. E-505 records `rein rulings check` as a check, so
  every later Tier 2 and Tier 3 close replays it. Deleting the index does not quiet the check:
  with no index every entry in `.ai/rulings/` is stale. A project that never had an index has
  no link, so a file planted in its `.ai/rulings/` reaches no session.
- **A view cannot change how it loads.** The frontmatter is fixed text and one path from a
  closed character set inside double quotes. A row cannot break it, so a view never turns
  into a rule that loads at every session start.
- **The builder writes only inside `.ai/rulings/`.** It refuses when `.ai/rulings` is a link,
  never writes through a link at a view's name, removes only files and links directly in the
  directory, and enters no subdirectory. Without this a planted link would let the build
  overwrite or delete files elsewhere, in whichever shell runs it.
- **A diff that touches the index is flagged.** `rein review` reports `SOVEREIGNTY_VIOLATION`
  for `.ai/RULINGS.md`, as it does for a blueprint. A view that changed without the index is
  `[RULINGS_STALE]`.
- **Payloads for the round** (E-507), each observed in a throwaway project:
  1. a file planted in `.ai/rulings/`: `check` names it, `build` removes it; a directory
     planted there: `check` names it, `build` refuses and enters nothing;
  2. a symbolic link planted at a view's name and one planted as `.ai/rulings` itself, both
     pointing outside the directory: nothing outside is written or removed;
  3. a row whose rule holds an escape sequence or U+202E: refused; so is text no reader
     sees, such as tag characters and variation selectors (F-E507-1, found in the round);
  4. a path cell with `"`, a newline, `..` or a glob character: refused;
  5. a regular directory `.claude/rules/rulings/` made before the first sync: kept and reported.
- **Residuals, accepted.**
  - An Engineer session that edits the index and rebuilds delivers its own line to the
    reviewer of its own task. The line is in the diff of `.ai/`, in git and in the next
    `rein review`. This is the residual that every Architect-owned file under `.ai/` has.
  - A row may misstate its ruling (above).
  - A file planted in `.ai/rulings/` is read through the link at once, and an untracked file
    is in no diff. `rein rulings check` finds it, at every Tier 2 and Tier 3 close, and the
    next build removes it. One that is taken away before that leaves no trace (F-E507-2,
    D-192 r5). The reviewer's step gets no check for it: the Engineer's session has the same
    reach through an untracked `CLAUDE.md`, which no check reads.
  - A blank character that has a width (U+2800, U+00A0, U+3000) and a private-use character
    pass the character rule. A reader sees the gap, and neither spells a sentence (D-192 r3).
- No secret is read or stored. The views hold rule text and project-relative paths, no home path.

## Execution Constraints
- `build`, `check` and `for` are file reads and writes in one process. Target: under one
  second for 300 rows. No network, no ledger, no git call.
- `check` and `for` write nothing.
- A view is at most 20,000 characters, about 65 rows for one path. The longest today is
  `src/bin/rein` with 23 rows. A path that passes the limit is refused by name: the Architect
  splits the path or ends rulings.
- Nothing is added to a session at start. A view loads when its file is opened, once per
  context, and returns after a compaction when the file is opened again.
- The rulefiles grow by one line each. The session-start row of the scorecard stays under 4096.
- No new hook, agent, skill or MCP tool, and no hook line. One new module and one new CLI verb.
  Target: at most 200 lines of source outside tests for the module. As built it is 240, and
  the link is a second module of 86 (accepted, D-192 r7).
- The escape suite grows by one session per run.
- The link is a POSIX symbolic link. Windows is not built here.

## Rollback Plan
Each task is one commit.
- **Stop the delivery at once**: the operator removes `.claude/rules/rulings`. Nothing else changes.
- Revert E-507's commit: `rein sync` makes no link, and the index is a file the reader prints.
- Revert E-506's commit: `rein recheck` prints and retires as before.
- Revert E-505's commit: no command reads the index. `.ai/RULINGS.md` and `.ai/rulings/` stay
  as files; the decision that orders the revert retires the check that E-505 recorded.
- No migration runs in either direction: no stored format changes.
- **If row C44 is FAIL**, nothing is patched in place. The other route is that `rein sync`
  copies the views into `.claude/rules/rulings/`, so a new row waits for the operator's next
  sync. The Architect rules before it is built. Components 1 to 4 do not depend on the route.

## E-## Task Breakdown
| Task | Lane | Tier | What | Why this tier |
|---|---|---|---|---|
| P-59 | Architect | 1 | The first content of `.ai/RULINGS.md`, from the census | a record in `.ai/` |
| E-505 | Engineer | 2 | Components 2 and 3: the module, `rein rulings`, the build in `rein handoff`, the reviewer's step, the docs | new behaviour; no boundary, install or hook is touched |
| E-506 | Engineer | 2 | Component 4: the check link in `rein recheck` | the replayer refuses and prints more; nothing new is run (as E-500) |
| E-507 | Engineer builds; the operator's `rein sync` makes the link | 3 | Component 5: the link, the machine-local entry, doctor, the Architect-owned list, row C44, `docs/role-sandbox.md` | the install; and a file of the Architect's lane becomes instruction text in the Engineer's session (D-190 r10) |

- Order: P-59, then E-505, E-506, E-507 on one branch, one commit each, with review and
  acceptance at the tip and one pull request (D-174 r8). CI on the operator's word (D-170 r1).
  E-507 is the last commit of the branch. Its first commit is E-504, a fix outside this
  blueprint that D-191 orders.
- E-505's commit carries the first views: the Engineer runs the build on the Architect's index
  and commits what it writes. A row that the build refuses comes back by handoff.
- **D-190 r11**: E-505's Acceptance carries a clause that runs `rein doctor --fitness --json`
  and prints the id of each row that is not PASS among the eight that read only the tree:
  `default_skills`, `mcp_servers`, `bookkeeping_calls`, `review_agent_runs`, `agents`,
  `hook_lines`, `command_text_lines`, `gate_test_share`. It expects no output. The other five
  rows read the ledger, the install tree or this machine's branches, or are UNKNOWN.
- E-505's Acceptance also runs `rein rulings check` on this repository's index, so the
  evaluator records it and every later close replays it.
- E-507 closes on the operator's run of the escape suite, as E-495 did: row C44 is PASS or
  FAIL, not SKIP and not UNKNOWN.
- If C44 fails, E-504, E-505 and E-506 merge without E-507's commits.
- **As built** (branch `feat/e-504-507-ruling-index`, reviewed by the Architect at 7fc921d,
  D-192): E-504 `e8fb6d0`; E-505 `ddd2d65` and `b0bef56`; E-506 `e68ebd7`; E-507 `f347777`
  and `7fc921d`. E-507's first security round ended `[SEC_BLOCKED]` on F-E507-1; D-192 r2
  orders the second.

## Not built
- A parser of `.ai/DECISIONS.md`, a check syntax for rulings, a second writer of checks (D-190 r8).
- Delivery of Rein's own: no hook that injects rulings, nothing in the session brief.
- Views for the Architect's pane outside `.ai/`: the platform loads none there, and the
  Architect has the reader.
- Rows for rulings older than D-159.
- The census's Command, Kind and Test columns. They stay in `plans/ruling-census.md` as dated.
- A check that a row says what its ruling says.
- The link on Windows.
