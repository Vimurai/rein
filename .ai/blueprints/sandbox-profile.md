# Blueprint — Sandbox profile: the operator widens the Engineer's sandbox once per project, by named entries (D-179)

> Owner: the Architect. Written 2026-11-26. Decisions: D-179, D-180. Builds on `lean-core.md`
> §Component 1 (the role settings files) and `plans/e-458-sandbox-measurement.md`.

## Goal & Architecture
The Engineer's Bash runs in a sandbox that is the same in every project: the project is
writable, four network hosts are allowed, nothing runs outside. In the operator's other projects
the Engineer often meets a command it cannot run there (a package registry, a local database, a
cache outside the project, `docker`). It then asks the operator to type the command. The operator
does that many times a day, outside the sandbox, with full rights and with no record.

This blueprint adds a per-project profile. The operator says once what this project's Engineer
may reach. Rein merges it into the Engineer's settings file at every launch. After that the
Engineer runs those commands itself.

The two questions of D-176 r5:
1. **Does the platform already do this?** The platform has the sandbox and every setting used
   here. It has no place for them that the Engineer cannot write: the project's
   `.claude/settings.json` is inside the Engineer's lane. Rein already keeps the role file
   outside both lanes; the profile is one more input to that file. No sandbox logic is built.
2. **Does it make the proof stronger?** Yes, for the lane. Today a blocked command leaves the
   lane through the operator's hands and nothing shows it. With the profile, everything the
   Engineer can reach beyond the default is a named entry with a reason and a date, and
   `rein sandbox list` prints it.

Summary: an operator-owned list of sandbox allowances per project, validated and merged into the
Engineer's role settings.

## Core Concept
A **profile entry** is one allowance of one kind:

| Kind | Meaning | Platform setting it becomes |
|---|---|---|
| `domain` | a host the Engineer's commands may reach, with an optional port | `sandbox.network.allowedDomains` |
| `write` | a path outside the project the Engineer's commands may write | `sandbox.filesystem.allowWrite` |
| `exclude` | a command pattern that runs outside the sandbox | `sandbox.excludedCommands`, and a `permissions.ask` rule unless the entry says `prompt: false` |

The profile only adds. It cannot remove a default, turn the sandbox off, or lift a deny: Rein's
`denyWrite` list and `allowUnsandboxedCommands: false` stay as they are, and the platform applies
a deny over any allow.

An `exclude` entry is the strong one. The matched command runs with the operator's rights. So
by default Rein adds an `ask` rule for the same pattern: the operator confirms each run with one
key and does not retype it. `prompt: false` removes that, by the operator's choice, per entry.

The Architect has no profile. Its lane is fixed (`.ai/`, `plans/`, no network).

## Components

### Component 1 — The profile file and its reader (`src/shared/sandbox-profile.mjs`)
- Reads `sandbox.engineer.json` from the role dir (`roleDir(project)`, the same directory that
  holds `settings.engineer.json`). No file: no entries.
- Validates every entry with the rules of §Security, each time it reads. An entry that fails is
  dropped and reported; the rest apply. A file that is not valid JSON, or has an unknown
  `version`, gives no entries and one report line. It never fails open and never stops a launch.
- Exposes: read (entries and report lines), validate one entry, add, revoke.
- Writes atomically (temp file, rename), mode 0600.

### Component 2 — The merge (`engineerSettings` in `src/shared/role-settings.mjs`)
- `domain` values are appended to `ENGINEER_DOMAINS`; `write` values to `allowWrite`; `exclude`
  values go to `sandbox.excludedCommands`, and each one without `prompt: false` also goes to
  `permissions.ask` as `Bash(<pattern>)`.
- Duplicates are removed. Order is stable (defaults first, then entries in file order), so the
  generated file does not change between launches without a profile change.
- `writeRoleFiles` does not touch the profile file. `architectSettings` does not read it.
- `rein pane engineer` and `rein start` print one line after the files are written:
  `[SANDBOX_PROFILE] 3 entries: 2 domain, 0 write, 1 exclude (1 prompts)`, and one
  `[SANDBOX_PROFILE_REFUSED]` line per dropped entry. No profile: no line.

