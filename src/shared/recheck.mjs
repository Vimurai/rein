// recheck.mjs — `rein recheck` (E-479, D-176, .ai/blueprints/acceptance-replay.md §Component 2).
//
// Replays the live set of recorded acceptance checks (CHECK stamps, grammar in checks.mjs) at
// the current commit and records one CHECKS_PASS or CHECKS_FAIL stamp for HEAD.
//
//   rein recheck [--list] [--json]
//   rein recheck --retire <task>#<n> --by <D-###|E-###|P-##> --reason <text>
//   exit 0 all hold (or none) / retired; 1 a check is broken, or a retire is refused; 2 usage
//
// SECURITY (D-176 r7, §Security): this runs command text taken from the ledger, at the trust
// level of the project's test suite. It runs in the CALLER's shell only, so inside a role pane
// that role's sandbox bounds it. Nothing under src/mcp/ imports this file: the MCP server runs
// outside the sandbox, and the DONE gate reads the stamp this writes, never runs a check. No
// allowlist of commands (the text gate that judged commands was deleted, D-169 r2); `--list`
// shows every command before anything runs.
//
// E-506 (D-190 r9, D-191 r7, ruling-index.md §Component 4): the ruling index says which standing
// ruling a check states. A broken check names it, and only a decision retires such a check. The
// index is read through rulings.mjs; nothing from it is run.

import { spawn, spawnSync } from "node:child_process";
import { dirname } from "node:path";
import { parseCheck, parseCheckId, parseRetire, evaluate, expectText } from "./checks.mjs";
import { checkSupersededBy } from "./completion-gates.mjs";
import { findAiDir } from "./cli-add-task.mjs";
import { readIndex, INDEX } from "./rulings.mjs";
import { getDbSeeded, regenerateViews } from "../mcp/shared/state-db.js";
import { insertStamp } from "../mcp/shared/record-store.mjs";
import { isMainModule } from "../mcp/shared/is-main.mjs";

export const TIME_LIMIT_MS = 30_000;
export const STDOUT_MAX = 64 * 1024;
const AGENT = "rein recheck";

const USAGE = `usage: rein recheck [--list] [--json]
       rein recheck --retire <task>#<n> --by <D-###|E-###|P-##> --reason <text>`;

/**
 * The live set (§Data Model): for each DONE task, the FIRST CHECK per id (D-188 r2: a check is
 * never replaced, however a later stamp reached the store), minus every id
 * with a CHECK_RETIRED stamp. → { live: [check], retired: [id] } — `retired` lists the ids of
 * DONE tasks' checks that a retirement ended.
 */
export function liveSet(db) {
  const done = new Set(db.prepare("SELECT id FROM tasks WHERE status = 'DONE'").all().map((r) => r.id));
  const stamps = db.prepare("SELECT type, task_id, summary FROM stamps WHERE type IN ('CHECK', 'CHECK_RETIRED') ORDER BY id").all();
  const first = new Map();
  const ended = new Set();
  for (const s of stamps) {
    if (s.type === "CHECK_RETIRED") {
      const r = parseRetire(s.summary, s.task_id);
      if (r.ok) ended.add(r.retire.id);
      continue;
    }
    const c = parseCheck(s.summary, s.task_id);
    if (c.ok && done.has(c.check.task) && !first.has(c.check.id)) first.set(c.check.id, c.check);
  }
  const all = [...first.values()];
  return { live: all.filter((c) => !ended.has(c.id)), retired: all.filter((c) => ended.has(c.id)).map((c) => c.id) };
}

/**
 * Run one command in `cwd` through bash, stdin closed, stderr dropped. The process group is
 * killed at the time limit or past STDOUT_MAX bytes. → Promise<{ code, stdout, error }>
 */
