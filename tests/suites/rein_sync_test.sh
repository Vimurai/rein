#!/usr/bin/env bash
# REIN_SUITE_TIMEOUT=512   (E-401, D-138 r3: 3x the slowest green hosted run — 93 s Linux / 170 s macOS, CENSUS_SUITE ms over 10 main CI runs 41145231705..42041035881, 2026-11-06)
# rein_sync_test.sh — `rein sync`: every step runs (E-247, D-067 §1), and what it prunes, mirrors
# and regenerates (sync_prune, path_rules, mcp_doc_sync, registry_sync, mcp, skill_prune
# sections, merged in E-302; E-467 retired the memory_palace_sync section with the palace).
#
# E-247 — every step of `rein sync` actually runs.
#
# THE BUG THIS SUITE EXISTS FOR. E-217 added an early `return 0` to do_sync to fix its exit
# status — the function used to return whatever ran last, and a stray 128 from a
# `git rev-parse` in a non-git directory made a clean sync look like a failure. The return
# was placed BEFORE the second half of the function, so from that commit onward:
#
#   install_git_hooks, _upgrade_legacy_git_hooks, _regenerate_mcp_docs,
#   _regenerate_blueprints_index, _wal_checkpoint_state_db, _generate_repo_map,
#   _generate_memory_palace, _ensure_generated_gitignore and _report_policy_staleness
#   (E-467 retired _generate_repo_map and _generate_memory_palace)
#
# never ran, and `rein sync` never printed "Done." Nine ruled features were silently lost, for
# weeks, in a command run reflexively after every pull. Nothing failed. That is the whole
# difficulty: dead code does not raise anything, and the only visible symptom was a missing
# final line that nobody was checking for.
#
# WHY THE TEST IS SHAPED THIS WAY. Asserting "the source contains install_git_hooks" would
# have passed throughout the entire outage — the call was always there, just unreachable. So
# every assertion below reads the OUTPUT OF A REAL SYNC in a temp project. A step is proven
# to have run only by the marker it prints.
#
# A first restore attempt made `rein sync` EXIT 1 under `set -e` (E-244, reverted), which is
# why D-067 §1 rules each step fail-open with a printed reason: a step that breaks must say
# so and let the rest finish, never abort the command or resurrect the silent-loss failure
# in a new form.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../lib/assert.sh"
source "${SCRIPT_DIR}/../lib/toolchain-fixture.sh"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
AI="${REPO_ROOT}/src/bin/rein"

echo "── Suite: rein_sync_test ─────────────────────────────────────────────"

# (E-467, D-170 r5: the REPO_MAP and Memory Palace steps are retired, so no skip variable is set.)

# D-172 r22: `rein sync` writes the role settings under ~/.rein/roles/; the syncs below that did
# not set a HOME of their own run under a scratch Rein home built from this checkout.
source "${SCRIPT_DIR}/../lib/generated-settings.sh"
_RH="$(mktemp -d)"; on_exit "rm -rf '$_RH'"; gen_rein_home "$_RH"

# A project fixture. Deliberately NOT a git repository for the default case: `rein init`
# exited 128 there until E-244, and install_git_hooks is the first step of the restored
# half — so the non-git path is the one most likely to abort the whole command again.
_proj() {
  local d; d="$(test_tmpdir e247)"
  mkdir -p "$d/.ai" "$d/.claude"
  cat > "$d/.ai/roles.json" <<'JSON'
{ "roles": { "architect": {"provider":"claude","pane_identifier":"1","model":"fable"},
             "engineer":  {"provider":"claude","pane_identifier":"0","model":"opus"} } }
JSON
  cp "${REPO_ROOT}/src/templates/providers.json" "$d/.ai/providers.json" 2>/dev/null || true
  printf '%s' "$d"
}

_p="$(_proj)"
_out="$( cd "$_p" && HOME="$_RH" bash "$AI" sync 2>&1 )"
_rc=$?

# ── E-247.1: the command completes and SAYS so ───────────────────────────────
# The missing final line was the only symptom the outage ever produced.
assert_contains "E-247.01a: 'rein sync' prints Done. — it did not for weeks" "Done." "$_out"
assert_status 0 "E-247.01b: and still exits 0 (the reason the early return was added)" \
  bash -c "[[ '$_rc' -eq 0 ]]"

# ── E-247.2: every restored step reports, by marker ──────────────────────────
# Each step is named by something it prints on the path a fixture actually takes. A step
# that is skipped prints its reason and still counts as reached — reachability is the
# property under test, not success.
assert_contains "E-247.02a: git hooks step runs (non-git fixture → its own notice)" \
  "Not a git repo" "$_out"
assert_contains "E-247.02b: mcp.md is regenerated from registry.json" \
  ".ai/blueprints/mcp.md" "$_out"
# NOT the bare "_INDEX.md": that substring also appears in "_SKILLS_INDEX.md", which the
# PROVISIONING half prints — so the loose form passed throughout the outage and would have
# gone on passing after a broken restore. Caught by running the reproducer before fixing
# anything, which is the point of running it first.
assert_contains "E-247.02c: the blueprint index is regenerated" \
  ".ai/blueprints/_INDEX.md" "$_out"
# E-247.02d-e (the REPO_MAP and Memory Palace steps) went with those steps (E-467, D-170 r5).
# E-463: the gate probe was the last step; stale_servers is now, and it prints nothing on a clean
# run — so the tail is proven by forcing it to fail: its ✗ line can only come from running it.
_pt="$(_proj)"
_tout="$( cd "$_pt" && HOME="$_RH" REIN_E247_FORCE_FAIL=stale_servers bash "$AI" sync 2>&1 )"
assert_match "E-247.02f: the last step (stale_servers) runs" \
  '✗ stale_servers: forced failure' "$_tout"
assert_status 1 "E-467: no retired step reports (REPO_MAP, the Memory Palace)" \
  grep -qE 'REPO_MAP|palace-index' <<< "$_out"

# ── E-247.3: the step summary ────────────────────────────────────────────────
# A count is what makes a SILENT loss loud. "Done." alone returned in E-217's shape too;
# the summary is what distinguishes "every step ran" from "the function reached its end".
assert_match "E-247.03a: a step summary is printed" \
  'steps: [0-9]+ ok' "$_out"
assert_status 1 "E-247.03b: and it is not a hardcoded zero" \
  bash -c 'grep -q "steps: 0 ok" <<< "$1"' _ "$_out"

# ── E-247.4 / E-339 (D-107 r1): a broken step is FAILED, loudly, and the rest still run ──
# The property that separates this restore from the one that had to be reverted: a step
# forced to fail must not abort the command. Since D-107 it must also not be counted as
# anything but FAILED: the ✗ line carries the step's own last stderr line and the path of its
# captured log, every later step still runs, and the exit status is 1. The forced failure
# runs through the same capture path as a real step (its stderr is a real process's).
_pf="$(_proj)"
# The forced step is wal (repo_map until E-467 retired it).
_fout="$( cd "$_pf" && HOME="$_RH" REIN_E247_FORCE_FAIL=wal bash "$AI" sync 2>&1 )"
_frc=$?
assert_match "E-247.04a: a failing step prints ✗ <step>: <its last stderr line>" \
  '✗ wal: forced failure \(REIN_E247_FORCE_FAIL=wal\)' "$_fout"
assert_match "E-339.04e: and the path of the captured stderr (E-346: the mktemp'd name)" \
  'rein-sync-wal\.[0-9]+\.[A-Za-z0-9]{6}\)' "$_fout"
assert_contains "E-247.04b: and the sync still completes" "Done." "$_fout"
assert_status 0 "E-339.04c: and exits 1 (D-107 r1 — a failed step is not a success)" \
  bash -c "[[ '$_frc' -eq 1 ]]"
assert_match "E-247.04d: the summary counts the failure as FAILED" \
  'steps: [0-9]+ ok, [0-9]+ skipped, 1 FAILED — see the ✗ lines' "$_fout"
# Every other step still ran: the forced run accounts for as many steps as the clean run.
_steps() { grep -oE 'steps: [0-9]+ ok, [0-9]+ skipped(, [0-9]+ FAILED)?' <<< "$1" | grep -oE '[0-9]+' | paste -sd+ - | bc; }
_n_clean="$(_steps "$_out")"; _n_forced="$(_steps "$_fout")"
assert_status 0 "E-339.04f: every step AFTER the failed one still ran (${_n_forced:-?} steps = ${_n_clean:-?})" \
  bash -c "[[ -n '${_n_clean}' && '${_n_forced}' == '${_n_clean}' ]]"

# ── E-247.5: the rollback ────────────────────────────────────────────────────
# D-067 §1 makes today's truncated behaviour available EXPLICITLY, so an operator who hits
# a bad step has a way back that does not involve editing the script.
_pm="$(_proj)"
_mout="$( cd "$_pm" && HOME="$_RH" REIN_SYNC_MINIMAL=1 REIN_E247_FORCE_FAIL=stale_servers bash "$AI" sync 2>&1 )"
assert_status 1 "E-247.05a: REIN_SYNC_MINIMAL=1 stops after provisioning (the last step never runs)" \
  bash -c "grep -q '✗ stale_servers' <<< '$_mout'"
assert_contains "E-247.05b: and says why it stopped, rather than looking finished" \
  "REIN_SYNC_MINIMAL=1" "$_mout"
assert_status 0 "E-247.05c: the minimal path still exits 0" \
  bash -c "cd '$_pm' && REIN_SYNC_MINIMAL=1 bash '$AI' sync >/dev/null 2>&1"

# ── E-247.6: the non-git case specifically ───────────────────────────────────
# install_git_hooks is the FIRST restored step and `git rev-parse` exits 128 outside a
# repository. Under `set -e` a plain assignment carried that status and killed the script
# (fixed in E-244); this pins that the whole tail still runs there.
_pg="$(_proj)"
_gout="$( cd "$_pg" && HOME="$_RH" bash "$AI" sync 2>&1 )"
assert_contains "E-247.06a: a NON-git project reaches the end of sync" "Done." "$_gout"
# NOT a .gitignore assertion here: _ensure_generated_gitignore returns early outside a git
# work tree, and correctly so — a .gitignore in a directory git does not track is furniture.
# The step still has to have RUN, which the summary count below proves, and the file itself
# is asserted in the git fixture (06e).
assert_match "E-247.06b: and every step is accounted for in the non-git case" \
  'steps: [0-9]+ ok' "$_gout"

# A REAL git repository must reach the end too — the hook install actually does work there.
_pr="$(_proj)"
( cd "$_pr" && git init -q . && git config user.email t@t && git config user.name t )
_rout="$( cd "$_pr" && HOME="$_RH" bash "$AI" sync 2>&1 )"
assert_contains "E-247.06c: a git project reaches the end as well" "Done." "$_rout"
assert_status 0 "E-247.06d: and the Gate 2 pre-commit stub was installed" \
  test -f "${_pr}/.git/hooks/pre-commit"
# E-233's generated-artefact patterns land where they mean something: inside a work tree.
assert_status 0 "E-247.06e: the generated-artefact .gitignore was written (E-233)" \
  test -f "${_pr}/.gitignore"
assert_status 0 "E-247.06f: and it names an artefact sync regenerates" \
  grep -q '_SKILLS_INDEX.md' "${_pr}/.gitignore"

# ── E-339 (D-107 r3) → E-463: sync's gate probe went with the gate; doctor's MCP-path check stays ──
_ph="$(test_tmpdir e339home)"
tc_fixture_home "$_ph"   # E-345 (D-109 r1): the toolchain record the hooks pin
# E-339.07f (a real ast-parser exit 1 as the repo_map ✗ line) went with the REPO_MAP step
# (E-467); E-346.03a below pins a real step's stderr tail as its ✗ line (D-107 r2).
_pb="$(_proj)"
# E-409 (D-143 r2b/r3, extends E-339.07c at the process boundary; the rule's table is
# tests/unit/mcp-paths.test.mjs): doctor counts servers whose path is dead AFTER expansion. The
# `${VAR:-default}` form is the case the old os.path.expandvars check could not see.
printf '%s\n' '{"mcpServers":{"a":{"command":"node","args":["${REIN_E409_GONE:-/nonexistent-e409}/a/index.js"]},"b":{"command":"node","args":["${REIN_E409_GONE:-/nonexistent-e409}/b/index.js"]}}}' > "${_pb}/.mcp.json"
_drc=0; _dout="$( cd "$_pb" && HOME="$_ph" bash "$AI" doctor 2>&1 )" || _drc=$?
assert_contains "E-409.06a: rein doctor counts servers whose expanded paths do not exist" \
  "✗ [MCP_PATHS_MISSING] 2 servers point at paths that do not exist — run: rein sync" "$_dout"
