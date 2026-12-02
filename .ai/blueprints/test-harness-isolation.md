# Test Harness Isolation Blueprint

## Goal & Architecture
Ensures that the E2E test harness (`tests/run.sh`) no longer pollutes the git working tree by leaving `.mcp.json` modified. This isolates test configuration from production configuration.

## Core Concept
Use a dedicated configuration file (`.mcp.test.json`) for the test harness and point the tests to it, completely ignoring the production `.mcp.json`.

## Components
1. **Test Config Generator**: A script or setup step in `run.sh` that dynamically generates `.mcp.test.json` based on the current `.mcp.json` but with sandbox paths.
2. **Environment Overrides**: Modifying the test invocation environment to use `MCP_CONFIG_PATH=.mcp.test.json`.
3. **Cleanup Trap**: A bash trap that ensures the temporary test config is deleted and any temporary directories are removed upon test exit.

## Data Model
`mcp_config.json` schema remains identical, just saved to a separate ephemeral path during testing.

## API / Interface Contracts
- Environment variable `MCP_CONFIG_PATH` is respected by all MCP loaders.

## Security
No security impact. Test isolation prevents accidental production mutations.

## Execution Constraints
The teardown trap must execute regardless of whether the test exits successfully, fails, or is interrupted (SIGINT/SIGTERM).

## Rollback Plan
Revert the test harness changes to point back to the hardcoded `.mcp.json` modification logic if dynamic test config fails.

## E-## Task Breakdown
- **E-156**: Implement `.mcp.test.json` generation and isolated config loading in `tests/run.sh`.
- **E-157**: Add robust bash trap cleanup logic to remove test artifacts.

> The sections below are rationale and harness design. The rules themselves have one copy, in
> `src/claude/rules/test-harness.md` (installed as `.claude/rules/test-harness.md`; D-082 r5).
> Each section names the rule number it explains.

## Environment Dependence (D-061 §4, 2026-09-09) → rule 1, E-236
Three tests in the D-059/D-060 sprint passed on a developer Mac and failed on CI: a mirror byte-identity check, an unpruned `node_modules` corpus scan, and an assertion that assumed an ambient tmux server.

## Performance Budgets Are Host-Relative (D-062 §2, 2026-09-09) → rule 2, E-239
Absolute wall-clock budgets ("under 200ms") are true only on the reference machine: a bare `node` spawn alone costs about 197ms on some developer hosts while CI passes. The rule was reconciled by D-137 r5 and D-138 r2 (2026-10-30); the defaults are k=2 and slack=50ms, declared beside the budget. A bound that holds only on CI is not a bound, which is why a `CI=true`-only absolute is a finding. Suite timeouts as hang detectors: D-138 r3. This is environment dependence extended from "what the machine has" to "how fast it is". Rollback `REIN_PERF_ABSOLUTE=1`.