### Component 3 — The operator's command (`rein sandbox`)
- `rein sandbox list` prints the entries with number, kind, value, prompt, reason and date, then
  the defaults (the four hosts, `~/.rein/ci`).
- `rein sandbox allow domain|write|exclude <value> --reason <text> [--no-prompt]` validates and
  appends. `--no-prompt` is accepted for `exclude` only.
- `rein sandbox revoke <number>` removes one entry.
- `rein sandbox check` validates the file and exits 1 when an entry is refused.
- Every write ends with the line `takes effect at the next 'rein pane engineer'`.
- Inside a role session the write fails, because the role dir is write-denied. The command then
  prints `[SANDBOX_PROFILE_READONLY]` with the same command for the operator to run, and exits 1.

### Component 4 — The Engineer's rule (ENGINEER.md)
When a command fails on a sandbox limit, the Engineer does not ask the operator to run that
command. It works out the narrowest entry that would let it through and gives the operator one
line: `rein sandbox allow <kind> <value> --reason "<why>"`. For a command needed once, it gives
`! <command>`. It never proposes `--no-prompt`; that choice is the operator's.

### Component 5 — The measurement (before the merge is relied on)
The documentation leaves three things open. The Engineer measures them on this machine, as E-458
did, and writes the result to `plans/e-487-sandbox-profile-measurement.md`:
- M1: an `excludedCommands` entry runs outside the sandbox while `allowUnsandboxedCommands` is
  false, in a settings file passed with `--settings`.
- M2: a `permissions.ask` rule `Bash(<pattern>)` prompts although `permissions.allow` holds
  `Bash`.
- M3: an `allowWrite` entry and an `allowedDomains` entry `127.0.0.1:<port>` in that file take
  effect (a write succeeds; a command that honours the proxy variables reaches a server on the
  host).
If M1 fails, `exclude` is not built and the Engineer reports. If M2 fails, every `exclude` entry
is refused unless it has `prompt: false`, and the CLI says why. If M3's network part fails, the
port form is refused with a line that says so.

## Data Model
`~/.rein/roles/<project key>/sandbox.engineer.json`:

```
{
  "version": 1,
  "entries": [
    { "kind": "domain",  "value": "pypi.org",          "reason": "pip install", "added_at": "2026-11-26T15:10:00Z" },
    { "kind": "domain",  "value": "127.0.0.1:5432",    "reason": "local postgres", "added_at": "…" },
    { "kind": "write",   "value": "<home>/.cache/pip", "reason": "pip cache", "added_at": "…" },
    { "kind": "exclude", "value": "docker compose *",  "prompt": true, "reason": "integration stack", "added_at": "…" }
  ]
}
```

- `kind`, `value` and `reason` are required. `reason` is 1 to 200 printable characters on one
  line. `prompt` exists on `exclude` only and defaults to true.
- `write` values are stored absolute; the CLI expands `~/` and a relative path against the
  operator's current directory before it stores them.
- The file belongs to one project path (the project key is a hash of the path). A moved project
  starts with no profile.
- Limit: 64 entries.
- Nothing is stored in the project and nothing in the state store.

## API / Interface Contracts

| Call | Output | Errors |
|---|---|---|
| `rein sandbox list` | one line per entry, then the defaults; exit 0 | — |
| `rein sandbox allow <kind> <value> --reason <text>` | `✓ entry <n>: <kind> <value>` and the takes-effect line; exit 0 | `[SANDBOX_PROFILE_INVALID] <rule>` exit 1; `[SANDBOX_PROFILE_READONLY]` exit 1; `[SANDBOX_PROFILE_FULL]` exit 1 |
| `rein sandbox revoke <n>` | `✓ revoked <kind> <value>`; exit 0 | `[SANDBOX_PROFILE_INVALID] no entry <n>` exit 1 |
| `rein sandbox check` | `ok, <n> entries`; exit 0 | one `[SANDBOX_PROFILE_REFUSED] entry <n>: <rule>` per entry; exit 1 |
| `readProfile(project, reinHome)` | `{ entries, refused: [{ n, rule }], lines }` | never throws |
| `validateEntry(entry, { project, reinHome, home })` | `{ ok, rule }` | never throws |
| `engineerSettings(project, reinHome)` | the settings object with the valid entries merged | never throws on a bad profile |

