#!/usr/bin/env node
// ci-only.mjs — resolve `rein ci run --only <name>` against the runner's own list (E-493).
//
// D-184 r4, .ai/blueprints/sandbox-profile.md §Revision 2026-12-02 Component 8. A name is matched
// against the bash suites (tests/suites/*_test.sh) and the unit files (tests/unit/*.test.mjs) of
// the tree under test: the commit's own list (git ls-tree), plus the working tree's for --dirty.
// Nothing from a name reaches a shell or a path join: a name that is not exactly one of the
// listed basenames (or its stem) is refused before anything is looked up.
//
// Usage (src/bin/rein _ci_run):
//   node ci-only.mjs --root <repo> --sha <sha> [--dirty] <name>...
//   stdout: `suites <a_test.sh> …` and `units <a.test.mjs> …` (one line each, space-separated)
//   exit 2 with one line per unknown name, naming the nearest match.

import { execFileSync } from "node:child_process";
import { readdirSync, realpathSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

export const SUITE_DIR = "tests/suites";
export const UNIT_DIR = "tests/unit";
const SUITE_RE = /^[A-Za-z0-9][A-Za-z0-9_.-]*_test\.sh$/;
const UNIT_RE = /^[A-Za-z0-9][A-Za-z0-9_.-]*\.test\.mjs$/;
/** A name as typed: a basename's characters only, never leading '-' or '.'. */
const NAME_RE = /^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$/;

/** The names a file answers to: its basename and its stems. */
function aliases(file) {
  if (file.endsWith("_test.sh")) return [file, file.slice(0, -3), file.slice(0, -8)];
  return [file, file.slice(0, -4), file.slice(0, -9)];
}

function distance(a, b) {
  const d = Array.from({ length: b.length + 1 }, (_, j) => j);
  for (let i = 1; i <= a.length; i++) {
    let prev = d[0];
    d[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const t = d[j];
      d[j] = Math.min(d[j] + 1, d[j - 1] + 1, prev + (a[i - 1] === b[j - 1] ? 0 : 1));
      prev = t;
    }
  }
  return d[b.length];
}

/** The candidate stem nearest to `name`, or null with no candidates. */
export function nearest(name, files) {
  let best = null, bestD = Infinity;
  for (const f of files) {
    const stem = aliases(f)[2];
    const dist = distance(String(name).toLowerCase(), stem.toLowerCase());
    if (dist < bestD) { best = stem; bestD = dist; }
  }
  return best;
}

/** Shown back to the operator: printable ASCII only, so no control or bidi character (U+202E)
 *  reaches the terminal (E-493 security round, R-E493-1). */
const shown = (s) => String(s).slice(0, 80).replace(/[^\x20-\x7e]/gu, (c) => `\\u{${c.codePointAt(0).toString(16)}}`);

/**
 * Resolve names against { suites, units } (basenames). Pure.
 * @returns {{ suites: string[], units: string[], errors: string[] }}
 */
export function resolveOnly(names, { suites, units }) {
  const out = { suites: [], units: [], errors: [] };
  const s = suites.filter((f) => SUITE_RE.test(f));
  const u = units.filter((f) => UNIT_RE.test(f));
  for (const name of names) {
    if (typeof name !== "string" || !NAME_RE.test(name)) {
      out.errors.push(`'${shown(name)}' is not a suite or unit file name (letters, digits, '_', '-', '.'; no path, glob or option)`);
      continue;
    }
    const hs = s.filter((f) => aliases(f).includes(name));
    const hu = u.filter((f) => aliases(f).includes(name));
    if (!hs.length && !hu.length) {
      const near = nearest(name, [...s, ...u]);
      out.errors.push(`no suite or unit file named '${name}'${near ? ` — nearest: ${near}` : ""}`);
      continue;
    }
    for (const f of hs) if (!out.suites.includes(f)) out.suites.push(f);
    for (const f of hu) if (!out.units.includes(f)) out.units.push(f);
  }
  return out;
}

/** The basenames under `dir` at `sha`, plus the working tree's with `dirty`. */
export function listTree(root, sha, dir, dirty) {
  const names = new Set();
  try {
    const out = execFileSync("git", ["-C", root, "ls-tree", "--name-only", `${sha}:${dir}`],
      { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"], maxBuffer: 4 << 20 });
    for (const n of out.split("\n")) if (n) names.add(n);
  } catch { /* no such dir at sha */ }
  if (dirty) {
    try { for (const n of readdirSync(join(root, dir))) names.add(n); } catch { /* none */ }
  }
  return [...names].sort();
}

function cli(argv) {
  const o = { names: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--root") o.root = argv[++i];
    else if (a === "--sha") o.sha = argv[++i];
    else if (a === "--dirty") o.dirty = true;
    else if (a === "--") { o.names.push(...argv.slice(i + 1)); break; }
    else o.names.push(a);
  }
  if (!o.root || !/^[0-9a-f]{7,64}$/.test(o.sha || "") || !o.names.length) {
    process.stderr.write("usage: ci-only.mjs --root <repo> --sha <sha> [--dirty] -- <name>...\n");
    return 2;
  }
  const r = resolveOnly(o.names, {
    suites: listTree(o.root, o.sha, SUITE_DIR, o.dirty),
    units: listTree(o.root, o.sha, UNIT_DIR, o.dirty),
  });
  if (r.errors.length) {
    for (const e of r.errors) process.stderr.write(`rein ci run: --only: ${e}\n`);
    return 2;
  }
  process.stdout.write(`suites ${r.suites.join(" ")}\nunits ${r.units.join(" ")}\n`);
  return 0;
}

function isMain() {
  try { return !!process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url)); } catch { return false; }
}

if (isMain()) process.exit(cli(process.argv.slice(2)));