export function runCommand(command, { cwd, timeoutMs = TIME_LIMIT_MS, maxBytes = STDOUT_MAX } = {}) {
  return new Promise((resolveRun) => {
    const child = spawn("bash", ["-c", command], { cwd, stdio: ["ignore", "pipe", "ignore"], detached: true });
    let out = Buffer.alloc(0);
    let settled = false;
    const finish = (r) => { if (!settled) { settled = true; clearTimeout(timer); resolveRun(r); } };
    // E-479 security round (F-E479-2): a limit settles the run AT ONCE. Waiting for `close` let a
    // setsid'd grandchild that holds stdout outlive the group kill, the limit and the cap.
    const stop = (why) => {
      if (settled) return;
      try { process.kill(-child.pid, "SIGKILL"); } catch { /* already gone */ }
      child.stdout.destroy();
      finish({ code: null, stdout: "", error: why });
    };
    const timer = setTimeout(() => stop(`timed out after ${timeoutMs / 1000} s`), timeoutMs);
    child.stdout.on("data", (d) => {
      if (settled) return;
      out = Buffer.concat([out, d]);
      if (out.length > maxBytes) stop("output too large");
    });
    child.on("error", (e) => finish({ code: null, stdout: "", error: e.message }));
    child.on("close", (code) => finish({ code, stdout: out.toString("utf8"), error: null }));
  });
}

/** Tracked changes outside .ai/ (the .ai/-only rule the stamp gates use); untracked files do not count. */
export function isDirty(root) {
  const r = spawnSync("git", ["-C", root, "status", "--porcelain", "--untracked-files=no", "--", ".", ":(exclude).ai"], { encoding: "utf8" });
  return r.status !== 0 || r.stdout.trim() !== "";
}

function _head(root) {
  const r = spawnSync("git", ["-C", root, "rev-parse", "--verify", "HEAD"], { encoding: "utf8" });
  return r.status === 0 ? r.stdout.trim() : null;
}

function _stamp(aiDir, db, type, task_id, summary) {
  insertStamp(aiDir, db, { type, agent: AGENT, task_id, timestamp: new Date().toISOString(), summary });
  regenerateViews(aiDir, db);
}

/**
 * The check links of the ruling index. → { bad, rows, of(checkId) → [ruling id] }. `bad` is true
 * when there is an index that cannot be read: the caller then knows no link, and says so.
 */
function rulingLinks(root) {
  let index;
  try { index = readIndex(root); } catch { index = { rows: [], findings: ["unreadable"] }; }
  const bad = !!index && index.findings.length > 0;
  const rows = index && !bad ? index.rows : [];
  return { bad, rows, of: (id) => rows.filter((r) => r.checks.includes(id)).map((r) => r.id) };
}

/** The lines a run prints after its result: a row that names a check which is not live, or the unreadable index. */
function linkLines(links, live) {
  if (links.bad) return ["! [RULINGS_INVALID] the index is not readable: rein rulings check"];
  const ids = new Set(live.map((c) => c.id));
  return links.rows.map((r) => [r.id, r.checks.filter((c) => !ids.has(c))]).filter(([, gone]) => gone.length)
    .map(([id, gone]) => `! [CHECK_LINK] ${id} names ${gone.join(", ")}, which ${gone.length === 1 ? "is not a live check" : "are not live checks"}`);
}

/** `rein recheck [--json]`: run the live set, print, record. → { code, out } */
export async function runRecheck(aiDir, { json = false, opts = {} } = {}) {
  const root = dirname(aiDir);
  const db = getDbSeeded(aiDir);
  const { live, retired } = liveSet(db);
  const t0 = Date.now();
  const holds = [];
  const broken = [];
  for (const c of live) {
    const run = await runCommand(c.command, { cwd: root, ...opts });
    const v = run.error ? { holds: false, got: run.error } : evaluate(c.expect, run);
    if (v.holds) holds.push(c.id);
    else broken.push({ id: c.id, expect: expectText(c.expect), got: v.got, command: c.command });
  }
  const secs = `${((Date.now() - t0) / 1000).toFixed(1)} s`;
  const head = _head(root);
  const sha7 = head ? head.slice(0, 7) : "(no HEAD)";
  const dirty = !head || isDirty(root);
  if (!dirty) {
    _stamp(aiDir, db, broken.length ? "CHECKS_FAIL" : "CHECKS_PASS", null, broken.length
      ? `[CHECKS_FAIL] at ${sha7} — ${broken.length} broken of ${live.length}: ${broken.map((b) => b.id).join(", ")}`
      : `[CHECKS_PASS] at ${sha7} — ${holds.length} hold, ${retired.length} retired`);
  }
  const tail = dirty ? " (dirty: not recorded)" : "";
  if (json) {
    return { code: broken.length ? 1 : 0, out: JSON.stringify({ sha: head, holds, broken, retired }, null, 2) };
  }
  const links = rulingLinks(root);
  const lines = broken.map((b) => {
    const states = links.of(b.id);
    return `✗ [CHECK_BROKEN] ${b.id} expected ${b.expect}, got ${b.got}: ${b.command}` +
      (states.length ? ` — states ${states.join(", ")}: bring the tree back to it, or a decision ends the ruling` : "");
  });
  lines.push(broken.length
    ? `✗ [CHECKS_FAIL] ${broken.length} broken of ${live.length} (${secs})${tail}`
    : `✓ [CHECKS_PASS] ${holds.length} hold, ${retired.length} retired (${secs})${tail}`);
  lines.push(...linkLines(links, live));
  return { code: broken.length ? 1 : 0, out: lines.join("\n") };
}