assert_status 0 "E-409.06b: …and fails (rc=${_drc})" test "$_drc" -ne 0
# ── E-346 (D-109 r2): step logs are mktemp'd and reaped ──────────────────────────
# A private TMPDIR so the reaper's victims and survivors are the only files there. The old
# fixed name `rein-sync-<step>.<pid>.log` is pre-planted as a symlink: the pid is known because
# the subshell execs sync in place, so this is exactly the name E-339 would have written.
_lt="$(test_tmpdir e346tmp)"
_victim="$(test_tmpdir e346victim)/target"
printf 'untouched\n' > "$_victim"
_ts() { node -e 'const fs=require("fs");const t=Date.now()/1000-Number(process.argv[2])*3600;fs.utimesSync(process.argv[1],t,t)' "$1" "$2"; }
for _f in rein-sync-foo.1.abcdef rein-sync-foo.1.ghijkl rein-sync-foo.1.log; do printf 'x\n' > "$_lt/$_f"; done
_ts "$_lt/rein-sync-foo.1.abcdef" 25; _ts "$_lt/rein-sync-foo.1.ghijkl" 1; _ts "$_lt/rein-sync-foo.1.log" 25
_pl="$(_proj)"
_lout="$( cd "$_pl" && TMPDIR="$_lt" REIN_E247_FORCE_FAIL=wal \
  bash -c 'ln -s "$1" "${TMPDIR}/rein-sync-wal.${BASHPID}.log" && exec bash "$2" sync' _ "$_victim" "$AI" 2>&1 )"
assert_status 0 "E-346.01a: the pre-planted symlink at the old fixed path is never followed" \
  bash -c "[[ \"\$(cat '$_victim')\" == untouched ]]"
assert_status 0 "E-346.01b: and is left as it was" \
  bash -c "[[ -L \"\$(printf '%s' '$_lt'/rein-sync-wal.*.log)\" ]]"
_llog="$(printf '%s' "$_lout" | sed -nE 's/.*✗ wal: .*\(log: (.*)\)$/\1/p' | head -1)"
assert_match "E-346.01c: the ✗ line names the mktemp'd log" \
  "^${_lt}/rein-sync-wal\.[0-9]+\.[A-Za-z0-9]{6}\$" "$_llog"
assert_status 0 "E-346.01d: and that log holds the step's stderr" \
  grep -q 'forced failure' "${_llog:-/nonexistent}"
assert_status 1 "E-346.02a: a 25 h-old rein-sync-*.?????? log of the caller is removed at start" \
  test -e "$_lt/rein-sync-foo.1.abcdef"
assert_status 0 "E-346.02b: a 1 h-old one survives (a concurrent sync's)" \
  test -e "$_lt/rein-sync-foo.1.ghijkl"
assert_status 0 "E-346.02c: a 25 h-old file outside the template survives (chown needs root here)" \
  test -e "$_lt/rein-sync-foo.1.log"
# A missing TMPDIR aborts the provisioning half before any step, so the step's own mktemp
# failure is observed at function level, with mktemp stubbed to fail.
_mout="$( cd "$_pl" && bash -c "source '$AI' >/dev/null 2>&1; mktemp() { return 1; }; _sync_step log_reap touch '$_lt/ran'; echo failed=\$_SYNC_STEPS_FAILED" 2>&1 )"
assert_match "E-346.02d: mktemp failing is the step FAILING with [LOG_UNAVAILABLE]" \
  '✗ log_reap: \[LOG_UNAVAILABLE\]' "$_mout"
assert_contains "E-346.02e: counted FAILED" "failed=1" "$_mout"
assert_status 1 "E-346.02f: and the step is not run without a log" test -e "$_lt/ran"

# ── E-346 (D-109 r3): a reaper that crashes has FAILED ──────────────────────────
# The fixture rein-clean.mjs sits in the HOME's install mirror, which rein_locate resolves
# first for a project that is not the framework clone.
_rh="$(test_tmpdir e346home)"
tc_fixture_home "$_rh"   # E-345 (D-109 r1)
printf '%s\n' 'process.stderr.write("reaper exploded\n"); process.exit(1);' > "$_rh/.rein/shared/rein-clean.mjs"
_rout2="$( cd "$_pl" && HOME="$_rh" bash "$AI" sync 2>&1 )"
_rrc=$?
assert_match "E-346.03a: a fixture rein-clean.mjs exiting 1 yields ✗ run_reap: <its stderr>" \
  '✗ run_reap: reaper exploded \(log: ' "$_rout2"
assert_status 0 "E-346.03b: and rein sync exits 1" bash -c "[[ '$_rrc' -eq 1 ]]"
assert_match "E-346.03c: the watcher reaper fails the same way" '✗ watcher_reap: reaper exploded' "$_rout2"
printf '%s\n' 'process.stdout.write("nope\n");' > "$_rh/.rein/shared/rein-clean.mjs"
_reap() { ( cd "$_pl" && HOME="$_rh" "$@" bash -c "source '$AI' >/dev/null 2>&1; _sync_step run_reap _sync_reap_run_records; echo \"ok=\$_SYNC_STEPS_OK skipped=\$_SYNC_STEPS_SKIPPED failed=\$_SYNC_STEPS_FAILED\"" 2>&1 ); }
_bad="$(_reap env)"
assert_match "E-346.03d: exit 0 with output that is not JSON is [REAP_BAD_OUTPUT] <output>" \
  '✗ run_reap: \[REAP_BAD_OUTPUT\] nope' "$_bad"
assert_contains "E-346.03e: and counted FAILED" "failed=1" "$_bad"
assert_contains "E-346.03f: REIN_CLEAN_DISABLE=1 is still a by-design skip" \
  "ok=0 skipped=1 failed=0" "$(_reap env REIN_CLEAN_DISABLE=1)"
printf '%s\n' 'process.stdout.write(JSON.stringify({moved:[{}]}));' > "$_rh/.rein/shared/rein-clean.mjs"
assert_contains "E-346.03g: the helper's JSON still counts what it moved" \
  "Reaped 1 dead ~/.rein/run/ record(s)" "$(_reap env)"
# rein-clean reports a failed move in its JSON with exit 2 and NO stderr. That made the ✗ line's
# own grep exit 1 under pipefail and set -e killed the sync: the first CI run of E-346 lost
# "Done." and every later step (two reapers racing over a shared HOME's dead records).
printf '%s\n' 'process.stdout.write(JSON.stringify({moved:[],failures:["/x/build-1.json: EACCES"]})); process.exit(2);' \
  > "$_rh/.rein/shared/rein-clean.mjs"
_silent="$(_reap env)"
assert_match "E-346.03h: a failed move named only in the JSON is ✗ run_reap: [REAP_FAILED] <it>" \
  '✗ run_reap: \[REAP_FAILED\] /x/build-1\.json: EACCES' "$_silent"
# E-352 (D-112 r6): the cause was cut at 200 chars (and a newline in it ended the line), so a long
# path hid the reason. The ✗ line carries the whole cause, folded onto one line.
_long="/x/$(printf 'd%.0s' $(seq 480))/build-1.json"
printf 'process.stdout.write(JSON.stringify({moved:[],failures:[%s]})); process.exit(2);\n' \
  "$(node -e 'console.log(JSON.stringify(process.argv[1]+": EACCES\npermission denied"))' "$_long")" \
  > "$_rh/.rein/shared/rein-clean.mjs"
_whole="$(_reap env)"
assert_contains "E-352.06: a 500-char cause prints whole on one ✗ line, newlines folded" \
  "✗ run_reap: [REAP_FAILED] ${_long}: EACCES permission denied (log: " "$_whole"
assert_contains "E-346.03i: and the caller survives a step that failed with no stderr at all" \
  "failed=1" "$( cd "$_pl" && bash -c "source '$AI' >/dev/null 2>&1; _sync_step silent false; echo failed=\$_SYNC_STEPS_FAILED" 2>&1 )"

# ── E-346 (D-109 r3): the audited steps keep their exit status ──────────────────
printf '%s\n' 'process.stderr.write("probe crashed\n"); process.exit(3);' > "$_rh/probe.mjs"
_sl="$( cd "$_pl" && bash -c "source '$AI' >/dev/null 2>&1; rein_locate() { printf %s '$_rh/probe.mjs'; }; _sync_step stale_servers _report_stale_servers; echo failed=\$_SYNC_STEPS_FAILED" 2>&1 )"
assert_match "E-346.04a: a crashing build-stamp probe is ✗ stale_servers, not 'no stale servers'" \
  '✗ stale_servers: probe crashed' "$_sl"
# E-346.04b/c (a classifier refresh ERROR) went with the classifier backstop (E-463).

echo ""

# ── E-220 (from sync_prune — E-302): manifest-scoped pruning in rein sync ──
# E-220 (D-056 R2): manifest-scoped pruning in `rein sync`.
#
# `rein sync` was purely additive: after the E-217 rename the old `rein-task` directories
# survived in every workspace forever. The obvious fix — "delete anything not in the
# source" — is the dangerous one, because a user's own skill is exactly "not in the
# source". So a path is deleted ONLY when all three hold: sync wrote it (manifest),
# nobody has edited it since (hash), and it is gone upstream (source set).
#
# The assertions below are deliberately weighted toward the KEEP direction. Over-pruning
# is data loss caused by housekeeping; under-pruning just leaves a stale directory. Every
# deletion case therefore carries a paired survival case in the same fixture.
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
SM="${REPO_ROOT}/src/shared/sync-manifest.mjs"
AI_BIN="${REPO_ROOT}/src/bin/rein"


_mkskill() { mkdir -p "$1/$2"; printf -- "---\nname: %s\n---\nbody %s\n" "$2" "${3:-x}" > "$1/$2/SKILL.md"; }
_sm() { node --no-warnings "$SM" "$@" 2>&1; }

# ── E-220.1: a first run has no evidence and must prune NOTHING ──────────────
T1="$(mktemp -d)"; D1="$T1/dst"; mkdir -p "$D1"
_mkskill "$D1" alpha; _mkskill "$D1" leftover; _mkskill "$D1" users-own
# Run 1: sync provides (and so WROTE) alpha and leftover. users-own was already there.
printf '["alpha","leftover"]' > "$T1/names.json"
_o="$(_sm apply "$D1" "$T1/names.json")"
assert_status 0 "E-220.01a: a pre-existing skill survives the first (manifest-less) run" test -d "$D1/users-own"
assert_status 0 "E-220.01b: alpha survives the first run"                   test -d "$D1/alpha"
assert_contains "E-220.01c: the reason names the missing manifest" "no manifest yet" "$_o"
assert_status 0 "E-220.01d: the run records a manifest for next time" test -f "$D1/_SYNC_MANIFEST.json"
# E-273: the manifest records only what sync WROTE. Recording everything present put
# users-own into it, and the second run then deleted it as "sync-written, unmodified,
# no longer in the source set".
assert_status 1 "E-220.01e: the manifest does not claim the user's skill" \
  grep -q '"users-own"' "$D1/_SYNC_MANIFEST.json"

# ── E-220.2: write -> rename -> prune, the shape E-217 left behind ───────────
printf '["alpha"]' > "$T1/names.json"   # leftover was renamed away upstream
_o="$(_sm apply "$D1" "$T1/names.json")"
assert_status 0 "E-220.02d: a user-authored skill survives the SECOND run (E-273 regression)" test -d "$D1/users-own"
_o3="$(_sm apply "$D1" "$T1/names.json")"
assert_status 0 "E-220.02e: …and the third" test -d "$D1/users-own"
assert_contains "E-220.02f: it is reported as user-authored" "users-own — not written by sync (user-authored)" "$_o3"

