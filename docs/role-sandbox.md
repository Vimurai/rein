# The role sandbox

The boundary between the Architect and the Engineer is a Claude Code settings file per role,
with Claude Code's sandbox on. The model cannot talk its way past it: a write outside the lane
fails with a read-only file system error, whatever the command looks like. The rulings are
D-169 r3, D-170 r10 and D-172 r2; the measurements behind them are in
[`plans/e-458-sandbox-measurement.md`](../plans/e-458-sandbox-measurement.md).

**Measured on Linux and WSL2 only** (Claude Code 2.1.331, bubblewrap 0.11.1, WSL2 kernel 6.18).
macOS is not measured: Claude Code's macOS sandbox is a different mechanism, and no claim on
this page has been checked there.

## What each role may do

| | Architect | Engineer |
| :--- | :--- | :--- |
| File tools (`Write`, `Edit`) | `.ai/**` and `plans/**` only (`dontAsk` plus two allow rules) | the project |
| Working directory | `<project>/.ai` | the project root |
| Bash writes | `.ai/`, `plans/` and `.git` (to commit); nothing else, the project root included | the project; not `~/.rein` (but its CI logs), not the project's `.claude/` |
| Branch | commits on the current branch; `.git/HEAD` is denied, so it cannot switch | free |
| Network | none | `github.com`, `api.github.com`, `*.githubusercontent.com`, `registry.npmjs.org` |
| MCP | the state server only (`--strict-mcp-config`) | the project's `.mcp.json` |

Both roles: the sandbox is required (`failIfUnavailable`), a command never retries outside it
(`allowUnsandboxedCommands: false`), and bypass and auto modes are disabled.

**Why the Architect starts in `.ai/`** (D-172 r2). Claude Code's sandbox always makes the
working directory writable. Started at the project root, the Architect's Bash could create a new
top-level file — an `.npmrc`, a `conftest.py`, a `.pnpmfile.cjs` — that the Engineer's tools then
load and run with the Engineer's rights (the lean-core security round, F3). Started in `.ai/`,
the working directory is its own lane, the project root is read-only to it with no deny list, and
such a file cannot be made. A session started there reads no project `.claude/settings.json`, so
the Architect's role file carries what it needs from it: the seatbelt's hook
and the session env; `rein pane` loads the rein plugin with `--plugin-dir`, and the state server
and the session hook find the project root one level up. In Bash the Architect gives paths
absolute, or `cd ..` first in the same command.

## Where the files are

`rein init`, `rein pane` and `rein start` write the files under
`~/.rein/roles/<project>-<hash>/`: `settings.architect.json`, `settings.engineer.json` and
`mcp.architect.json`. They are regenerated on every launch. Neither role can edit them: the
Engineer's sandbox denies `~/.rein`, and it is outside the Architect's write list.

The Engineer's file always holds two built-in entries, `rein ci run` and `rein ci run *`, in
`sandbox.excludedCommands` and `permissions.ask` (D-184): CI runs outside the sandbox in every
project, after one keypress from you. They always prompt, `rein sandbox list` shows them as
`built-in`, and `rein sandbox revoke` refuses them.

Your other widenings are entries in two files, both written only by you with
`rein sandbox allow <kind> <value> --reason <why>`, read at every launch and merged in this
order: built-in, all projects, this project; a value present twice is written once.

- `~/.rein/roles/<project>-<hash>/sandbox.engineer.json` holds this project's entries.
- `~/.rein/roles/sandbox.engineer.json` holds the entries for all projects: add one with
  `rein sandbox allow domain|exclude <value> --reason <why> --all-projects`, remove one with
  `rein sandbox revoke --all-projects <n>`. It takes the same checks as the project file, and no
  `write` entry: a path that is safe to open in one project is not safe in all. A bad file
  (not JSON, a symlink, not a regular file) is dropped with one `[SANDBOX_PROFILE_REFUSED]`
  line and never stops a launch.

`rein sandbox list` prints every entry with its origin: `built-in`, `all projects` or
`this project`.

An `exclude` entry may not start with a program that runs whatever it is given: a shell, an
interpreter, a wrapper such as `timeout`, `rein` (except the two built-in values), or a Windows
shell or launcher a WSL2 interop call reaches (`cmd`, `powershell`, `wsl`, `mshta`, …). The check
folds the first word (D-185): `BASH`, `bash.exe` and `python3.12` are refused like `bash` and
`python`, and so is any listed name followed by a digit, `.` or `-` (`php-cgi`,
`python3-config`). The first word holds only ASCII letters, digits, `.`, `_`, `+` and `-`
(D-186). The entry is stored as you typed it. The list is closed: the controls are that you type
each entry and that it prompts at each run.

`rein pane <role>` passes the file to `claude --settings`. `rein pane` and `rein start` both
refuse to start when the sandbox is unavailable (`[SANDBOX_MISSING]`, exit 2).

## The ruling link

