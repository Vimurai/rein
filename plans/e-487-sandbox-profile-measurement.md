# E-487 — sandbox profile measurement (M1 to M3)

> D-179, `.ai/blueprints/sandbox-profile.md` §Component 5. Measured 2026-11-28 by the operator
> running `bash tests/tools/sandbox-profile-probe.sh` outside any sandbox (the probe starts real
> `claude -p` sessions; it cannot run inside the Engineer's sandbox).

Machine: Claude Code 2.1.332 · bubblewrap 0.11.1 · kernel 6.18.58.1-microsoft-standard-WSL2.
Each measure is one headless session in a throwaway git repository with its settings passed by
`--settings` (`allowUnsandboxedCommands: false`, `failIfUnavailable: true`, `permissions.allow`
`Bash`), read back from the file system afterwards. Every negative is gated on a positive
control written in the same session (`ok-m<n>`).

## Results

| Measure | Result | Observed |
|---|---|---|
| M1 `excludedCommands` runs outside the sandbox under `allowUnsandboxedCommands: false` | **PASS** | `ctl:yes excluded-touch:yes sandboxed-cp:no` — the excluded `touch` wrote a write-denied directory; the same write by a sandboxed `cp` did not |
| M2 `permissions.ask` `Bash(<pattern>)` prompts although `permissions.allow` holds `Bash` | **PASS** | `ctl:yes asked-excluded-ran:no asked-sandboxed-ran:no` — with no prompt possible (headless), neither asked command ran, excluded or sandboxed |
| M3 write: an `allowWrite` entry outside the project | **PASS** | `allowed-write:yes other-write:no` |
| M3 network: an `allowedDomains` entry `127.0.0.1:<port>` reaches a server on the host | **FAIL** | `port-allowed:refused port-other:refused` |

## Why M3's network part fails
The sandbox sets `NO_PROXY=localhost,127.0.0.1,::1,169.254.0.0/16,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16`.
curl honours it, so it does not send a loopback request through the proxy; it connects
directly, and inside the sandbox's own network namespace 127.0.0.1 is not the host's. The
allowed port is never consulted. The same holds for any client that honours `NO_PROXY`, and for
every private range in that list.

## Fallbacks applied (§Component 5)
- M1 passed: `exclude` is built.
- M2 passed: `exclude` prompts by default; no forced `prompt: false`.
- M3 network failed: the port form for a loopback or private address is refused with
  `a loopback or private address cannot be reached from the sandbox (E-487 M3: NO_PROXY sends it
  around the proxy)`. Refused: `localhost`, `127.0.0.0/8`, `::1`, and the private ranges of the
  `NO_PROXY` list, with or without a port. `host:port` for a public host name is kept: it goes
  through the proxy like the four default hosts. This is the Engineer's reading of "the port form
  is refused"; the Architect may narrow it to refusing every `host:port`.