# E-273 (critic_security P1): a v1 manifest written by the OLD apply already claims the
# user's skill with its real hash. Trusting it would delete the skill on the first
# upgraded sync; a v1 manifest is therefore treated as absent.
T1b="$(mktemp -d)"; D1b="$T1b/dst"; mkdir -p "$D1b"
_mkskill "$D1b" alpha; _mkskill "$D1b" poisoned-user-skill
_h="$(shasum -a 256 "$D1b/poisoned-user-skill/SKILL.md" | cut -d' ' -f1)"
_ha="$(shasum -a 256 "$D1b/alpha/SKILL.md" | cut -d' ' -f1)"
printf '{"version":1,"written_at":"2026-09-01T00:00:00Z","entries":{"alpha":"%s","poisoned-user-skill":"%s"}}\n' "$_ha" "$_h" \
  > "$D1b/_SYNC_MANIFEST.json"
printf '["alpha"]' > "$T1b/names.json"
_o1b="$(_sm apply "$D1b" "$T1b/names.json")"
assert_status 0 "E-220.02g: a user skill claimed by a poisoned v1 manifest survives" test -d "$D1b/poisoned-user-skill"
assert_contains "E-220.02h: the v1 manifest is treated as absent" "no manifest yet" "$_o1b"
assert_status 0 "E-220.02i: the manifest is rewritten as v2" grep -q '"version": 2' "$D1b/_SYNC_MANIFEST.json"
assert_status 1 "E-220.02j: …without the user's skill" grep -q '"poisoned-user-skill"' "$D1b/_SYNC_MANIFEST.json"
rm -rf "$T1b"
assert_status 1 "E-220.02a: second run prunes the sync-written, now-absent skill" test -d "$D1/leftover"
assert_status 0 "E-220.02b: a skill STILL in the source set is untouched"        test -d "$D1/alpha"
assert_contains "E-220.02c: the prune states all three grounds" "no longer in the source set" "$_o"

# ── E-220.3: a user-authored skill is never pruned ───────────────────────────
# The case the whole design exists for: absence from the source set is NOT evidence
# that a file is disposable.
T2="$(mktemp -d)"; D2="$T2/dst"; mkdir -p "$D2"
_mkskill "$D2" alpha
_sm record "$D2" >/dev/null            # manifest records ONLY alpha
_mkskill "$D2" my-own-skill "handwritten"
printf '["alpha"]' > "$T2/names.json"
_o="$(_sm apply "$D2" "$T2/names.json")"
assert_status 0 "E-220.03a: a skill sync never wrote is kept" test -d "$D2/my-own-skill"
assert_contains "E-220.03b: it is reported, not silently kept" "not written by sync" "$_o"

# ── E-220.4: a MODIFIED synced skill is kept and reported ────────────────────
# Sync wrote it, but a user edit outranks our bookkeeping.
T3="$(mktemp -d)"; D3="$T3/dst"; mkdir -p "$D3"
_mkskill "$D3" alpha; _mkskill "$D3" gone
_sm record "$D3" >/dev/null
printf -- "---\nname: gone\n---\nEDITED BY THE USER\n" > "$D3/gone/SKILL.md"
printf '["alpha"]' > "$T3/names.json"
_o="$(_sm apply "$D3" "$T3/names.json")"
assert_status 0 "E-220.04a: an edited synced skill survives" test -d "$D3/gone"
assert_contains "E-220.04b: the edit is the stated reason" "modified since sync wrote it" "$_o"

# ── E-220.5: --prune-known removes ONLY a byte-identical leftover ────────────
# The E-217 shape specifically: a workspace's `skills/rein-task` holding an exact copy of a
# skill that now lives under another name. Identity is the evidence — a byte-for-byte
# match with a CURRENT canonical skill carries nothing a user could lose.
T4="$(mktemp -d)"; S4="$T4/src"; D4="$T4/dst"; mkdir -p "$S4" "$D4"
_mkskill "$S4" arch-task "TASKBODY"
_mkskill "$D4" arch-task "TASKBODY"
cp -R "$D4/arch-task" "$D4/rein-task"          # a true copy, as a rename leaves behind
_mkskill "$D4" genuinely-mine "DIFFERENT"
printf '["arch-task"]' > "$T4/names.json"; printf '["%s"]' "$S4" > "$T4/canon.json"
_o="$(_sm apply "$D4" "$T4/names.json" --prune-known --canon "$T4/canon.json")"
assert_status 1 "E-220.05a: the byte-identical leftover is removed" test -d "$D4/rein-task"
assert_status 0 "E-220.05b: a DIFFERENT orphan is kept"             test -d "$D4/genuinely-mine"
assert_status 0 "E-220.05c: the canonical skill itself is kept"     test -d "$D4/arch-task"
assert_contains "E-220.05d: identity is the stated ground" "byte-identical" "$_o"

# Without the flag the same fixture must keep everything — the flag is the whole
# difference, so a default-on regression fails here.
T5="$(mktemp -d)"; S5="$T5/src"; D5="$T5/dst"; mkdir -p "$S5" "$D5"
_mkskill "$S5" arch-task "TASKBODY"; _mkskill "$D5" arch-task "TASKBODY"
cp -R "$D5/arch-task" "$D5/rein-task"
printf '["arch-task"]' > "$T5/names.json"; printf '["%s"]' "$S5" > "$T5/canon.json"
_sm apply "$D5" "$T5/names.json" --canon "$T5/canon.json" >/dev/null
assert_status 0 "E-220.05e: WITHOUT --prune-known the identical leftover stays" test -d "$D5/rein-task"

# ── E-220.6: refuse to prune when the source list is unusable ────────────────
# An empty source set makes every entry look "gone upstream". Exiting non-zero rather
# than pruning against nothing is the difference between a no-op and wiping a workspace.
T6="$(mktemp -d)"; D6="$T6/dst"; mkdir -p "$D6"; _mkskill "$D6" alpha
_sm record "$D6" >/dev/null
assert_status 3 "E-220.06a: a missing source list refuses to prune" \
  node --no-warnings "$SM" apply "$D6" "$T6/absent.json"
printf 'not json' > "$T6/bad.json"
assert_status 3 "E-220.06b: an unparseable source list refuses to prune" \
  node --no-warnings "$SM" apply "$D6" "$T6/bad.json"
printf '{"alpha":1}' > "$T6/obj.json"
assert_status 3 "E-220.06c: a non-array source list refuses to prune" \
  node --no-warnings "$SM" apply "$D6" "$T6/obj.json"
assert_status 0 "E-220.06d: alpha survived all three refusals" test -d "$D6/alpha"

# A corrupt manifest degrades to "no evidence", never to "prune everything".
printf 'garbage{' > "$D6/_SYNC_MANIFEST.json"
printf '[]' > "$T6/empty.json"
_o="$(_sm apply "$D6" "$T6/empty.json")"
assert_status 0 "E-220.06e: a corrupt manifest keeps everything" test -d "$D6/alpha"

# ── E-220.7: the manifest itself is never treated as a managed entry ─────────
_o="$(_sm plan "$D6" "$T6/empty.json")"
assert_not_contains "E-220.07a: _SYNC_MANIFEST.json is not a prune candidate" "_SYNC_MANIFEST" "$_o"
assert_not_contains "E-220.07b: the generated index is not a prune candidate" "_SKILLS_INDEX" "$_o"

# ── E-220.8: plan is read-only, apply is the only mode that deletes ──────────
T7="$(mktemp -d)"; D7="$T7/dst"; mkdir -p "$D7"; _mkskill "$D7" alpha; _mkskill "$D7" stale
_sm record "$D7" >/dev/null
printf '["alpha"]' > "$T7/names.json"
_o="$(_sm plan "$D7" "$T7/names.json")"
assert_contains "E-220.08a: plan reports the prune"  "PRUNE stale" "$_o"
assert_status 0 "E-220.08b: plan deletes nothing"    test -d "$D7/stale"
_sm apply "$D7" "$T7/names.json" >/dev/null
assert_status 1 "E-220.08c: apply performs it"       test -d "$D7/stale"

# ── E-220.9: `rein sync` end-to-end in a NON-GIT dir exits 0 ───────────────────
# A fresh clone has no manifest anywhere, and the helper is located relative to the
# repo root — which `git rev-parse` cannot supply here. Exiting non-zero would break
# every fresh install, so this is the case that guards the locator's fallback.
T8="$(mktemp -d)"; mkdir -p "$T8/.ai"
cp "${REPO_ROOT}/.ai/roles.json" "$T8/.ai/roles.json" 2>/dev/null || true
_o="$(cd "$T8" && HOME="$_RH" REIN_HOME="$_RH/.rein" bash "$AI_BIN" sync 2>&1)"; _rc=$?
# E-346: a FAILED step is what makes it exit 1 — name its ✗ line(s) in the label, or a red run
# says only "got 1" (the case the shared CI HOME hit after the reapers stopped masking).
_x="$(printf '%s\n' "$_o" | grep '✗' | tr '\n' ' ' | cut -c1-400)"
assert_status 0 "E-220.09a: sync exits 0 in a fresh non-git dir${_x:+ — $_x}" test "$_rc" -eq 0
assert_not_contains "E-220.09b: no unbound-variable abort" "unbound variable" "$_o"
assert_status 0 "E-220.09c: the workspace was still provisioned" test -f "$T8/.claude/settings.json"
# E-469 (D-170 r4): no skill or agent is copied into .claude/ — they are the rein plugin's — and
# with the plugin calls off (every suite, tests/lib/assert.sh) sync says it did not enable it.
assert_status 1 "E-469.S0a: sync copies no skills or agents into .claude/" \
  test -e "$T8/.claude/skills" -o -e "$T8/.claude/agents"
assert_contains "E-469.S0b: and names why the plugin was not enabled" \
  "plugin rein@rein not enabled: REIN_PLUGIN_INSTALL=0" "$_o"

# ── E-469 (D-170 r4; was E-220.11): `rein sync` enables the rein plugin, then prunes ────────
# The agents and skills sync used to copy into .claude/ are the rein plugin's now. Once the plugin
# is enabled for the project, the REAL sync removes the old copies by the E-220 evidence rule
# (written by sync, unedited) and keeps everything else. A fixture HOME carries a built plugin and
# a stub `claude` on PATH records each call (rule 7c's pattern) — no real Claude config is touched.
_PF="$(test_tmpdir plugfix)"; _PH="${_PF}/home"; _PB="${_PF}/bin"; mkdir -p "$_PB" "${_PF}/st"
tc_link_shared "$_PH"
for _n in claude config templates copilot contracts mcp; do ln -s "${REPO_ROOT}/src/${_n}" "${_PH}/.rein/${_n}"; done
ln -s "${REPO_ROOT}/hooks" "${_PH}/.rein/hooks"
node --no-warnings "${REPO_ROOT}/src/shared/plugin-build.mjs" build --rein-home "${_PH}/.rein" >/dev/null
cat > "${_PB}/claude" <<STUB
#!/bin/bash
st="${_PF}/st"
key="\$(printf '%s|%s' "\${CLAUDE_CONFIG_DIR:-}" "\$(pwd -P)" | cksum | cut -d' ' -f1)"
printf '%s\t%s\t%s\n' "\${CLAUDE_CONFIG_DIR:-}" "\$(pwd -P)" "\$*" >> "\$st/calls"
case "\$*" in
  "plugin list --json") if [[ -f "\$st/on.\$key" ]]; then echo '[{"id":"rein@rein","enabled":true,"scope":"project"}]'; else echo '[]'; fi ;;
  "plugin marketplace add "*) ;;
  "plugin install rein@rein --scope project") : > "\$st/on.\$key" ;;
  *) exit 1 ;;
esac
STUB
chmod +x "${_PB}/claude"
_psync() { ( cd "$TA" && env HOME="$_PH" PATH="${_PB}:${PATH}" REIN_PLUGIN_INSTALL=1 "$@" bash "$AI_BIN" sync 2>&1 ); }
TA="${_PF}/proj"; mkdir -p "$TA/.ai" "$TA/.claude/agents"
cat > "$TA/.ai/roles.json" <<'JSON'
{ "roles": { "architect": {"provider":"claude","pane_identifier":"1","model":"fable"},
             "engineer":  {"provider":"claude","pane_identifier":"0","model":"opus"} } }