The Architect's index of standing rulings, `.ai/RULINGS.md`, reaches a session as path-scoped
rules (D-191): `rein rulings build` writes them to `.ai/rulings/`, and one relative link,
`.claude/rules/rulings` → `../../.ai/rulings`, puts them where Claude Code looks. So text from the
Architect's lane becomes project instructions in every session that opens a governed file.

- **Only you make, move or remove the link**, with `rein sync` or `rein init` in your own
  terminal. The Engineer's sandbox denies `.claude/` and the Architect's write list does not hold
  it. It exists only where `.ai/RULINGS.md` does; `rein sync` removes it when the index is gone.
- An entry of that name that is not this link is kept and reported, never replaced.
- The link is on `machine-local.list`: ignored, and refused at commit.
- `rein rulings check` fails on any file in `.ai/rulings/` that the index does not produce, so a
  planted rule does not stay. To stop the delivery at once, remove the link.
- The Architect's pane starts in `.ai/`, so only files under `.ai/` load rulings there; it reads
  the others with `rein rulings for <path>`.

**Residual**: an Engineer session can write `.ai/`, so it can edit the index and rebuild. The
edit shows in git and as `SOVEREIGNTY_VIOLATION` in `rein review` (T-RULINGINDEX-001).

## What git checks as well

The sandbox stops writes, but git plumbing can record a path without writing it. Two hooks check
the content of a commit:

- **pre-commit** refuses an Architect commit outside its lane.
- **pre-push** refuses a pushed commit that changes a path outside `.ai/` and `plans/` unless the
  Engineer's lane ledger recorded it (the post-commit hook writes the ledger). There is no skip
  variable.

### A commit made on GitHub: `[ARCH_LANE_COMMIT]` at push

A commit made on GitHub never passed through the post-commit hook, so it isn't in the ledger.
That includes a pull request merged in the web UI and a Dependabot update. When you push a new
branch cut from a main that holds one, pre-push refuses it:

```
[ARCH_LANE_COMMIT] a86d100 "chore(deps): bump …" changes .github/workflows/… but was not committed in the Engineer's lane — refused.
```

Before you record it, check that the commit really is on the remote's main. A local
`origin/main` ref doesn't prove it: anything that can write `.git` can move that ref. Ask the
remote, then check ancestry against the sha it returns:

```bash
git fetch origin main                                      # brings the remote commit objects in
git ls-remote origin main                                  # <remote-sha>  refs/heads/main
git merge-base --is-ancestor <commit> <remote-sha> && echo on-main
node ~/.rein/shared/lane-ledger.mjs trust --root . <commit>  # record it by hand
```

Run these in the Engineer's pane or your own terminal. The Architect's pane can't write the
ledger, so `trust` exits 1 there. Then push again. Trust a commit only after this check
(D-174 r28). Nothing trusts one automatically.

## Requirements

- **Linux and WSL2**: `bubblewrap` and `socat`, and user namespaces that work.
  `rein doctor` prints `✓ sandbox available` or `✗ [SANDBOX_MISSING]` with the install line for
  your distribution (for example `sudo apt-get install -y bubblewrap socat`).
- **macOS**: not measured. Claude Code uses the built-in `sandbox-exec` there, and `rein doctor`
  does not check it; nothing on this page has been observed on macOS.
- Native Windows is not a target; use WSL2.

## Known limits

- **`plans/` and `.ai/` are the Architect's, and they are inside the project (residual F8,
  accepted in D-172 addendum 1).** A tool that loads code from a directory it walks runs what the
  Architect wrote there, with the Engineer's rights. The probe that found it: the Architect wrote
  `plans/zz.test.mjs`, and `node --test` run at the project root collected it and wrote `src/`.
  jest, vitest and mocha defaults and pytest (`plans/conftest.py`) collect the same way. So:
  - **point a test runner at its test directories** (`node --test tests/`, `pytest tests/`, a
    `testMatch` or `roots` that names them), not at the project root's default discovery;
  - read the `[LANE_CODE]` line when you see it. The Engineer's session start and `rein handoff`
    print it with every file under `.ai/` and `plans/`, tracked or not, whose extension is not one
    of `.md .json .txt .yml .yaml .tsv .sqlite .log` (sqlite's `-wal` and `-shm` count as
    records). It is a notice, not a block: open the files it names before running a tool over
    the tree.
- **The seatbelt is advice.** `hooks/pre-tool-use.sh` asks before three kinds of Bash command (a
  recursive `rm` of home, root or the project root, a download piped into a shell, a secret in
  the command). It is not a boundary and gets no new spellings: a miss is a miss. E-463 removed
  the command gate it replaced, with its tables and role token.
- The Engineer cannot write the project's `.claude/`, so run `rein sync` from your own terminal,
  not from the Engineer pane.

The escape suite, `tests/suites/sandbox_escape_test.sh`, runs real sessions against these files
and checks each guarantee.