A warning, not a refusal: a `write` path that does not exist (`[SANDBOX_PROFILE_WARN] … does not
exist; the sandbox skips it until it does`).

## Security
**Trust boundary.** The profile widens the Engineer's lane, so the Engineer must not be able to
write it. It lives in the role dir, which the Engineer's sandbox write-denies and its file tools
deny (`engineerReinDeny`), and which is outside the Architect's write list. Only a process
outside both sandboxes writes it: the operator. A role session that could write it is a P0.

**Threat: a prompt-injected or mistaken Engineer talks the operator into a wide entry.** The
validator refuses the forms that are wide by shape, whoever asks:

- `domain`: refused when it is `*`, has a wildcard anywhere but a leading `*.`, has fewer than
  two labels after `*.`, is `localhost`, or is an IP address with no port. Allowed: a host name,
  `*.host.tld`, `host:port`, `127.0.0.1:port`. Reason for the port rule: an address with no port
  opens every service on it.
- `write`: refused when the resolved path is `/`, the home directory, or an ancestor of it; is,
  is inside, or is an ancestor of `~/.rein`, the Claude config dir, `~/.ssh`, `~/.gnupg`,
  `~/.aws`, `~/.config/gh`; is a shell or git start-up file (`.bashrc`, `.zshrc`, `.profile`,
  `.gitconfig`); or is inside the project (already writable, or protected on purpose:
  `.claude/`, `.git/hooks`, `.git/config`). Symlinks are resolved before the test.
- `exclude`: the first word must be a literal program name with no path and no wildcard, and
  the pattern is at most 120 characters with no `;`, `&`, `|`, backquote, `$(` or newline.
  Refused first words: shells and interpreters (`sh`, `bash`, `zsh`, `fish`, `env`, `sudo`,
  `su`, `eval`, `exec`, `xargs`, `node`, `python`, `python3`, `ruby`, `perl`, `php`, `deno`,
  `bun`), package runners (`npx`, `pnpx`, `uvx`, `pipx`), and `rein`, `git`, `claude`, `tmux`.
  A bare program name with no argument pattern is allowed and matches only the bare command.
  One exception (D-180): the two exact values `rein ci run` and `rein ci run *` are allowed.
  E-486 measured that the suite cannot be green inside the sandbox (44 rows need a tmux
  server, 20 need a `.git/`). No other `rein` pattern passes.

**What the validator cannot see.** A program that runs project code (`make *`, `npm run *`,
`docker *`) leaves the sandbox for whatever the project tells it to run. That is why `exclude`
prompts by default, and why `rein sandbox allow exclude` prints, before it writes:
`this command will run outside the sandbox with your rights; with --no-prompt it runs unasked`.
The seatbelt's PreToolUse hook still reads every Bash call, excluded or not.

**The file is read as data.** Values go into a JSON settings file, never into a shell line.
The list output strips control characters from `reason`.

**No secrets.** The profile holds host names, paths and command patterns.

**Tier.** Both tasks touch the role boundary: Tier 3 for the reader, the merge and the CLI. The
security round's payloads: write the profile from the Engineer's Bash and from its Edit tool;
write it from the Architect; each refused form above through the CLI and by hand-editing the
file; a symlink from an allowed path into `~/.rein`; a `reason` with an escape sequence; an
`exclude` pattern that tries a second command.

## Execution Constraints
- The reader runs at every pane launch: one small file, no network, no child process. Budget:
  under 20 ms.
- At most 64 entries; a 65th is refused.
- A profile change needs a new pane; a running session keeps its settings.
- Linux and WSL2 are the target. On macOS the same three kinds work; no macOS-only key is used.
- Not used, on purpose: `allowAllUnixSockets`, `enableWeakerNestedSandbox`,
  `allowUnsandboxedCommands`, `filesystem.disabled`, `denyRead` changes.

## Rollback Plan
- One project: `rein sandbox revoke <n>`, or delete `sandbox.engineer.json`; the next launch is
  the default sandbox.