JSON
_TA="$(cd "$TA" && pwd -P)"
# What an earlier sync left: copies it recorded, beside a skill the user wrote.
_mkskill "$TA/.claude/skills" rein-debug; _mkskill "$TA/.claude/skills" zz-renamed-away
cp "${REPO_ROOT}/src/claude/agents/reviewer.md" "$TA/.claude/agents/reviewer.md"
node --no-warnings "$SM" record "$TA/.claude/skills" >/dev/null 2>&1
node --no-warnings "$SM" record "$TA/.claude/agents" >/dev/null 2>&1
_mkskill "$TA/.claude/skills" zz-user-authored mine
# Not enabled, nothing pruned: the calls off leave every copy where it was.
( cd "$TA" && env HOME="$_PH" PATH="${_PB}:${PATH}" bash "$AI_BIN" sync >/dev/null 2>&1 )
assert_status 0 "E-469.S1a: with the plugin not enabled, the old copies stay" test -d "$TA/.claude/skills/zz-renamed-away"
assert_status 1 "E-469.S1b: and claude is never called" test -s "${_PF}/st/calls"
_o="$(_psync env -u CLAUDE_CONFIG_DIR)"
assert_contains "E-469.S2a: sync enables the plugin for the project" "✓ plugin rein@rein enabled for this project (~/.claude)" "$_o"
assert_contains "E-469.S2b: with a project-scope install run in the project, in ~/.claude" \
  "${_PH}/.claude	${_TA}	plugin install rein@rein --scope project" "$(cat "${_PF}/st/calls")"
assert_status 1 "E-220.11c: the real sync prunes the copies it wrote" test -e "$TA/.claude/skills/zz-renamed-away" -o -e "$TA/.claude/skills/rein-debug"
assert_status 1 "E-469.S2c: and the agents directory, which held only its copies" test -e "$TA/.claude/agents"
assert_status 0 "E-220.11d: it keeps the user-authored skill beside them" test -d "$TA/.claude/skills/zz-user-authored"
assert_contains "E-220.11e: the prune is reported to the user" "pruned zz-renamed-away" "$_o"
assert_contains "E-220.11f: the kept orphan is reported too" "orphan (kept) zz-user-authored" "$_o"
# The rollback flag must reach the real command path, not just the helper.
_mkskill "$TA/.claude/skills" zz-renamed-again
node --no-warnings "$SM" record "$TA/.claude/skills" >/dev/null 2>&1
_n0="$(grep -c 'plugin install' "${_PF}/st/calls")"
_psync env -u CLAUDE_CONFIG_DIR REIN_NO_PRUNE=1 >/dev/null
assert_status 0 "E-220.11g: REIN_NO_PRUNE=1 leaves the leftover in place" test -d "$TA/.claude/skills/zz-renamed-again"
assert_status 0 "E-469.S3: an enabled plugin is not installed again" test "$(grep -c 'plugin install' "${_PF}/st/calls")" -eq "$_n0"
# A config dir outside HOME (an inherited CLAUDE_CONFIG_DIR under a moved HOME) is never written.
_o="$(_psync CLAUDE_CONFIG_DIR="${_PF}/elsewhere")"
assert_not_contains "E-469.S4a: no claude call names a config dir outside HOME" "${_PF}/elsewhere" "$(cat "${_PF}/st/calls")"
assert_contains "E-469.S4b: and sync says so" "plugin rein@rein not enabled: no Claude config dir under HOME" "$_o"

# ── D-099 (E-322): sync reaps the removed watcher's project leftovers ─────────
# The watcher lock, its signal queue and the queue's write lock are registry entries
# (watcher-lock, watcher-signal-queue, watcher-signal-lock) that `rein sync` applies on every
# run. The step function is called directly under a throwaway HOME, so the trash it writes
# never lands in the operator's ~/.rein; S0 pins that do_sync runs it. Extends E-220.11.
_WR="$(test_tmpdir syncreap)"; _WH="$(test_tmpdir syncreaphome)"
tc_fixture_home "$_WH"   # E-345 (D-109 r1): the toolchain record the hooks pin
_wr_seed() {  # <project> <pid for the lock>
  mkdir -p "$1/.ai/.ai-watch.lock" "$1/.ai/signal.json.lock"
  printf '%s\n' "$2" > "$1/.ai/.ai-watch.lock/pid"; printf '[]\n' > "$1/.ai/signal.json"; : > "$1/.ai/LOG.md"
}
_wr_sync() { ( cd "$1" && HOME="$_WH" bash -c "source '$AI_BIN' >/dev/null 2>&1; _sync_reap_watcher_state" 2>&1 ); }
assert_status 0 "E-322.S0: do_sync runs the watcher reap step" grep -qE '_sync_step watcher_reap +_sync_reap_watcher_state' "$AI_BIN"
_wr_seed "$_WR/dead" 999999
_o="$(_wr_sync "$_WR/dead")"
assert_status 1 "E-322.S1: a dead watcher's lock is reaped" test -e "$_WR/dead/.ai/.ai-watch.lock"
assert_status 1 "E-322.S2: …with its signal queue" test -e "$_WR/dead/.ai/signal.json"
assert_status 1 "E-322.S3: …and the queue's write lock" test -e "$_WR/dead/.ai/signal.json.lock"
assert_contains "E-322.S4: the reap is reported with its restore command" "rein clean --restore" "$_o"
_wr_seed "$_WR/live" "$$"
_wr_sync "$_WR/live" >/dev/null
assert_status 0 "E-322.S5: a lock whose pid is alive is kept" test -e "$_WR/live/.ai/.ai-watch.lock"
assert_status 0 "E-322.S6: …and so is the queue it guards" test -e "$_WR/live/.ai/signal.json"

# ── E-220.12: helpers resolve relative to the SCRIPT, never the user's repo ──
# `git rev-parse --show-toplevel` inside a user project resolves to THEIR repo, so a
# project containing src/shared/<helper>.mjs got that file executed by node and its
# stdout trusted — the E-219 F3 shape.
assert_status 1 "E-220.12a: no locator resolves a helper via git rev-parse" \
  bash -c "grep -q 'rev-parse --show-toplevel.*/src/shared/' '$AI_BIN'"

# ── E-220.10: the rollback flag genuinely disables pruning ───────────────────
T9="$(mktemp -d)"; D9="$T9/dst"; mkdir -p "$D9"; _mkskill "$D9" alpha; _mkskill "$D9" stale
_sm record "$D9" >/dev/null
printf '["alpha"]' > "$T9/names.json"
assert_status 0 "E-220.10a: REIN_NO_PRUNE=1 is honoured by the shell caller" \
  bash -c "grep -q 'REIN_NO_PRUNE' '$AI_BIN'"
# E-220.10b (a source grep for the provisioner's prune call) went with the provisioner (E-469);
# the real sync's prune is E-220.11c/E-469.S2 below.

# ── E-254 (D-069 §Components 2): legacy v3 workspaces are pruned on evidence ──
# A v3 project still carries the two retired provider workspaces and their shims. `ai
# sync` removes what the sync manifest proves it wrote and nobody changed, and prints
# every other leftover with the exact `rm` — the E-220 rule, applied to a directory that
# has no source set at all.
#
# SANCTIONED GREP EXCEPTION (E-254): the four legacy path literals below are the ones
# _prune_legacy_workspaces necessarily names. They are confined to this block and to the
# _lg_* fixture helpers; nothing else in tests/ may name them.
_LG_DIR_A=".gemini"; _LG_DIR_B=".agents"; _LG_SHIM_A="GEMINI.md"; _LG_SHIM_B="AGENTS.md"

# _lg_fixture → a non-git all-Claude project holding both legacy workspaces:
#   DIR_A: agents/synced.md + skills/synced-skill   — both recorded, unmodified
#   DIR_B: skills/synced (recorded, unmodified), skills/edited (recorded, then EDITED),
#          skills/mine (NEVER recorded — user-authored)
_lg_fixture() {
  local d; d="$(mktemp -d)"
  mkdir -p "$d/.ai"
  cat > "$d/.ai/roles.json" <<'JSON'
{ "roles": { "architect": {"provider":"claude","pane_identifier":"1"},
             "engineer":  {"provider":"claude","pane_identifier":"0"} } }
JSON
  mkdir -p "$d/${_LG_DIR_A}/agents" "$d/${_LG_DIR_A}/skills"
  printf -- "---\nname: synced\n---\nagent\n" > "$d/${_LG_DIR_A}/agents/synced.md"
  _mkskill "$d/${_LG_DIR_A}/skills" synced-skill
  node --no-warnings "$SM" record "$d/${_LG_DIR_A}/agents" >/dev/null 2>&1
  node --no-warnings "$SM" record "$d/${_LG_DIR_A}/skills" >/dev/null 2>&1
  mkdir -p "$d/${_LG_DIR_B}/skills"
  _mkskill "$d/${_LG_DIR_B}/skills" synced
  _mkskill "$d/${_LG_DIR_B}/skills" edited "as-synced"
  node --no-warnings "$SM" record "$d/${_LG_DIR_B}/skills" >/dev/null 2>&1
  printf -- "---\nname: edited\n---\nEDITED BY THE USER\n" > "$d/${_LG_DIR_B}/skills/edited/SKILL.md"
  _mkskill "$d/${_LG_DIR_B}/skills" mine "handwritten"
  printf '%s' "$d"
}
_lg_sync() { ( cd "$1" && shift && env HOME="$_RH" "$@" bash "$AI_BIN" sync 2>&1 ); }

# (a) + (b) in ONE fixture: every deletion is paired with a survival beside it.
LG1="$(_lg_fixture)"
_o="$(_lg_sync "$LG1")"
# (a) manifest-owned + unmodified → pruned, and the whole directory goes with it.
assert_status 1 "E-254.01a: a recorded, unmodified legacy agent is pruned" \
  test -f "$LG1/${_LG_DIR_A}/agents/synced.md"
assert_status 1 "E-254.01b: a fully-prunable legacy workspace directory is removed" \
  test -d "$LG1/${_LG_DIR_A}"
assert_contains "E-254.01c: the removal is announced" \
  "pruned legacy workspace: ${_LG_DIR_A}" "$_o"
assert_status 1 "E-254.01d: the recorded, unmodified skill beside the user's is pruned too" \
  test -d "$LG1/${_LG_DIR_B}/skills/synced"
# (b) not in the manifest, or modified since sync wrote it → kept and reported.
assert_status 0 "E-254.02a: a legacy skill sync never recorded is KEPT" \
  test -f "$LG1/${_LG_DIR_B}/skills/mine/SKILL.md"
assert_status 0 "E-254.02b: a recorded skill EDITED since sync wrote it is KEPT" \
  grep -q 'EDITED BY THE USER' "$LG1/${_LG_DIR_B}/skills/edited/SKILL.md"
assert_contains "E-254.02c: the surviving directory is reported with its rm command" \
  "legacy leftover (not generated by sync): ${_LG_DIR_B} — remove with: rm -r ${_LG_DIR_B}" "$_o"
assert_contains "E-254.02d: and the files that kept it are listed" \
  "${_LG_DIR_B}/skills/mine/SKILL.md" "$_o"
assert_not_contains "E-254.02e: a kept directory is never announced as pruned" \
  "pruned legacy workspace: ${_LG_DIR_B}" "$_o"

# A settings file the v3 sync MERGED into (it preserved every key already present) can
# hold keys the user wrote. There is no manifest entry or hash for it, so by the rule
# above it is not provably disposable and must survive.
LG2="$(mktemp -d)"; mkdir -p "$LG2/.ai" "$LG2/${_LG_DIR_A}"
cp "$LG1/.ai/roles.json" "$LG2/.ai/roles.json"
printf '{ "mcpServers": {}, "env": {"REIN_CALLER_ROLE": "architect"}, "theme": "user-chosen" }\n' \
  > "$LG2/${_LG_DIR_A}/settings.json"