/** `rein recheck --list`: one line per live check; runs nothing. */
export function runList(aiDir) {
  const { live } = liveSet(getDbSeeded(aiDir));
  return { code: 0, out: live.map((c) => `${c.id} | ${expectText(c.expect)} | ${c.command}`).join("\n") };
}

/** `rein recheck --retire <id> --by <ref> --reason <text>`. */
export function runRetire(aiDir, id, by, reason) {
  const db = getDbSeeded(aiDir);
  const cid = parseCheckId(id);
  if (!cid || !liveSet(db).live.some((c) => c.id === cid.id)) return { code: 1, out: `✗ [CHECK_UNKNOWN] ${id} is not a live check` };
  const known = /^D-\d+$/.test(by) ? checkSupersededBy(aiDir, by) === null
    : /^[EP]-\d+$/.test(by) && !!db.prepare("SELECT 1 FROM tasks WHERE id = ?").get(by);
  if (!known) return { code: 1, out: `✗ [RETIRE_UNKNOWN] ${by} is not a decision or a task` };
  const links = rulingLinks(dirname(aiDir));
  const states = links.of(cid.id).join(", ");
  if (!by.startsWith("D-")) {
    if (links.bad) return { code: 1, out: "✗ [RULINGS_INVALID] the index is not readable, so a task retires no check: rein rulings check" };
    if (states) return { code: 1, out: `✗ [CHECK_RULING] ${cid.id} states ${states}: only a decision retires it (--by D-###)` };
  }
  const summary = `${cid.id} | ${by} | ${String(reason).replace(/\s+/g, " ").trim()}`;
  const r = parseRetire(summary, cid.task);
  if (!r.ok) return { code: 1, out: `✗ [CHECK_MALFORMED] CHECK_RETIRED: ${r.reason}` };
  _stamp(aiDir, db, "CHECK_RETIRED", cid.task, summary);
  return { code: 0, out: `✓ ${cid.id} retired by ${by}${states ? ` — take it out of the row of ${states} in ${INDEX}` : ""}` };
}

/** argv (after the verb) → { mode, ... } or null for usage. */
export function parseArgs(argv) {
  const a = { mode: "run", json: false };
  for (let i = 0; i < argv.length; i++) {
    const k = argv[i];
    if (k === "--list") a.list = true;
    else if (k === "--json") a.json = true;
    else if (["--retire", "--by", "--reason"].includes(k) && i + 1 < argv.length) a[k.slice(2)] = argv[++i];
    else return null;
  }
  const retiring = ["retire", "by", "reason"].filter((k) => a[k] !== undefined);
  if (retiring.length) return retiring.length === 3 && !a.list && !a.json ? { ...a, mode: "retire" } : null;
  if (a.list) return a.json ? null : { mode: "list" };
  return a;
}

export async function main(argv, cwd = process.cwd()) {
  const a = parseArgs(argv);
  if (!a) return { code: 2, out: USAGE };
  const aiDir = findAiDir(cwd);
  if (a.mode === "list") return runList(aiDir);
  if (a.mode === "retire") return runRetire(aiDir, a.retire, a.by, a.reason);
  return runRecheck(aiDir, { json: a.json });
}

if (isMainModule(import.meta.url)) {
  const r = await main(process.argv.slice(2));
  if (r.out) (r.code === 2 ? process.stderr : process.stdout).write(r.out + "\n");
  process.exit(r.code);
}