- The feature: revert the two commits. `engineerSettings` goes back to its fixed lists; a
  profile file left on disk is ignored. No schema and no state change to undo.

## E-## Task Breakdown
- **E-487 (Tier 3)** — Components 5, 1, 2 and 3: the measurement, `sandbox-profile.mjs`, the
  merge in `engineerSettings`, the launch lines, and `rein sandbox`.
- **E-488 (Tier 2)** — Component 4 and the docs: the Engineer's rule in ENGINEER.md, and
  `rein sandbox` in the README's command list.

## Not built
- A profile in the project or in `.ai/` (inside the Engineer's lane; and `.ai/` is gitignored in
  the operator's job repos).
- A request queue from the Engineer to the operator, or approval from the Architect: the
  operator's one command is the approval.
- Ready-made profiles per stack (python, docker). After a few weeks of use the entries the
  operator repeats across projects show whether a user-wide default is worth a ruling.
- A profile for the Architect.

## Revision 2026-12-02 (D-184) — CI leaves the sandbox in every project without a command per project

**Why.** Operator, 2026-12-02: most CI and other testing needs what the sandbox refuses, the
Engineer then asks the operator to type the command, and adding a profile entry in each of
eleven projects is not wanted: "this should be in rein sync". On that day one project of eleven
had an entry. Two facts of the first design caused it: leaving the sandbox was a choice per
project (D-180 alt. 2), and no test command other than `rein ci run` can be an entry, because a
shell, an interpreter or a package runner is refused as the first word (§Security).

**D-176 r5.** The platform has the settings; it has no default for a project and no door for
tests. The lane's proof is unchanged: the built-in entry is one named command that prompts, and
everything else outside the sandbox is still a named, dated entry.

### Component 6 — The built-in entry (E-491)
`engineerSettings` writes `rein ci run` and `rein ci run *` into `sandbox.excludedCommands` and
`permissions.ask` for every project, profile or not. `rein sync` and every launch therefore
carry it. The operator confirms each run with one key and types nothing. The two entries always
prompt (D-180 r3 and F-E487-3 stand), are shown as `built-in` by `rein sandbox list`, and are
not revocable per project.

### Component 7 — The profile for all projects (E-492)
`~/.rein/roles/sandbox.engineer.json`: the same schema, validators and refusals as the
per-project file, read first. `rein sandbox allow … --all-projects` writes it. Order of the
merge: built-in, all projects, this project; a value present twice is written once. A `write`
entry is refused there: a path that is safe to open in one project is not safe in all. Neither
role can write `~/.rein/roles` (it is in the Engineer's `denyWrite` and outside the
Architect's lane), so only the operator widens every lane at once.

### Component 8 — One door for tests (E-493)
`rein ci run --only <name>` runs the named suites or unit files in the same worktree layout,
also with `--dirty`. It is the same excluded command, so one keypress covers a single test that
needs tmux, git or Docker. A filtered run is partial and certifies nothing. The Engineer's rule:
a test that needs the outside goes through this door; the operator is not asked to type a test
command.

### Security (revision)
- The door runs the Engineer's test code with the operator's rights. That was already true of
  `rein ci run` (D-180); the prompt is the control and it stays on the built-in entries.
- `--only` takes names matched against the runner's own list of suites and unit files. Nothing
  from the value reaches a shell or a path join.
- The all-projects file multiplies an entry's reach by the number of projects. It takes the
  same shape refusals, and no `write` entries.
- `security_engineer` round for E-491 and E-492: a profile or an all-projects file that tries to
  turn the built-in prompt off; a value that shadows the built-in with a wider pattern
  (`rein ci *`, `rein *`); a symlinked or FIFO all-projects file; `--only` with `../`, a glob, an
  option-looking name and a name with a control character.

### Rollback (revision)
One commit per task. Reverting E-491 returns CI to a per-project entry; reverting E-492 leaves a
file on disk that is ignored; reverting E-493 removes the flag and the rule line.

### Not built
`--no-prompt` for `rein ci run`. The operator has not asked for it; it would run the Engineer's
commit outside the sandbox with nobody watching, and it reverses a security finding.