_o="$(_lg_sync "$LG2")"
assert_status 0 "E-254.02f: a legacy settings.json with no manifest evidence is not deleted" \
  test -f "$LG2/${_LG_DIR_A}/settings.json"

# (c) the rollback flag prints every leftover and deletes NOTHING — not even the entries
# (a) proved prunable. Compared as a full file listing, so any deletion fails it.
LG3="$(_lg_fixture)"
printf 'shim\n' > "$LG3/${_LG_SHIM_A}"; printf 'shim\n' > "$LG3/${_LG_SHIM_B}"
_lg_list() { ( cd "$1" && find "${_LG_DIR_A}" "${_LG_DIR_B}" "${_LG_SHIM_A}" "${_LG_SHIM_B}" 2>/dev/null | sort ); }
_before="$(_lg_list "$LG3")"
_o="$(_lg_sync "$LG3" REIN_KEEP_LEGACY_WORKSPACES=1)"
assert_status 0 "E-254.03a: REIN_KEEP_LEGACY_WORKSPACES=1 deletes nothing" \
  test "$_before" = "$(_lg_list "$LG3")"
assert_status 0 "E-254.03b: including the entry that is otherwise prunable (non-vacuity)" \
  test -f "$LG3/${_LG_DIR_A}/agents/synced.md"
assert_contains "E-254.03c: it says nothing was removed" "REIN_KEEP_LEGACY_WORKSPACES=1 — nothing removed" "$_o"
assert_contains "E-254.03d: and prints the first legacy directory" \
  "legacy leftover (not generated by sync): ${_LG_DIR_A} — remove with: rm -r ${_LG_DIR_A}" "$_o"
assert_contains "E-254.03e: the second legacy directory" \
  "legacy leftover (not generated by sync): ${_LG_DIR_B} — remove with: rm -r ${_LG_DIR_B}" "$_o"
assert_contains "E-254.03f: the first shim" \
  "legacy leftover (not generated by sync): ${_LG_SHIM_A} — remove with: rm ${_LG_SHIM_A}" "$_o"
assert_contains "E-254.03g: and the second shim" \
  "legacy leftover (not generated by sync): ${_LG_SHIM_B} — remove with: rm ${_LG_SHIM_B}" "$_o"
assert_not_contains "E-254.03h: no line claims a prune" "pruned legacy" "$_o"

# The shims. Evidence for a shim is byte-identity with the template the install shipped,
# so these run the REAL function against a controlled install root — the live
# ~/.rein/templates may or may not still hold the retired templates on this machine.
LG4="$(mktemp -d)"; LGA="$LG4/rein"; LGP="$LG4/proj"
mkdir -p "$LGA/templates" "$LGP"
printf '@ARCHITECT.md\n' > "$LGA/templates/${_LG_SHIM_A}"
printf '@ARCHITECT.md\n' > "$LGA/templates/${_LG_SHIM_B}"
cp "$LGA/templates/${_LG_SHIM_A}" "$LGP/${_LG_SHIM_A}"               # unmodified copy
printf '@ARCHITECT.md\nmy own notes\n' > "$LGP/${_LG_SHIM_B}"          # edited by the user
_lg_fn() {  # <project> <rein> — source the CLI (guarded) and call the pruner directly
  ( cd "$1" || exit 1
    # shellcheck disable=SC1090
    source "$AI_BIN" >/dev/null 2>&1
    REIN="$2"
    _prune_legacy_workspaces sync 2>&1 || true )
}
_o="$(_lg_fn "$LGP" "$LGA")"
assert_status 1 "E-254.04a: a shim byte-identical to its installed template is pruned" \
  test -f "$LGP/${_LG_SHIM_A}"
assert_contains "E-254.04b: the shim prune is announced" "pruned legacy shim: ${_LG_SHIM_A}" "$_o"
assert_status 0 "E-254.04c: an EDITED shim is kept" test -f "$LGP/${_LG_SHIM_B}"
assert_contains "E-254.04d: and reported with its rm command" \
  "legacy leftover (not generated by sync): ${_LG_SHIM_B} — remove with: rm ${_LG_SHIM_B}" "$_o"
# No template to compare against = no evidence: an unmodified-looking shim is still kept.
rm -f "$LGA/templates/${_LG_SHIM_A}"
printf '@ARCHITECT.md\n' > "$LGP/${_LG_SHIM_A}"
_o="$(_lg_fn "$LGP" "$LGA")"
assert_status 0 "E-254.04e: with no installed template to prove it, the shim is kept" \
  test -f "$LGP/${_LG_SHIM_A}"
assert_contains "E-254.04f: and reported as a leftover" \
  "legacy leftover (not generated by sync): ${_LG_SHIM_A}" "$_o"

# A project with none of the legacy paths hears nothing about them.
LG5="$(mktemp -d)"; mkdir -p "$LG5/.ai"; cp "$LG1/.ai/roles.json" "$LG5/.ai/roles.json"
_o="$(_lg_sync "$LG5")"
assert_not_contains "E-254.05a: a clean v4 project gets no leftover report" "legacy leftover" "$_o"
assert_not_contains "E-254.05b: nor a prune line" "pruned legacy" "$_o"
rm -rf "$LG1" "$LG2" "$LG3" "$LG4" "$LG5"

# ── E-233 (D-060 §4): the artefacts sync regenerates must not dirty the project ──
# The manifest is machine-local by construction — its hashes describe what THIS machine
# wrote — so committing one hands another machine a manifest that lies, and the prune
# above then trusts that lie. Ignoring it is therefore a correctness requirement, not
# just diff hygiene. `rein init` and `rein sync` add the patterns so a project cannot end up
# permanently dirty (or, worse, tracking one).
_gi() {
  # Run the real helper against a scratch repo. Sourced by extraction rather than by
  # running `rein sync`, which would need a whole provisioned workspace to reach the call.
  # E-448 (D-165 r1): the machine-local patterns come from shared/machine-local.list through
  # _machine_local_paths, lifted with it; the helper lookup resolves to this tree's src/shared.
  ( eval "$(sed -n '/^_ensure_generated_gitignore() {/,/^}/p;/^_machine_local_paths() {/,/^}/p' "$AI_BIN")"
    _rein_helper() { printf '%s' "${REPO_ROOT}/src/${1}"; }
    cd "$1" && _ensure_generated_gitignore "." ) 2>&1
}

T10="$(mktemp -d)"
assert_status 0 "E-233.01a: init wires the helper in" \
  bash -c "grep -q '_ensure_generated_gitignore \"\.\"' '$AI_BIN'"
# Pinned by the FUNCTION each call sits in, not by a count: E-270's `rein init --check`
# replays init in a scratch copy and is a legitimate third caller.
assert_status 0 "E-233.01b: sync wires it in too (do_sync and ensure_ai_templates)" \
  bash -c "grep < <(sed -n '/^do_sync() {/,/^}/p' '$AI_BIN') -q '_ensure_generated_gitignore \"\.\"' && grep < <(sed -n '/^ensure_ai_templates() {/,/^}/p' '$AI_BIN') -q '_ensure_generated_gitignore \"\.\"'"

# Outside a git work tree there is nothing to ignore — writing a .gitignore anyway would
# be litter in a directory the user never asked to be a repo.
_gi "$T10" >/dev/null 2>&1 || true
assert_status 1 "E-233.02a: a non-git directory gets no .gitignore" test -f "$T10/.gitignore"

G1="$T10/repo"; mkdir -p "$G1"; git -C "$G1" init -q .
_o="$(_gi "$G1")"
assert_status 0 "E-233.03a: a fresh repo gets the manifest pattern"      grep -qx '\*\*/_SYNC_MANIFEST.json' "$G1/.gitignore"
assert_status 0 "E-233.03b: and the skills index pattern"                grep -qx '\*\*/_SKILLS_INDEX.md' "$G1/.gitignore"
assert_status 0 "E-233.03c: and the blueprint index pattern"             grep -qx '\.ai/blueprints/_INDEX.md' "$G1/.gitignore"
assert_contains "E-233.03d: the addition is reported"                    "generated-artefact pattern" "$_o"
assert_status 0 "E-343.01: and the per-machine CI env allow-list (git check-ignore)" \
  git -C "$G1" check-ignore -q .ai/ci.local.json

# Idempotence is the whole point: init and sync both call this, on every run.
_before="$G1/.before"; cp "$G1/.gitignore" "$_before"
_gi "$G1" >/dev/null; _gi "$G1" >/dev/null
assert_status 0 "E-233.04a: repeated runs do not append again" \
  cmp -s "$_before" "$G1/.gitignore"

# A project that already ignores the artefact by bare name is ALREADY correct; adding a
# second, differently-spelled pattern for the same file is noise in someone else's file.
G2="$T10/named"; mkdir -p "$G2"; git -C "$G2" init -q .
# E-290 adds .claude/settings.json to the generated set (matched by full path); E-333 adds
# .ai/start.local.json (one developer's account binding, matched by base name); E-342 adds
# .ai/.last-import-blob (this machine's imported state.json blob id); E-343 .ai/ci.local.json;
# E-507 .claude/rules/rulings (full path).
printf '_SKILLS_INDEX.md\n_SYNC_MANIFEST.json\n_INDEX.md\n.claude/settings.json\nstart.local.json\n.last-import-blob\nci.local.json\n.claude/rules/rulings\n' > "$G2/.gitignore"
_gi "$G2" >/dev/null
assert_status 0 "E-233.05a: an equivalent existing rule suppresses the append" \
  bash -c "[ \"\$(grep -c . '$G2/.gitignore' | tr -d ' ')\" -eq 8 ]"

# NON-VACUITY for 05a: a mere mention in a COMMENT is not an ignore rule, so the same
# fixture minus the real rules must still gain the pattern. Without this, 05a would pass
# just as well if the helper had stopped writing anything at all.
G3="$T10/comment"; mkdir -p "$G3"; git -C "$G3" init -q .
printf '# TODO: ignore _SYNC_MANIFEST.json and _SKILLS_INDEX.md and _INDEX.md\n' > "$G3/.gitignore"
_gi "$G3" >/dev/null
assert_status 0 "E-233.05b: a commented-out mention does not count (non-vacuity)" \
  grep -qx '\*\*/_SYNC_MANIFEST.json' "$G3/.gitignore"

# A .gitignore with no final newline: appending naively rewrites the project's LAST RULE
# into something else entirely, which is a silent change to their ignore semantics.
G4="$T10/nonl"; mkdir -p "$G4"; git -C "$G4" init -q .
printf 'node_modules' > "$G4/.gitignore"
_gi "$G4" >/dev/null
assert_status 0 "E-233.06a: a missing trailing newline does not splice the last rule" \
  grep -qx 'node_modules' "$G4/.gitignore"
assert_status 0 "E-233.06b: and the pattern still lands"  grep -qx '\*\*/_SYNC_MANIFEST.json' "$G4/.gitignore"

# This repo is the reference project: the patterns are already present, so a sync here
# must be a no-op. If this fails, `rein sync` would start dirtying the framework tree.
#
# Run against a COPY, never against $REPO_ROOT itself. A test that invokes a file-writing
# helper on the repository under test will, the first time the helper regresses, silently
# edit the real .gitignore and then pass on the next run because it fixed its own input.
G5="$T10/reference"; mkdir -p "$G5"; git -C "$G5" init -q .
cp "$REPO_ROOT/.gitignore" "$G5/.gitignore"
_gi "$G5" >/dev/null
assert_status 0 "E-233.07a: the framework repo's own rules need no change" \
  cmp -s "$REPO_ROOT/.gitignore" "$G5/.gitignore"

rm -rf "$T1" "$T2" "$T3" "$T4" "$T5" "$T6" "$T7" "$T8" "$T9" "$T10"


