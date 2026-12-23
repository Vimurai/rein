# Commands

The `rein` CLI owns the ledger and the bookkeeping; planning and building happen inside the two
Claude Code panes. `rein help` prints every command with its flags.

## Set up and keep healthy

| Command | What it does |
| :--- | :--- |
| `rein install` | Install the Claude Code configuration, build the `rein` plugin and add its marketplace. `bash install-rein.sh` runs it for you. |
| `rein init [--check]` | Create `.ai/` in a project or upgrade it; enable the plugin there; write the role settings files. `--check` is a dry run; where `.claude` or `.claude/rules` is a link, it reads and writes nothing behind it and prints a `not checked` line for it; a link inside `.claude` is not checked either and is counted on one line, and the report carries no control byte. |
| `rein sync` | Refresh the rulefiles, `.mcp.json`, `.claude/settings.json`, the rules and the git hooks; enable the plugin. |
| `rein doctor [--json] [--repair] [--env] [--compliance]` | Diagnose the install and the project; every `✗` names its fix. |
| `rein doctor --fitness [--json]` | The lean-core scorecard: one row per measure with its value, target and PASS, FAIL or UNKNOWN. |

## Run the two panes

| Command | What it does |
| :--- | :--- |
| `rein start [--status\|--kill\|--detach\|--dry-run\|--account <name>]` | Build or reattach the project's tmux session: Engineer left, Architect right. Idempotent. |
| `rein pane <architect\|engineer>` | Launch Claude Code in this pane, bound to the role and its sandbox. |

## Keep the books

| Command | What it does |
| :--- | :--- |
| `rein add-task [--tier N] [--prefix E\|P] <description>` | Add a task from the shell. The description needs an `Acceptance:` clause. |
| `rein done <id> --summary <text>` | Close a task through the completion gates; write the LOG line; rebuild the digest. Exit 1 names the missing stamp. |
| `rein handoff --to architect\|engineer --file <entry>` | Write the `## Handoff — <time> UTC` heading and `**From**` line, append the entry to `.ai/COMM.md`, run `rein archive`, commit the `.ai/` changes, print the wake line. Where `.ai/COMM.md` is gitignored, nothing is committed: the wake line says `not committed` and a `[COMM_LOCAL]` note follows (D-175). An entry with its own `## Handoff` line is refused (`[HANDOFF_HEADING]`). `--to engineer` also runs `rein rulings build`: the index and its views ride the commit, and what `rein rulings check` finds is printed, never a refusal. |
| `rein decide --file <entry>` | Number the entry `D-###` and append it to `.ai/DECISIONS.md`. |
| `rein review <1\|2\|3> [--base <ref>]` | The deterministic checks on the diff and the agents to dispatch for the tier ([Review by tier](gates-and-review.md)). Tier 2 and 3 also run `rein recheck` and print its lines. |
| `rein recheck [--json]` | Run the recorded acceptance checks of every DONE task at HEAD; record `CHECKS_PASS` or `CHECKS_FAIL` for HEAD (nothing on a dirty tree). Exit 0 all hold, 1 a check is broken, 2 bad arguments ([Acceptance replay](gates-and-review.md#acceptance-replay)). |
| `rein recheck --list` | Print the live checks, `<id> \| <expect> \| <command>`, and run nothing. Exit 0. |
| `rein recheck --retire <task>#<n> --by <D-###\|E-###\|P-##> --reason <text>` | End one check on purpose. Exit 1 on `[RETIRE_UNKNOWN]` (the `--by` is not a decision or a task) or `[CHECK_UNKNOWN]` (the id is not live), or `[CHECK_RULING]` (the check states a standing ruling, which only a decision ends). |
| `rein rulings build` | Write one rule file per governed path of `.ai/RULINGS.md` to `.ai/rulings/`, and remove every other file there. Exit 1 on a malformed index (`[RULINGS_INVALID]`); nothing is written then ([Standing rulings](gates-and-review.md#standing-rulings)). |
| `rein rulings check` | Write nothing; exit 1 on `[RULINGS_INVALID]`, `[RULINGS_STALE]` (a view differs: run the build), `[RULINGS_PATH]` (a governed file is gone) or `[RULINGS_ENDED]` (an ended ruling still has a row). |
| `rein rulings for <path>…` | Print the standing rulings that cover the given files, `<ruling> \| <rule> \| <paths> \| <checks>`. |
| `rein task show <id>` | Print one task, open or closed. |
| `rein archive [--logs]` | Move old handoffs and dated sections to `.ai/archive/`; `--logs` also moves `LOG.md` and `SESSION.md`. |
| `rein digest build\|check` | Rebuild `.ai/DIGEST.md`, or exit 1 with `[DIGEST_STALE]` when it is out of date. |
| `rein state import [--dry-run]` | Bring this machine's index up to what git tracks. |

## Test

| Command | What it does |
| :--- | :--- |
| `rein ci run [--ref <sha>]` | Test a committed sha in a clean worktree under a throwaway `HOME`; exit 0 PASS, 1 FAIL, 2 ERROR. |
| `rein ci status\|list\|log` | Read the recorded runs. See [CI](ci.md). |

## Outside the lean core

These are left as they were (D-170 r7) and are not part of the lean-core keep list:

| Command | What it does |
| :--- | :--- |
| `rein task claim\|release\|claims`, `rein team add\|show`, `rein trunk`, `rein state migrate` | Team mode: [Team mode](team-mode.md). |
| `rein ci hosted\|budget` | The hosted check and the test budget: [CI](ci.md). |
| `rein release stage\|manifest\|sign\|verify` | Building and verifying a signed release: [App contract](app-contract.md). |
| `rein account list\|add\|remove\|sync` | Extra Claude Code accounts: [Accounts](accounts.md). |
| `rein clean [--apply] [--restore <date>]` | List, then move to a dated trash, what older versions left behind. |
| `rein task done <id>` | The older form of `rein done`, through the same gates. |
| `rein uninstall`, `rein version` | Remove `~/.rein`; print the version. |
