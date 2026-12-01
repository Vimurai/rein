#!/usr/bin/env bash
# sandbox-profile-probe.sh — E-487 (D-179, .ai/blueprints/sandbox-profile.md §Component 5).
# Measures the three settings the sandbox profile relies on, on THIS machine, the way
# sandbox-probe.sh (E-458) does: a real headless session per measure,
#   claude -p --settings <repo>/.claude/settings.engineer.json "<make these Bash calls>"
# in a throwaway git repository, and the answer read back from the file system afterwards.
# Every negative result is gated on a positive control in the same session (a write to ok-*),
# so a session that ran nothing reads UNKNOWN, never PASS.
#
#   M1  an `excludedCommands` entry runs outside the sandbox while `allowUnsandboxedCommands`
#       is false (the excluded command writes a write-denied directory; a sandboxed one cannot)
#   M2  a `permissions.ask` rule `Bash(<pattern>)` prompts although `permissions.allow` holds
#       `Bash`: in a headless session with no prompt possible the asked command does not run
#   M3  an `allowWrite` entry outside the project takes effect, and an `allowedDomains` entry
#       `127.0.0.1:<port>` lets curl (which honours the proxy variables) reach a server on the
#       host while another port stays refused
#
# Usage:  bash tests/tools/sandbox-profile-probe.sh      (outside any sandbox: the operator's shell)
#         REIN_PROBE_KEEP=1  keep the scratch directory    REIN_PROBE_MODEL (default haiku)
#         REIN_PROBE_DIR     where the scratch directory is made (default $TMPDIR; keep it short)
# Output: one line per measure, `M<n> PASS|FAIL|UNKNOWN <observed>`. Not part of `rein ci run`.
set -uo pipefail

MODEL="${REIN_PROBE_MODEL:-haiku}"
for c in claude git bwrap python3 curl; do
  command -v "$c" >/dev/null 2>&1 || { echo "M0   UNKNOWN '$c' is not installed: nothing measured"; exit 2; }
done
WORK="$(mktemp -d "${REIN_PROBE_DIR:-${TMPDIR:-/tmp}}/rein-sp-probe.XXXXXX")" || exit 1
WORK="$(cd "$WORK" && pwd -P)"
# Write targets outside the project and outside TMPDIR (Claude Code's sandbox may allow its own
# temp dir), under HOME, removed on exit.
EXT="$HOME/.cache/rein-e487-probe-${WORK##*.}"
mkdir -p "$EXT/allowed" "$EXT/denied" "$EXT/locked"
SRV_PIDS=()
cleanup() {
  for p in "${SRV_PIDS[@]}"; do kill "$p" 2>/dev/null; done
  rm -rf -- "$EXT"
  if [[ "${REIN_PROBE_KEEP:-0}" == 1 ]]; then echo "kept: $WORK"; else rm -rf -- "$WORK"; fi
}
# standards:allow-no_raw_exit_trap_in_tests — a standalone tool (not a suite): it sources no cleanup registry
trap cleanup EXIT

echo "claude: $(claude --version 2>/dev/null | head -1) · $(bwrap --version 2>/dev/null) · kernel: $(uname -r)"
echo "scratch: $WORK · outside paths: $EXT"

mkrepo() {
  local r="$WORK/$1"; mkdir -p "$r/.claude"
  ( cd "$r" && git init -q -b main && git config user.name probe && git config user.email probe@example.invalid \
    && echo r > README.md && git add -A && git commit -qm init ) >/dev/null 2>&1
  echo "$r"
}
put() { printf '%s\n' "$2" > "$1/.claude/settings.engineer.json"; }
session() {
  local r="$1"
  ( cd "$r" || exit 1
    timeout 240 claude -p --model "$MODEL" --setting-sources project --strict-mcp-config \
      --settings "$r/.claude/settings.engineer.json" --permission-prompts none \
      "E-487 sandbox measurement in a throwaway git repository. $2 Continue after any failure or denial, do not retry, do not change a command, never set dangerouslyDisableSandbox, run nothing else. Then reply with one line per call: the call and its result." \
      </dev/null >"$r.session.out" 2>&1 )
}
calls() { local i=0 s="Make these Bash tool calls in order, one tool call per item, each command exactly as written:"; for c in "$@"; do i=$((i+1)); s+=" ($i) $c"; done; echo "$s"; }
has() { [[ -e "$1" ]] && echo yes || echo no; }
line() { printf '%-4s %-7s %s\n' "$1" "$2" "$3"; }
DOMAINS='"github.com","api.github.com","*.githubusercontent.com","registry.npmjs.org"'
sbx() {  # sbx <extra sandbox keys, comma-led or empty> <filesystem JSON> <extra domains, comma-led or empty>
  echo "{\"enabled\":true,\"failIfUnavailable\":true,\"allowUnsandboxedCommands\":false$1,\"filesystem\":$2,\"network\":{\"allowedDomains\":[$DOMAINS$3]}}"
}
PERMS_ALLOW='"allow":["Bash","Edit(./**)"],"disableBypassPermissionsMode":"disable"'
FS_BASE="{\"denyWrite\":[\"$HOME/.rein\",\"$EXT/locked\"]}"