# ── E-282 (from path_rules — E-302): path-scoped .claude/rules/ ──
# E-282 (D-075 §Component 2, D-080 ruling 5): path-scoped
# .claude/rules/.
#
# Rules that matter for one part of the tree left the bootloaders for src/claude/rules/*.md
# with a `paths:` frontmatter list; Claude Code loads one when a matching file is read.
# This suite pins: every rule carries a non-empty, well-formed `paths:` list; the four
# mapped trees are covered; the bootloaders shrank (ENGINEER.md ≥ 25% vs E-275, ARCHITECT.md
# no larger); provisioning never overwrites a rule sync cannot prove it wrote; `rein sync`
# provisions .claude/rules/; `rein doctor` reports it.
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
RULES="${REPO_ROOT}/src/claude/rules"
SM="${REPO_ROOT}/src/shared/sync-manifest.mjs"
AI_BIN="${REPO_ROOT}/src/bin/rein"


# ── E-282.1: every rule has a valid, non-empty paths: list ──────────────────
_corpus="$(corpus_or_fail 5 "$RULES" -- -name '*.md')"
assert_status 0 "E-282.01a: the rules corpus is built (>= 5 rule files)" test $? -eq 0
_paths_of() {  # <rule file> → one glob per line; exit 1 when the frontmatter is malformed
  python3 - "$1" <<'PY'
import sys, re
s = open(sys.argv[1], encoding="utf-8").read()
m = re.match(r"^---\n(.*?)\n---\n", s, re.S)
if not m: sys.exit(1)
lines = m.group(1).splitlines()
if not lines or lines[0].strip() != "paths:": sys.exit(1)
globs = []
for ln in lines[1:]:
    g = re.match(r'^\s+-\s+"([^"]+)"\s*$', ln)
    if not g: sys.exit(1)          # anything else in the block is not the documented shape
    globs.append(g.group(1))
if not globs or not s[m.end():].strip(): sys.exit(1)
print("\n".join(globs))
PY
}
_all_globs=""
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  g="$(_paths_of "$f")"; rc=$?
  assert_status 0 "E-282.01b: $(basename "$f") has a non-empty paths: list and a body" test "$rc" -eq 0 -a -n "$g"
  _all_globs+="${g}"$'\n'
done <<< "$_corpus"
for want in 'src/**' 'tests/**' 'src/mcp/**' 'hooks/**' '.ai/**'; do
  assert_contains "E-282.01c: a rule is scoped to ${want}" "$want" "$_all_globs"
done
_neg="$(mktemp -d)"; printf -- '---\npaths:\n---\nbody\n' > "$_neg/empty.md"
assert_status 1 "E-282.01d: the checker rejects an empty paths: list (non-vacuity)" _paths_of "$_neg/empty.md"

# ── E-282.2: the bootloaders shrank (D-080 ruling 5) ────────────────────────
# Baselines at E-275 (eed6094): ENGINEER.md 9,259 bytes, ARCHITECT.md 7,696 bytes.
_eng="$(wc -c < "${REPO_ROOT}/ENGINEER.md" | tr -d ' ')"
_arch="$(wc -c < "${REPO_ROOT}/ARCHITECT.md" | tr -d ' ')"
echo "    ENGINEER.md ${_eng} bytes (limit 6944), ARCHITECT.md ${_arch} bytes (limit 7696)"
assert_status 0 "E-282.02a: ENGINEER.md is >= 25% shorter than at E-275" test "$_eng" -le 6944
assert_status 0 "E-282.02b: ARCHITECT.md is not larger than at E-275" test "$_arch" -le 7696
for f in ENGINEER.md ARCHITECT.md; do
  assert_status 0 "E-282.02c: root ${f} matches its template" diff -q "${REPO_ROOT}/${f}" "${REPO_ROOT}/src/templates/${f}"
  assert_status 1 "E-282.02d: ${f} no longer carries the moved path-scoped rules" \
    grep -qE 'Never move bookkeeping with|presumed REAL until' "${REPO_ROOT}/${f}"
done
assert_status 0 "E-282.02e: ENGINEER.md points at the path-scoped rules" grep -q '.claude/rules/' "${REPO_ROOT}/ENGINEER.md"

# ── E-282.3: provisioning never overwrites what sync cannot prove it wrote ──
_sm() { node --no-warnings "$SM" "$@" 2>&1; }
T="$(mktemp -d)"; S="$T/src"; D="$T/dst"; mkdir -p "$S"
printf -- '---\npaths:\n  - "src/**"\n---\nv1 a\n' > "$S/a.md"
printf -- '---\npaths:\n  - "tests/**"\n---\nv1 b\n' > "$S/b.md"
mkdir -p "$D"; printf 'my own rule\n' > "$D/b.md"; printf 'team rule\n' > "$D/team.md"
_o="$(_sm provision "$S" "$D")"
assert_status 0 "E-282.03a: a fresh rule is provisioned" cmp -s "$S/a.md" "$D/a.md"
assert_contains "E-282.03b: a same-named user rule is NOT overwritten" "my own rule" "$(cat "$D/b.md")"
assert_contains "E-282.03c: and the keep is reported as user-authored" "b.md — not written by sync (user-authored)" "$_o"
assert_status 0 "E-282.03d: a user rule outside the source set survives" test -f "$D/team.md"
assert_status 1 "E-282.03e: the manifest does not claim the kept user rule" grep -q '"b.md"' "$D/_SYNC_MANIFEST.json"
printf -- '---\npaths:\n  - "src/**"\n---\nv2 a\n' > "$S/a.md"
_sm provision "$S" "$D" >/dev/null
assert_status 0 "E-282.03f: a sync-written, unedited rule is updated when the source changes" cmp -s "$S/a.md" "$D/a.md"
printf 'local edit\n' >> "$D/a.md"
printf -- '---\npaths:\n  - "src/**"\n---\nv3 a\n' > "$S/a.md"
_o="$(_sm provision "$S" "$D")"
assert_contains "E-282.03g: an edited sync-written rule is kept, not clobbered" "local edit" "$(cat "$D/a.md")"
assert_contains "E-282.03h: and reported as modified" "a.md — modified since sync wrote it" "$_o"
rm -f "$D/a.md"; printf -- '---\npaths:\n  - "x/**"\n---\nold\n' > "$S/old.md"
_sm provision "$S" "$D" >/dev/null; rm -f "$S/old.md"
_o="$(_sm provision "$S" "$D")"
assert_status 1 "E-282.03i: a retired rule sync wrote and nobody edited is pruned" test -f "$D/old.md"
assert_status 0 "E-282.03j: the team rule still survives the prune" test -f "$D/team.md"
_sm provision "$S" "$D" --no-prune >/dev/null
assert_status 0 "E-282.03k: --no-prune provisions without removing" test -f "$D/team.md"

# ── E-282.4: rein sync provisions .claude/rules/ and rein doctor reports it ────
# `rein sync` reads rules from the INSTALL MIRROR. Under `rein ci run` the mirror is installed
# from the commit; a working tree may predate E-282 — a recorded SKIP, never a fake result.
if [[ -d "${_RH}/.rein/claude/rules" ]]; then
  TA="$(mktemp -d)"; on_exit "rm -rf '$TA'"; mkdir -p "$TA/.ai"
  cat > "$TA/.ai/roles.json" <<'JSON'
{ "roles": { "architect": {"provider":"claude","pane_identifier":"1","model":"fable"},
             "engineer":  {"provider":"claude","pane_identifier":"0","model":"opus"} } }
JSON
  _o="$(cd "$TA" && HOME="$_RH" bash "$AI_BIN" sync 2>&1)"
  _n_src="$(find -L "${_RH}/.rein/claude/rules" -name '*.md' | wc -l | tr -d ' ')"
  _n_dst="$(find "$TA/.claude/rules" -name '*.md' 2>/dev/null | wc -l | tr -d ' ')"
  assert_status 0 "E-282.04a: rein sync provisions every shipped rule (${_n_dst}/${_n_src})" test "$_n_dst" -eq "$_n_src" -a "$_n_src" -ge 5
  assert_contains "E-282.04b: and says so" "path-scoped rule(s)" "$_o"
  _d="$(cd "$TA" && HOME="$_RH" bash "$AI_BIN" doctor 2>&1)"
  assert_contains "E-282.04c: rein doctor reports the rules current" "path-scoped rule(s) current" "$_d"
  rm -f "$TA/.claude/rules/"*.md
  _d="$(cd "$TA" && bash "$AI_BIN" doctor 2>&1)"
  assert_contains "E-282.04d: rein doctor reports missing rules with the fix" "missing — run: rein sync" "$_d"
else
  _skip "E-282.04: rein sync / doctor end to end — the install mirror predates E-282 (run: bash install-rein.sh)"
fi

# ── E-507 (D-191 r8): sync makes the link to the ruling views, only where there is an index ──
# The link modes first through the helper rein calls (no install mirror needed), then one real
# `rein sync` where the mirror has it.
RK="$(mktemp -d)"; on_exit "rm -rf '$RK'"; mkdir -p "$RK/.ai" "$RK/.claude/rules"
_rk() { node --no-warnings "${REPO_ROOT}/src/shared/rulings-link.mjs" "$1" "$RK" 2>&1; }
_rk_link() { readlink "$RK/.claude/rules/rulings" 2>/dev/null; }
assert_status 0 "E-507.01: no index — no link, no .ai/rulings/, no line from sync or doctor" \
  test -z "$(_rk sync)$(_rk doctor)$(_rk_link)" -a ! -e "$RK/.ai/rulings"