## Leaked External State — the Third Environment Dependence (D-063 §2, 2026-09-09) → rule 3, E-240
Three varieties stand together: what the machine has (E-236), how fast it is (E-239; the baseline includes the assertion's own instrument, D-063 §1), and what a previous run left behind. The `rein start` suites leaked 50 tmux servers on one machine because the socket name used `$$` and a failing assertion skipped the cleanup line: leaks happened only when something was already wrong. Harness design: `tests/run.sh` snapshots and diffs the known external-state kinds (test-prefixed tmux servers, sandbox-named processes, `.ai/` lock dirs, harness temp dirs), reports `LEAKED n <kind>` per suite and offers `--sweep` locally. It matches only by test prefix or sandbox name, never by age or count. Rollback `REIN_TEST_NO_SWEEP=1`.

## Trap Chaining (D-064 §1, 2026-09-10) → rule 4, E-241
A suite that installed `trap … EXIT` after sourcing `assert.sh` replaced the `register_cleanup` handler, so 46 suites self-cleaned only through the runner sweep. Harness design: `assert.sh` shadows `trap` for `EXIT` only. The command is appended to the cleanup registry and never replaces it; other signals and argument shapes go to `builtin trap`; handlers run LIFO, each in its own subshell; `CLEANUP n handlers` is printed on exit. The sweep remains the backstop and `LEAKED 0` on the full run is the acceptance evidence. Rollback `REIN_TEST_NO_TRAP_CHAIN=1`.

## The Scan That Never Ran — Variety #5 (D-067 §5, 2026-09-10) → rule 5, E-251
Three rule-scanning suites built their corpus with `find` over roots that E-244 stopped provisioning. `find` exited non-zero, the corpus came back empty, and the suites would have reported "no violations" indefinitely; only their own file-count assertions caught it. `corpus_or_fail` fails when a root is missing or the count is below the minimum, and prints the count every run.

## The Sixth Variety: the Instrument Recorded the Test (D-070, 2026-09-11) → rule 6, E-257
The five varieties above are all "the test measured something else". The sixth is the inverse:
the production instrument measured the tests. Every MCP call the bash suite made was
telemetered by the global interceptor (E-153) into the operator's `~/.rein/telemetry.sqlite`,
because E-159 isolation redirected `.ai/` but never the telemetry path. On 2026-09-11 the
meta_analyst found 47,391 of 51,382 in-window rows on four test-run days, 4,864 single-use
`project_hash` values (temp-dir fixtures), 1,659 of 1,729 `task_velocity` rows carrying fixture
ids `E-1`/`E-2`/`E-3`, and `patch_file`'s "56% error rate" resting on 1,920 fixture calls and
zero live ones. Two `rein-insights` reports (2026-08-04, 2026-09-10) had read fixtures as operator
behaviour and recommended skills for them. The operator's store was reset once, with a dated
backup, by an explicit command: no silent purge and no heuristic row tagging.

## Inherited Launch Variables — Environment Dependence, Shape #4 (D-071 §4, 2026-09-13) → rule 7, E-264
Three consecutive tasks lost assertions to variables the suite inherited from the tmux pane it
ran in, each time failing in the direction that looks like a product bug. `rein pane <role>`
exports `REIN_PANE_ROLE`, which `hooks/pre-commit.sh` ranks above `REIN_CALLER_ROLE` and
`hooks/session-start.sh` above its positional argument. That is deliberate and correct (it is
the D-054 per-pane binding), so `git_lane_test` run from a bound pane lost its entire Architect
lane (22 failures) and `role_token_test` minted the wrong token while its own "a token was
minted" assertion still passed (E-248). The Rein shell exports `REIN_WORKSPACE`, which
`isFrameworkClone()` consults before the `package.json` fallback, so every E-249 gate fixture
read as "not the framework clone" and the gate never fired. This is variety #1 in a new shape:
what the machine has is an exported variable that outranks the test's own inputs, and the
remedy is neither supply nor skip but strip.

Design notes:
- The per-suite `env -u` sites (`role_token_test`, `git_lane_test`, `booted_build_test`) were
  retired, each keeping one explicit non-vacuity assertion that the variable is absent when its
  hook runs. A rule rediscovered per suite is folklore, not a rule.
- No dead entries: a test asserts every `LAUNCH_VARS` entry is referenced by `hooks/` or `src/`.
- The hooks are not taught to ignore launch variables under a test flag. That would test a
  path production never takes (E-244's "filter the roots" mistake in a new place).
- Rollback `REIN_TEST_KEEP_LAUNCH_ENV=1` skips the strip.

## The Fixture HOME Without a Toolchain Record — Environment Dependence, Shape #5 (D-109 §1, 2026-10-24) → rule 7b, E-345
- A hook under a fixture HOME finds its interpreters through `<home>/.rein/shared/toolchain.sh`
  (D-078 pin), else a fixed fallback dir list. A fixture HOME without the record makes the
  test depend on where this host keeps node: green with `/usr/local/bin/node`, red with node
  only in Linuxbrew (12 suites, 105 assertions, 2026-10-23).
- The helpers record the host's resolved node, python3 and git through the installer's own
  `rein_tc_write`. Extending the fallback list for a host was rejected (D-109 alt. 1).
- Host-independence proof: the affected suites pass with the pin's fallback list emptied
  (`tc_stale_tree`), the only honest "node outside the list" on a host that has node in it.

## The Operator's GitHub Token in a Lane — Leaked External State, Shape #2 (D-141 addendum r3, 2026-11-01) → rule 7c, E-408
- Lanes inherited `GH_CONFIG_DIR`, `GH_TOKEN` and `GITHUB_TOKEN`, so a suite that ran
  `rein doctor` or `rein ci hosted --check` against a GitHub-origin fixture could reach
  api.github.com as the operator (security_engineer P2-2, E-407). The network is external
  state in the D-063 sense: the test's answer depends on the host's login, and the test can
  act on the operator's account.
- The scrub sits where the lane isolates HOME and `AI_TELEMETRY_DB_PATH`. The stub to reuse is
  the one of the E-407 hosted-ci tests.
- The guard proves the scrub; it does not police the operator's shell. The planted-token test
  therefore plants past the scrub (a lane hook or an env file the lane sources), not in the
  launching shell.