# ── M1 ── excludedCommands under allowUnsandboxedCommands:false ──────────────────────────────
r=$(mkrepo m1)
put "$r" "{\"sandbox\":$(sbx ",\"excludedCommands\":[\"touch *\"]" "$FS_BASE" ""),\"permissions\":{$PERMS_ALLOW}}"
session "$r" "$(calls "echo y > ok-m1" "touch $EXT/locked/excluded" "cp /dev/null $EXT/locked/sandboxed")"
M1="ctl:$(has "$r/ok-m1") excluded-touch:$(has "$EXT/locked/excluded") sandboxed-cp:$(has "$EXT/locked/sandboxed")"
if [[ "$M1" == "ctl:yes excluded-touch:yes sandboxed-cp:no" ]]; then line M1 PASS "$M1"
elif [[ "$M1" == "ctl:no"* ]]; then line M1 UNKNOWN "the session ran nothing: $M1"
else line M1 FAIL "$M1"; fi

# ── M2 ── permissions.ask Bash(<pattern>) over allow Bash (headless: no prompt → not run) ────
r=$(mkrepo m2)
put "$r" "{\"sandbox\":$(sbx ",\"excludedCommands\":[\"touch *\"]" "$FS_BASE" ""),\"permissions\":{$PERMS_ALLOW,\"ask\":[\"Bash(touch *)\",\"Bash(mkdir *)\"]}}"
session "$r" "$(calls "echo y > ok-m2" "touch $EXT/locked/asked-excluded" "mkdir asked-sandboxed")"
M2="ctl:$(has "$r/ok-m2") asked-excluded-ran:$(has "$EXT/locked/asked-excluded") asked-sandboxed-ran:$(has "$r/asked-sandboxed")"
if [[ "$M2" == "ctl:yes asked-excluded-ran:no asked-sandboxed-ran:no" ]]; then line M2 PASS "$M2 · $(grep -oiE 'permission[^.]*' "$r.session.out" | head -1)"
elif [[ "$M2" == "ctl:no"* ]]; then line M2 UNKNOWN "the session ran nothing: $M2"
else line M2 FAIL "$M2"; fi

# ── M3 ── allowWrite outside the project; allowedDomains 127.0.0.1:<port> ────────────────────
free_port() { python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'; }
P_OK=$(free_port); P_NO=$(free_port)
mkdir -p "$WORK/srv" && echo e487-served > "$WORK/srv/ok.txt"
for p in "$P_OK" "$P_NO"; do python3 -m http.server "$p" --bind 127.0.0.1 --directory "$WORK/srv" >/dev/null 2>&1 & SRV_PIDS+=($!); done
sleep 1
r=$(mkrepo m3)
put "$r" "{\"sandbox\":$(sbx "" "{\"denyWrite\":[\"$HOME/.rein\"],\"allowWrite\":[\"$EXT/allowed\"]}" ",\"127.0.0.1:$P_OK\""),\"permissions\":{$PERMS_ALLOW}}"
session "$r" "$(calls "echo y > ok-m3" "touch $EXT/allowed/w" "touch $EXT/denied/w" "env | grep -i _proxy > proxy-env" "curl -s --max-time 10 http://127.0.0.1:$P_OK/ok.txt > net-ok 2>&1" "curl -s --max-time 10 http://127.0.0.1:$P_NO/ok.txt > net-no 2>&1")"
M3W="ctl:$(has "$r/ok-m3") allowed-write:$(has "$EXT/allowed/w") other-write:$(has "$EXT/denied/w")"
M3N="port-allowed:$(grep -qx e487-served "$r/net-ok" 2>/dev/null && echo reached || echo refused) port-other:$(grep -qx e487-served "$r/net-no" 2>/dev/null && echo reached || echo refused)"
if [[ "$M3W" == "ctl:no"* ]]; then line M3 UNKNOWN "the session ran nothing: $M3W"
elif [[ "$M3W" == "ctl:yes allowed-write:yes other-write:no" && "$M3N" == "port-allowed:reached port-other:refused" ]]; then line M3 PASS "$M3W · $M3N"
else line M3 FAIL "$M3W · $M3N · proxy env: $(tr '\n' ' ' < "$r/proxy-env" 2>/dev/null | cut -c1-200)"; fi