echo index > "$RK/.ai/RULINGS.md"
assert_contains "E-507.02: doctor names the missing link and the fix" "✗ [RULINGS_LINK] .claude/rules/rulings is not linked" "$(_rk doctor)"
assert_status 0 "E-507.02b: …and rein init --check has the link as a pending change" test "$(_rk pending)" = "link     .claude/rules/rulings"
assert_contains "E-507.03a: with an index sync makes the link and names it and its target" ".claude/rules/rulings → ../../.ai/rulings" "$(_rk sync)"
assert_status 0 "E-507.03b: …relative, to a real .ai/rulings/" test "$(_rk_link)" = "../../.ai/rulings" -a -d "$RK/.claude/rules/rulings/" -a ! -L "$RK/.ai/rulings"
assert_status 0 "E-507.04: a second sync prints and changes nothing" test -z "$(_rk sync)" -a "$(_rk_link)" = "../../.ai/rulings"
assert_contains "E-507.05: doctor reports the link" "✓ .claude/rules/rulings → ../../.ai/rulings" "$(_rk doctor)"
printf 'a view\n' > "$RK/.ai/rulings/x.md"
_o="$(_sm provision "${REPO_ROOT}/src/claude/rules" "$RK/.claude/rules")"
assert_not_contains "E-507.06a: the rule provisioner does not report the link" "rulings" "$_o"
assert_status 0 "E-507.06b: …nor prune it" test "$(_rk_link)" = "../../.ai/rulings" -a -f "$RK/.ai/rulings/x.md"
rm "$RK/.ai/RULINGS.md"
assert_contains "E-507.07a: the index is gone — doctor warns" "! [RULINGS_LINK]" "$(_rk doctor)"
assert_status 0 "E-507.07d: …init --check has the removal as pending" test "$(_rk pending)" = "unlink   .claude/rules/rulings"
assert_contains "E-507.07b: …and sync removes the link" "removed link .claude/rules/rulings" "$(_rk sync)"
assert_status 0 "E-507.07c: …and not its target" test -z "$(_rk_link)" -a -f "$RK/.ai/rulings/x.md"
echo index > "$RK/.ai/RULINGS.md"
mkdir "$RK/.claude/rules/rulings"; echo mine > "$RK/.claude/rules/rulings/mine.md"
assert_contains "E-507.08a: a directory of that name is kept and reported" "is not the link Rein makes — kept" "$(_rk sync)"
assert_status 0 "E-507.08b: …with its content" test "$(cat "$RK/.claude/rules/rulings/mine.md")" = mine -a ! -L "$RK/.claude/rules/rulings"
rm -r "$RK/.claude/rules/rulings"; ln -s ../../elsewhere "$RK/.claude/rules/rulings"
_rk sync >/dev/null
assert_status 0 "E-507.08c: …and so is a link with another target" test "$(_rk_link)" = "../../elsewhere"
assert_status 0 "E-507.08d: …and a kept entry is no pending change" test -z "$(_rk pending)"
rm "$RK/.claude/rules/rulings"; rmdir "$RK/.claude/rules"; mkdir "$RK/outside"; ln -s ../outside "$RK/.claude/rules"
_rk sync >/dev/null
assert_status 0 "E-507.08e: a .claude/rules that is itself a link gets nothing written through it" test -z "$(ls -A "$RK/outside")"
G6="$RK/repo"; mkdir -p "$G6"; git -C "$G6" init -q .; printf '.ai/rulings/\n' > "$G6/.gitignore"
_gi "$G6" >/dev/null
assert_status 0 "E-507.09: a line for .ai/rulings/ does not stand for the link's own pattern" grep -qx '\.claude/rules/rulings' "$G6/.gitignore"
if [[ -f "${_RH}/.rein/shared/rulings-link.mjs" ]]; then
  TL="$(mktemp -d)"; on_exit "rm -rf '$TL'"; mkdir -p "$TL/.ai"; git -C "$TL" init -q .
  printf '{ "roles": { "architect": {"provider":"claude"}, "engineer": {"provider":"claude"} } }\n' > "$TL/.ai/roles.json"
  echo index > "$TL/.ai/RULINGS.md"
  _tl_check() { ( cd "$TL" && HOME="$_RH" bash "$AI_BIN" init --check 2>&1 ); }
  assert_contains "E-507.10a: rein init --check lists the missing link" "link     .claude/rules/rulings" "$(_tl_check)"
  mkdir -p "$TL/.claude/rules/rulings"
  assert_not_contains "E-507.10b: …and not an entry of that name that init keeps" ".claude/rules/rulings" "$(_tl_check)"
  rmdir "$TL/.claude/rules/rulings"
  ( cd "$TL" && HOME="$_RH" bash "$AI_BIN" sync ) >/dev/null 2>&1
  assert_status 0 "E-507.10: rein sync makes the link, and git ignores it" \
    bash -c "[[ \"\$(readlink '$TL/.claude/rules/rulings')\" == ../../.ai/rulings ]] && git -C '$TL' check-ignore -q .claude/rules/rulings"

  # ── E-509 (D-193 r1, r2; F-E507-5, F-E507-4): a linked .claude or .claude/rules is not written
  # through by the dry run, and the ruling link is not promised there. Extends E-507.10 and 08e.
  LK="$(mktemp -d)"; on_exit "rm -rf '$LK'"
  _lk_proj() {  # <dir> — a project with an index, as E-507.10 builds it
    mkdir -p "$1/.ai"; git -C "$1" init -q .
    printf '{ "roles": { "architect": {"provider":"claude"}, "engineer": {"provider":"claude"} } }\n' > "$1/.ai/roles.json"
    echo index > "$1/.ai/RULINGS.md"
  }
  _lk_check() { ( cd "$1" && HOME="$_RH" bash "$AI_BIN" init --check 2>&1 ); }
  _lk_tree() { ( cd "$1" && find . | LC_ALL=C sort && find . -type f -exec cksum {} + | LC_ALL=C sort ); }
  _lk_proj "$LK/p1"; mkdir -p "$LK/out1"; echo '{"mine":1}' > "$LK/out1/settings.json"
  ln -s "$LK/out1" "$LK/p1/.claude"
  _before="$(_lk_tree "$LK/out1")"; _o="$(_lk_check "$LK/p1")"
  assert_status 0 "E-509.01: --check with .claude an absolute link leaves settings.json there byte-identical, and adds nothing" \
    test "$(cat "$LK/out1/settings.json")" = '{"mine":1}' -a "$(_lk_tree "$LK/out1")" = "$_before"
  assert_contains "E-509.01b: …and one line names .claude as not checked" "not checked: .claude is a link" "$_o"
  # F-E509-1: the link's target is the project's text, so the line never prints it.
  _lk_proj "$LK/p5"; mkdir -p "$LK/out5"$'\e[2K'; ln -s "$LK/out5"$'\e[2K' "$LK/p5/.claude"
  _o="$(_lk_check "$LK/p5")"
  assert_status 0 "E-509.05: the not-checked line carries no byte of the link's target (an ESC there)" \
    bash -c '[[ "$1" == *"not checked: .claude is a link"* && "$1" != *$'"'"'\e'"'"'* && "$1" != *out5* ]]' _ "$_o"
  _lk_proj "$LK/p2";mkdir -p "$LK/p2/.claude" "$LK/out2"; echo '{"mine":2}' > "$LK/out2/settings.json"
  ln -s "$LK/out2" "$LK/p2/.claude/rules"
  _before="$(_lk_tree "$LK/out2")"; _o="$(_lk_check "$LK/p2")"
  assert_status 0 "E-509.02: --check with .claude/rules an absolute link writes nothing there" \
    test "$(cat "$LK/out2/settings.json")" = '{"mine":2}' -a "$(_lk_tree "$LK/out2")" = "$_before"
  assert_contains "E-509.02b: …and names .claude/rules as not checked" "not checked: .claude/rules is a link" "$_o"
  _lk_proj "$LK/p3"; mkdir -p "$LK/out3"; ln -s "$LK/out3" "$LK/p3/.claude"
  _o="$(node --no-warnings "${REPO_ROOT}/src/shared/rulings-link.mjs" sync "$LK/p3" 2>&1)"
  assert_status 0 "E-509.03: the link module run alone makes nothing in a linked .claude without rules/" \
    test -z "$(ls -A "$LK/out3")" -a ! -e "$LK/p3/.ai/rulings"
  _lk_proj "$LK/p4"; mkdir -p "$LK/out4"; ln -s ../out4 "$LK/p4/.claude"
  _o="$(_lk_check "$LK/p4")"
  assert_not_contains "E-509.04: with a relative link at .claude, --check lists no link change" "link     .claude/rules/rulings" "$_o"

  # ── E-510 (D-194 r3 to r5; F-E509-2, T-INITCHECK-001): a link inside .claude is not written
  # through by the dry run, and its output carries no control byte. Extends E-509.01 to .05.
  _lk_proj "$LK/p6"; mkdir -p "$LK/p6/.claude" "$LK/out6"; echo '{"mine":6}' > "$LK/out6/settings.json"
  ln -s "$LK/out6/settings.json" "$LK/p6/.claude/settings.json"
  _before="$(_lk_tree "$LK/out6")"; _o6="$(_lk_check "$LK/p6")"
  assert_status 0 "E-510.01: --check with .claude/settings.json an absolute link leaves that file byte-identical" \
    test "$(cat "$LK/out6/settings.json")" = '{"mine":6}' -a "$(_lk_tree "$LK/out6")" = "$_before"
  _lk_proj "$LK/p7"; mkdir -p "$LK/p7/.claude" "$LK/out7"; echo 'index' > "$LK/out7/_SKILLS_INDEX.md"
  ln -s "$LK/out7" "$LK/p7/.claude/agents"
  _before="$(_lk_tree "$LK/out7")"; _o7="$(_lk_check "$LK/p7")"
  assert_status 0 "E-510.02: --check with .claude/agents an absolute link leaves that directory's listing and checksums unchanged" \
    test "$(_lk_tree "$LK/out7")" = "$_before"
  assert_status 0 "E-510.03: both runs print 'not checked: 1 link(s) inside .claude' and no refresh line for the linked path" \
    bash -c '[[ "$1" == *"not checked: 1 link(s) inside .claude"* && "$2" == *"not checked: 1 link(s) inside .claude"* \
      && "$1" != *"refresh  .claude/settings.json"* && "$2" != *"refresh  .claude/agents"* ]]' _ "$_o6" "$_o7"
  _lk_proj "$LK/p8"; printf '{ "project": { "rein_version": "0.1\\u001b[2K" }, "tasks": [] }\n' > "$LK/p8/.ai/state.json"
  _o="$(_lk_check "$LK/p8")"
  assert_status 0 "E-510.04: an ESC in project.rein_version reaches no byte of the --check output" \
    bash -c '[[ "$1" == *"rein init --check"* && "$1" != *$'"'"'\e'"'"'* ]]' _ "$_o"
else
  _skip "E-507.10: rein sync end to end — the install mirror predates E-507 (run: bash install-rein.sh)"
fi

# E-282.5 (the cache blob excludes rules) was deleted by E-460: the SessionStart hook no longer
# injects the cache blob; hooks_surface_test.sh S03 pins the brief's content and its 2 KB cap.

rm -rf "$T" "$_neg"


# ── E-52 (from mcp_doc_sync — E-302): MCP registry docs are generated ──
# Tests for E-52 MCP Registry Auto-Generation.
#
# Verifies the contract demanded by drift-resolution-2026.md
# §"Auto-Generated Documentation":
#   • scripts/generate_mcp_docs.mjs exists and emits deterministic output.
#   • The committed .ai/blueprints/mcp.md is byte-identical to a fresh
#     generator run — i.e. nobody hand-edited it (CI gate).
#   • src/mcp/shared/mcp-domains.mjs is the single DOMAINS source the
#     generator reads (the router that shared it was retired by E-277).
#   • bin/rein do_sync() invokes _regenerate_mcp_docs.
#   • install-rein.sh ships scripts/ to ~/.rein/scripts/ so downstream
#     projects can regenerate too.
#   • Generator is fail-open: a malformed registry warns but exits 0.
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
GEN="${REPO_ROOT}/scripts/generate_mcp_docs.mjs"
DOMAINS_MJS="${REPO_ROOT}/src/mcp/shared/mcp-domains.mjs"
MCP_MD="${REPO_ROOT}/.ai/blueprints/mcp.md"
BIN_AI="${REPO_ROOT}/src/bin/rein"
INSTALLER="${REPO_ROOT}/install-rein.sh"


# ── T-MCPDOC-S01: generator + DOMAINS source exist ───────────────────────────
echo ""
echo "  [T-MCPDOC-S01] generator + DOMAINS source files present"

assert_status 0 "scripts/generate_mcp_docs.mjs exists"  test -f "$GEN"
assert_status 0 "src/mcp/shared/mcp-domains.mjs exists" test -f "$DOMAINS_MJS"
assert_status 0 "DOMAINS exported from shared module" \
  grep -qE 'export const DOMAINS' "$DOMAINS_MJS"

# Single source of truth — the generator imports DOMAINS rather than declaring a copy.
assert_status 0 "generator imports from shared mcp-domains" \
  grep -qE 'mcp-domains\.mjs' "${REPO_ROOT}/scripts/generate_mcp_docs.mjs"

assert_status 1 "generator does NOT redeclare DOMAINS locally" \
  grep -qE '^const DOMAINS = \{' "${REPO_ROOT}/scripts/generate_mcp_docs.mjs"

# ── T-MCPDOC-S02: committed mcp.md is in sync with generator output ──────────
echo ""
echo "  [T-MCPDOC-S02] mcp.md byte-identical to generator output (CI gate)"

# Regenerate to a temp file so subsequent assertions can grep it directly.
TMP_OUT="$(mktemp)"
node "$GEN" --check > "$TMP_OUT" 2>/dev/null

assert_status 0 "generator output matches committed .ai/blueprints/mcp.md" \
  diff -q "$TMP_OUT" "$MCP_MD"

# Generator output sanity: header marker and expected domains.
assert_status 0 "output carries the AUTO-GENERATED marker" \
  grep -qE 'AUTO-GENERATED by scripts/generate_mcp_docs\.mjs' "$TMP_OUT"

assert_status 0 "output includes the State domain heading" \
  grep -qE '^## State$' "$TMP_OUT"

# E-277 (D-075): the retired router is in neither the registry nor the generated doc.
assert_status 1 "output no longer lists the retired mcp-router" \
  grep -q 'mcp-router' "$TMP_OUT"

rm -f "$TMP_OUT"

# ── T-MCPDOC-S03: bin/rein do_sync() invokes the regenerator ──────────────────
echo ""
echo "  [T-MCPDOC-S03] bin/rein wires _regenerate_mcp_docs into do_sync()"

assert_status 0 "bin/rein defines _regenerate_mcp_docs()" \
  grep -qE '^_regenerate_mcp_docs\(\)' "$BIN_AI"

assert_status 0 "do_sync() body invokes _regenerate_mcp_docs" \
  python3 -c "
import re,sys
src=open('${BIN_AI}').read()
m=re.search(r'^do_sync\(\)\s*\{(.*?)^\}', src, re.S|re.M)
sys.exit(0 if m and '_regenerate_mcp_docs' in m.group(1) else 1)
"

# Helper must guard on `node` availability (fail-open).
assert_status 0 "_regenerate_mcp_docs guards on node availability" \
  grep -qE 'command -v node' "$BIN_AI"

# E-223: install-first via the shared helper (was cwd-relative first).
assert_status 0 "helper resolves the generator via the shared install-first locator" \
  grep -q '_rein_helper scripts/generate_mcp_docs.mjs' "$BIN_AI"

# ── T-MCPDOC-S04: install-rein.sh ships scripts/ ────────────────────────────
echo ""
echo "  [T-MCPDOC-S04] install-rein.sh ships scripts/ to ~/.rein/scripts/"

# E-304: one staged pass from the source tree, then a live sync (rsync, or the atomic cp fallback).
assert_status 0 "installer stages scripts/ from the source tree" \
  grep -qF '_stage_one "${REPO_DIR}/scripts" "${_STAGE}/scripts"' "$INSTALLER"

assert_status 0 "installer syncs the staged scripts/ live" \
  grep -qF '_live_one scripts' "$INSTALLER"

# ── T-MCPDOC-S05: fail-open behaviour on broken registry ────────────────────
echo ""
echo "  [T-MCPDOC-S05] generator fail-open against malformed registry"

SBOX="$(mktemp -d)"
mkdir -p "$SBOX/.ai/blueprints" "$SBOX/src/config"
echo '{ this is not json' > "$SBOX/src/config/registry.json"

# Run generator in a subshell with CWD set to the sandbox. The script's
# locator will resolve the local registry first and hit a parse error;
# the parse error path must exit 0 (fail-open) so `rein sync` continues.
EXIT_CODE=0
( cd "$SBOX" && node "$GEN" >/dev/null 2>&1 ) || EXIT_CODE=$?
assert_status 0 "generator exits 0 on malformed registry (fail-open)" \
  test "$EXIT_CODE" -eq 0

rm -rf "$SBOX"

# ── T-MCPDOC-S06: --check mode is read-only ─────────────────────────────────
echo ""
echo "  [T-MCPDOC-S06] --check mode does not modify mcp.md"

# E-236: `file_mtime` instead of a `stat -f … || stat -c …` chain. On Linux the BSD form
# means --file-system, so GNU stat printed a whole filesystem REPORT for the operand and
# exited non-zero — and the `||` inside one substitution captured BOTH outputs. The
# resulting blob contains free-block counts, which change as the machine works, so BEFORE
# and AFTER differed even though --check never touched the file. That is why this assertion
# flaked on CI (master run 34387218090) while passing on macOS, where the BSD form succeeds
# first and the GNU form is never reached. Same defect as E-229's `_self_stamp`.
MCP_MTIME_BEFORE="$(file_mtime "$MCP_MD")"
node "$GEN" --check >/dev/null 2>&1
MCP_MTIME_AFTER="$(file_mtime "$MCP_MD")"
assert_status 0 "mcp.md mtime unchanged after --check run" \
  test "$MCP_MTIME_BEFORE" = "$MCP_MTIME_AFTER"

echo ""


# ── (from registry_sync — E-302): source registry vs install layer drift guard ──
# The checks live once in tests/tools/registry-drift.sh: the pre-commit hook RUNS that file on a
# commit touching the registry; here it is SOURCED, so its assertions count in this suite. Its
# paths are relative to the repository root.
pushd "$REPO_ROOT" >/dev/null
source "${REPO_ROOT}/tests/tools/registry-drift.sh"
popd >/dev/null


# ── P-15 (from mcp — E-302): generate_mcp_json ──
# generate_mcp_json tests (P-15 / §22)
REPO_ROOT="${SCRIPT_DIR}/../.."
REGISTRY="${REPO_ROOT}/src/config/registry.json"


# registry.json exists and is valid JSON
assert_exists "$REGISTRY"
out=$(python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$REGISTRY" 2>&1)
assert_status 0 "registry.json is valid JSON" python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$REGISTRY"

# registry has mcp_servers key
out=$(python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print('ok' if 'mcp_servers' in d else 'missing')" "$REGISTRY")
assert_contains "registry has mcp_servers key" "ok" "$out"

# All path-based servers have index.js listed in their path value
out=$(python3 - "$REGISTRY" <<'PY'
import json, sys
reg = json.load(open(sys.argv[1]))
bad = [n for n, v in reg.get("mcp_servers", {}).items() if "path" in v and not v["path"].endswith("index.js")]
print("ok" if not bad else f"bad: {bad}")
PY
)
assert_contains "all custom servers reference index.js" "ok" "$out"

# generate_mcp_json produces valid JSON with mcpServers key in a temp dir
TMP_DIR=$(mktemp -d)
on_exit 'rm -rf "$TMP_DIR"'

# Simulate generate_mcp_json by sourcing the relevant logic inline
python3 - "$REGISTRY" "${TMP_DIR}/.mcp.json" "$HOME" "${HOME}/.rein" <<'PY'
import json, os, sys
registry_path, mcp_path, home, rein = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

servers = {}   # E-467 (D-170 r5): the third-party filesystem and memory entries are retired

if os.path.exists(registry_path):
    with open(registry_path) as f:
        reg = json.load(f)
    for name, info in reg.get("mcp_servers", {}).items():
        if "path" in info:
            abs_path = os.path.join(rein, "mcp", name, "index.js")
            servers[name] = {"command": "node", "args": [abs_path]}

with open(mcp_path, "w") as f:
    json.dump({"mcpServers": servers}, f, indent=2)
    f.write("\n")
PY

assert_exists "${TMP_DIR}/.mcp.json"

mcp_out=$(python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print('ok' if 'mcpServers' in d else 'missing')" "${TMP_DIR}/.mcp.json")
assert_contains ".mcp.json has mcpServers key" "ok" "$mcp_out"

# Verify trailing newline exists
last_char=$(tail -c 1 "${TMP_DIR}/.mcp.json" | wc -c)
assert_contains ".mcp.json ends with newline" "1" "$last_char"

# Verify custom servers from registry appear in .mcp.json
registry_custom=$(python3 -c "
import json,sys
reg=json.load(open(sys.argv[1]))
names=[n for n,v in reg.get('mcp_servers',{}).items() if 'path' in v]
print(','.join(names))
" "$REGISTRY")

mcp_keys=$(python3 -c "
import json,sys
d=json.load(open(sys.argv[1]))
print(','.join(d['mcpServers'].keys()))
" "${TMP_DIR}/.mcp.json")

for name in $(echo "$registry_custom" | tr ',' ' '); do
  assert_contains ".mcp.json contains registry server: $name" "$name" "$mcp_keys"
done

# E-98: task-synchronizer-mcp must list verify_markdown_sync (archive_done_tasks retired, D-172 r14)
tsync_tools=$(python3 -c "
import json, sys
reg = json.load(open(sys.argv[1]))
tsync = reg.get('mcp_servers', {}).get('task-synchronizer-mcp', {})
tools = tsync.get('allowed-tools', [])
print(','.join(tools))
" "$REGISTRY")
assert_contains "E-98: registry lists verify_markdown_sync" "verify_markdown_sync" "$tsync_tools"
assert_not_contains "D-172.r14d: registry no longer lists archive_done_tasks" "archive_done_tasks" "$tsync_tools"


# ── E-283 (from skill_prune — E-302): retired wrapper skills stay retired ──
# E-283 (D-075, .ai/blueprints/native-first.md §Component 4): the
# skills that duplicated a native command or a single MCP tool are retired.
#
# Formerly cli_wrapper_skills_test.sh (E-178), which asserted that five of these wrappers
# EXISTED. They were thin skills over one MCP tool each, and every description loaded at
# every session start; the MCP tool is directly callable, and ai-compact duplicated
# Claude Code's /compact and auto-compact. This suite now asserts the opposite, and that
# the retirement is complete:
#
#   * no canonical source and no tracked .claude mirror remains;
#   * the canonical skill count is pinned (3 since E-489);
#   * no rulefile, template, skill, agent or MCP server still names one — the only places
#     the names may appear are the legacy registry (which must, so `rein clean` can remove
#     the provisioned copies), .ai/archive, CHANGELOG and this suite;
#   * each has a legacy-registry entry that is safe ONLY by hash (known_hashes present);
#   * rein-archive carries the SESSION.md distillation ai-compact used to own, and the
#     rulefiles point at /compact and at the context-health tool directly.
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"


RETIRED=(ai-compact ai-analyze ai-cluster ai-context-check ai-dispatch ai-sync-verify ai-topic)
PATTERN="$(IFS='|'; echo "${RETIRED[*]}")"

for n in "${RETIRED[@]}"; do
  assert_status 1 "E-283.01: ${n} has no canonical source" \
    bash -c "compgen -G '${REPO_ROOT}/src/*/skills/${n}' >/dev/null"   # not ls: GNU ls exits 2 on a missing path, BSD 1
  assert_status 1 "E-283.01: ${n} has no tracked .claude mirror" test -e "${REPO_ROOT}/.claude/skills/${n}"
done

# Every canonical skill root under src/ (shared, claude, architect, …).
_n="$(cd "$REPO_ROOT" && find src -path '*/node_modules' -prune -o -name SKILL.md -print | wc -l | tr -d ' ')"
# E-430 (D-159 r5): rein-digest and digest_updater retired — 43 → 41. E-464 retired review_synthesizer
# (40, this count was not moved then); E-460 removed rein-preflight — 39. E-467 (D-170 r4: at most 6)
# kept blueprint-writer, rein-review, rein-debug, rein-test and release-manager — 5; E-489 (D-182)
# cut rein-debug and rein-test — 3, plus the src/templates/SKILL.md template this count has
# always included — 4.
assert_status 0 "E-283.02: 3 canonical skills + the template (got ${_n})" test "$_n" -eq 4

# Every mention outside the permitted places is a leftover reference.
_hits="$(cd "$REPO_ROOT" && git grep -lE "(${PATTERN})" -- . \
  ':!.ai' ':!CHANGELOG.md' ':!plans' ':!src/config/legacy-artefacts.json' ':!tests/suites/rein_sync_test.sh' 2>/dev/null || true)"
assert_status 0 "E-283.03: no file outside the registry, .ai/, plans/ and CHANGELOG names a retired skill${_hits:+ (found: ${_hits//$'\n'/, })}" \
  test -z "$_hits"
# …and the grep itself saw the tree (a git grep that failed would also return nothing).
assert_status 0 "E-283.03b: the reference scan read the tree" \
  bash -c "cd '$REPO_ROOT' && grep < <(git grep -l 'rein-archive' -- src) -q ."

REG="${REPO_ROOT}/src/config/legacy-artefacts.json"
for n in "${RETIRED[@]}"; do
  assert_status 0 "E-283.04: ${n} has a hash-evidenced legacy-registry entry" \
    python3 -c 'import json,sys
d=json.load(open(sys.argv[1])); n=sys.argv[2]
e=[x for x in d["entries"] if x["path"]==f".claude/skills/{n}/SKILL.md"]
assert len(e)==1 and e[0]["class"]=="safe" and e[0].get("known_hashes"), e' "$REG" "$n"
done
assert_status 0 "E-283.04b: the registry still loads" \
  node --no-warnings -e "import('${REPO_ROOT}/src/shared/legacy-registry.mjs').then(m=>m.loadRegistry('${REG}'))"

# E-283.05a-b (the rein-archive skill distilled SESSION.md) went with the skill (E-467, D-170 r5):
# `rein archive --logs` moves SESSION.md now (state_archive_test E-467.02).
# E-283.06 (ENGINEER.md calls check_context_health) and E-283.07 (the rulefiles' Ephemeral
# Skill Pattern) were deleted by E-460: the 2 KB rulefiles (role_provisioning_test E-460.R*)
# carry neither; archive-manager-mcp leaves with D-170 r5.


# E-145 (_generate_memory_palace in do_sync, T-1..T-7) went with the Memory Palace (E-467, D-170 r5).

assert_summary
