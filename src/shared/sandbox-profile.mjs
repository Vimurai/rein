#!/usr/bin/env node
// sandbox-profile.mjs — the operator's per-project widening of the Engineer's sandbox (E-487).
//
// D-179, D-180, .ai/blueprints/sandbox-profile.md §Components 1 and 3, measured by
// plans/e-487-sandbox-profile-measurement.md. The profile is ~/.rein/roles/<project key>/
// sandbox.engineer.json, beside settings.engineer.json: the Engineer's sandbox write-denies the
// role dir and its file tools deny it, and it is outside the Architect's write list, so only the
// operator writes it. engineerSettings (role-settings.mjs) merges the valid entries at every
// launch; architectSettings never reads it.
//
// Every entry is validated at every read (§Security). A refused entry is dropped and reported;
// the rest apply. A file that is not JSON, or has an unknown version, gives no entries and one
// report line. Nothing here throws on a bad file, and nothing runs a child process: a value goes
// into a JSON settings file, never into a shell line.
//
// Usage (bin/rein `sandbox` passes --ai-dir):
//   node sandbox-profile.mjs --ai-dir <dir> list | check | revoke [--all-projects] <n>
//   node sandbox-profile.mjs --ai-dir <dir> allow domain|write|exclude <value> --reason <text> [--no-prompt] [--all-projects]
//
// D-184 r3 (§Revision 2026-12-02 Component 7): ~/.rein/roles/sandbox.engineer.json holds the
// entries for all projects: the same schema and refusals, no `write` entry, read first.
//   [--rein-home <abs>]  (default ~/.rein)

import { closeSync, constants as FS, existsSync, fstatSync, mkdirSync, openSync, readFileSync, realpathSync, renameSync, unlinkSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { basename, dirname, isAbsolute, join, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { ENGINEER_DOMAINS, ENGINEER_REIN_WRITABLE, projectRoot, roleDir } from "./role-settings.mjs";

export const PROFILE_FILE = "sandbox.engineer.json";
export const PROFILE_VERSION = 1;
export const PROFILE_MAX = 64;
/** A profile larger than this is not read (64 entries of at most ~400 bytes each fit well within). */
const PROFILE_MAX_BYTES = 256 * 1024;
export const KINDS = ["domain", "write", "exclude"];

/** First words an `exclude` pattern may not start with (§Security): each runs whatever it is given. */
export const EXCLUDE_REFUSED_PROGRAMS = new Set([
  "sh", "bash", "zsh", "fish", "dash", "ksh", "env", "sudo", "su", "doas", "eval", "exec", "xargs", "command", "builtin",
  "node", "python", "python3", "ruby", "perl", "php", "deno", "bun",
  "npx", "pnpx", "uvx", "pipx",
  "rein", "git", "claude", "tmux",
  // Beyond §Security's list (E-487 review): each runs the command it is given, so `timeout 1 bash -c …`
  // would leave the sandbox through it.
  ".", "source", "nohup", "timeout", "nice", "ionice", "setsid", "stdbuf", "chroot", "unshare", "nsenter",
  "watch", "time", "strace", "ltrace", "flock", "busybox", "awk", "gawk", "mawk", "lua", "tclsh", "pwsh",
  // D-185 r3 (R-E492-1): the Windows shells and launchers a WSL2 interop call reaches.
  "cmd", "powershell", "wsl", "wslhost", "conhost", "wscript", "cscript", "mshta", "rundll32", "start",
  // D-186 r4 (F-E494-1): aliases of listed programs. The list is closed after these (D-186 r6): a
  // further name is the residual T-SANDBOXPROFILE-001; the controls are the operator's typing and the prompt.
  "rbash", "rzsh", "nawk", "luajit", "phpdbg",
]);
/** D-184 r1, r2 (sandbox-profile.md §Component 6): the built-in entries. engineerSettings writes
 *  them for every project, profile or not; they always prompt and are not revocable. */
export const BUILTIN_EXCLUDES = Object.freeze(["rein ci run", "rein ci run *"]);
/** D-180 r2: the one `rein` exception (E-486: the suite cannot be green inside the sandbox). */
export const EXCLUDE_REIN_ALLOWED = new Set(BUILTIN_EXCLUDES);
/** D-185 r2 (F-E491-1): the first word as a case-insensitive filesystem or Windows resolves it —
 *  lower case, one trailing `.exe` removed. Only the checks fold; the entry is stored as typed. */
export function foldProgram(word) {
  const w = String(word).toLowerCase();
  return w.endsWith(".exe") ? w.slice(0, -4) : w;
}
/** The value with its first word folded, for comparison with the built-in entries. */
const foldValue = (v) => { const [f, ...rest] = v.split(" "); return [foldProgram(f), ...rest].join(" "); };
/** A refused name, or a refused name followed by a digit, '.' or '-' and then anything
 *  (D-185 r3, D-186 r4: `python3.12`, `perl5.40-x86_64-linux-gnu`, `php-cgi`, `python3-config`).
 *  Text only: the word is never resolved on PATH (D-186 r5). */
function refusedProgram(folded) {
  if (EXCLUDE_REFUSED_PROGRAMS.has(folded)) return true;
  for (const name of EXCLUDE_REFUSED_PROGRAMS) {
    if (folded.length > name.length && folded.startsWith(name) && /[\d.-]/u.test(folded[name.length])) return true;
  }
  return false;
}
/** Shell and git start-up files a `write` entry may never name (§Security). */
const STARTUP_FILES = new Set([
  ".bashrc", ".bash_profile", ".bash_login", ".bash_logout", ".profile", ".zshrc", ".zshenv", ".zprofile",
  ".zlogin", ".zlogout", ".gitconfig", ".git-credentials",
]);
/** Home entries a `write` entry may not be, be inside, or be an ancestor of (§Security). */
const HOME_PROTECTED = [
  ".ssh", ".gnupg", ".aws", ".local", "bin", join(".config", "gh"), join(".config", "git"),
  // Directories whose files the desktop or systemd run at login (E-487 security round, F-E487-2).
  join(".config", "systemd"), join(".config", "autostart"), join(".config", "environment.d"),
];
const MAX_EXCLUDE = 120;
const MAX_REASON = 200;

const RULE_M3 = "a loopback or private address cannot be reached from the sandbox (E-487 M3: NO_PROXY sends it around the proxy)";

function defaults(o = {}) {
  return { home: o.home || homedir(), reinHome: o.reinHome || join(homedir(), ".rein"), project: o.project, path: o.path };
}

/** The physical path of p, or of its longest existing ancestor with the rest appended. */
function physical(p) {
  let head = resolve(p);
  const tail = [];
  for (;;) {
    try { return join(realpathSync(head), ...tail.reverse()); } catch { /* not there yet */ }
    const up = dirname(head);
    if (up === head) return resolve(p);
    tail.push(basename(head));
    head = up;
  }
}
const inside = (p, dir) => p === dir || p.startsWith(dir.endsWith(sep) ? dir : dir + sep);
const related = (p, dir) => inside(p, dir) || inside(dir, p);

// ── domain ────────────────────────────────────────────────────────────────────────────────
const LABEL = /^(?!-)[a-z0-9-]{1,63}(?<!-)$/i;
const IPV4 = /^\d{1,3}(\.\d{1,3}){3}$/;
/** The resolver reads a name whose last label is a number (decimal, octal, hex) as an IPv4
 *  address in any spelling: 127.1, 2130706433, 0x7f000001, 0177.0.0.1 all reach 127.0.0.1. */
const NUMERIC_LABEL = /^(0x[0-9a-f]*|\d+)$/i;
const CANONICAL_IPV4 = /^(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$/;

/** True for an address the sandbox's NO_PROXY list sends around the proxy (M3). */
function loopbackOrPrivate(host) {
  const h = host.toLowerCase();
  if (h === "localhost" || h.endsWith(".localhost")) return true;
  if (!IPV4.test(h)) return false;
  const [a, b] = h.split(".").map(Number);
  return a === 127 || a === 10 || a === 0 || (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168);
}

function validateDomain(v) {
  if (v === "*") return "a domain of '*' opens every host";
  if (/[\s/@[\]]/.test(v)) return "a domain is a host name with an optional :port, no scheme, path or brackets";
  const m = /^([^:]+)(?::(\d{1,5}))?$/.exec(v);
  if (!m) return "a domain is a host name with an optional :port (no IPv6 literal)";
  const [, host, port] = m;
  if (port !== undefined && (Number(port) < 1 || Number(port) > 65535)) return "the port must be 1 to 65535";
  if (host.toLowerCase() === "localhost") return `'localhost' is refused: ${RULE_M3}`;
  const wild = host.startsWith("*.");
  const name = wild ? host.slice(2) : host;
  if (name.includes("*")) return "a wildcard is allowed only as a leading '*.'";
  const labels = name.split(".");
  if (wild && labels.length < 2) return "'*.' needs at least two labels after it (e.g. *.example.com)";
  if (NUMERIC_LABEL.test(labels[labels.length - 1])) {
    if (wild) return "a wildcard cannot lead an IP address";
    if (!CANONICAL_IPV4.test(name)) return "an IP address is written as four decimal numbers with no leading zeros (127.1, 2130706433, 0x7f000001 and 0177.0.0.1 are other spellings of one)";
    if (port === undefined) return "an IP address needs a port: with none it opens every service on it";
  } else if (!labels.every((l) => LABEL.test(l))) {
    return "not a host name (letters, digits and '-' in dot-separated labels)";
  }
  if (loopbackOrPrivate(name)) return RULE_M3;
  return null;
}

// ── write ─────────────────────────────────────────────────────────────────────────────────
function validateWrite(v, o) {
  if (!isAbsolute(v)) return "a write path is stored absolute (the CLI expands ~/ and relative paths)";
  if (/[\x00-\x1f\x7f-\x9f]/.test(v)) return "a write path may not hold a control character";
  if (/[*?[\]{}]/.test(v)) return "a write path is literal: no glob characters (* ? [ ] { })";
  const p = physical(v);
  const home = physical(o.home);
  if (p === sep) return "'/' is refused";
  if (inside(home, p)) return "the home directory and its ancestors are refused";
  const guarded = [physical(o.reinHome), ...HOME_PROTECTED.map((e) => physical(join(o.home, e)))];
  if (process.env.CLAUDE_CONFIG_DIR) guarded.push(physical(process.env.CLAUDE_CONFIG_DIR));
  for (const g of guarded) if (related(p, g)) return `refused: it is, is inside or holds ${g}`;
  // Every Claude config dir: ~/.claude and the account dirs beside it (~/.claude-<name>).
  const rel = inside(p, home) ? p.slice(home.length + 1).split(sep) : [];
  if (rel[0] && /^\.claude/.test(rel[0])) return "a Claude config dir is refused";
  if (STARTUP_FILES.has(basename(p))) return `a shell or git start-up file (${basename(p)}) is refused`;
  // F-E487-2: an entry directly under home whose name starts with '.' is configuration something
  // reads or sources (.bash_aliases, .npmrc, .tmux.conf, .cache itself); a directory inside one is fine.
  if (dirname(p) === home && basename(p).startsWith(".")) return `a dot-entry directly under home (${basename(p)}) is refused: name a directory inside it`;
  // F-E487-2: a directory on PATH (or one holding it) would let a planted program shadow a real one.
  for (const d of (o.path ?? process.env.PATH ?? "").split(":").filter((x) => isAbsolute(x))) {
    const pd = physical(d);
    if (pd !== sep && related(p, pd)) return `a directory on PATH (${pd}), inside or holding one, is refused`;
  }
  if (o.project) {
    const proj = physical(o.project);
    if (related(p, proj)) return "a path inside the project (or holding it) is refused: the project is already writable, and its .claude/ and .git/ are protected on purpose";
  }
  return null;
}

// ── exclude ───────────────────────────────────────────────────────────────────────────────
function validateExclude(v) {
  if (v.length > MAX_EXCLUDE) return `an exclude pattern is at most ${MAX_EXCLUDE} characters`;
  if (/[;&|`\n\r]|\$\(/.test(v)) return "an exclude pattern may not hold ';', '&', '|', a backquote, '$(' or a newline";
  // F-E487-1: a tab is a word break to the shell, so 'bash\t-c *' is bash; only U+0020 separates.
  if (/[\x00-\x1f\x7f-\x9f]|[^\S ]/u.test(v)) return "an exclude pattern may hold no control character and no whitespace but a plain space";
  if (v !== v.trim() || /\s{2,}/.test(v)) return "an exclude pattern has single spaces and no leading or trailing space";
  const first = v.split(" ")[0];
  if (first.includes("/")) return "the first word is a program name with no path";
  if (/[*?[\]{}~$\\'"]/.test(first)) return "the first word is a literal program name with no wildcard or quoting";
  // D-186 r3 (F-E494-3): plain ASCII only, so no case fold outside ASCII (U+017F 'ſ' → 's') can name a refused program.
  if (!/^[A-Za-z0-9._+-]+$/.test(first)) return "the first word holds only letters A-Z and a-z, digits, '.', '_', '+' and '-' (D-186 r3)";
  // The rein exception is the two values exactly as built in; `REIN.EXE ci run *` folds to rein and is refused.
  if (first === "rein" && EXCLUDE_REIN_ALLOWED.has(v)) return null;
  if (refusedProgram(foldProgram(first))) return `'${first}' is refused as the first word: it runs whatever it is given, or holds the role boundary`;
  return null;
}

/** Validate one entry. Never throws. */
export function validateEntry(entry, opts = {}) {
  try {
    const o = defaults(opts);
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) return { ok: false, rule: "an entry is an object" };
    const { kind, value, reason } = entry;
    if (!KINDS.includes(kind)) return { ok: false, rule: `unknown kind '${String(kind).slice(0, 20)}' (domain, write or exclude)` };
    if (typeof value !== "string" || !value) return { ok: false, rule: "value is a non-empty string" };
    if (typeof reason !== "string" || reason.length < 1 || reason.length > MAX_REASON || /[\x00-\x1f\x7f-\x9f]/.test(reason)) {
      return { ok: false, rule: `reason is 1 to ${MAX_REASON} printable characters on one line` };
    }
    if ("prompt" in entry && (kind !== "exclude" || typeof entry.prompt !== "boolean")) {
      return { ok: false, rule: "prompt is a boolean on an exclude entry only" };
    }
    // F-E487-3, D-180 r3: the prompt is the operator's word for each run of a commit the Engineer wrote.
    if (kind === "exclude" && entry.prompt === false && typeof value === "string" && EXCLUDE_REIN_ALLOWED.has(foldValue(value))) {
      return { ok: false, rule: "'rein ci run' always prompts (D-180 r3): it runs the Engineer's commit with your rights" };
    }
    // D-184 r3: a path that is safe to open in one project is not safe in all.
    if (kind === "write" && opts.allProjects) return { ok: false, rule: "a write entry is refused in the all-projects file: add it per project" };
    const rule = kind === "domain" ? validateDomain(value) : kind === "write" ? validateWrite(value, o) : validateExclude(value);
    return rule ? { ok: false, rule } : { ok: true, rule: null };
  } catch (e) {
    return { ok: false, rule: `could not validate: ${e.code || e.message}` };
  }
}

export function profilePath(project, reinHome = join(homedir(), ".rein")) {
  return join(roleDir(project, reinHome), PROFILE_FILE);
}

/** The all-projects file (D-184 r3): beside the project role dirs, in the Engineer's denyWrite. */
export function allProjectsPath(reinHome = join(homedir(), ".rein")) {
  return join(reinHome, "roles", PROFILE_FILE);
}

/** The file's text: a regular file only, never through a symlink, never blocking on a FIFO. */
function readRegular(path) {
  const fd = openSync(path, FS.O_RDONLY | FS.O_NOFOLLOW | FS.O_NONBLOCK);
  try {
    const st = fstatSync(fd);
    if (!st.isFile()) throw Object.assign(new Error("not a regular file"), { code: "NOTFILE" });
    if (st.size > PROFILE_MAX_BYTES) throw Object.assign(new Error("too large"), { code: "TOOBIG" });
    return readFileSync(fd, "utf8");
  } finally { closeSync(fd); }
}

/** Read the raw file: { doc } or { error }. No file: an empty profile. */
function readRaw(path) {
  let text;
  try { text = readRegular(path); } catch (e) {
    if (e.code === "ENOENT") return { doc: null };
    if (e.code === "ELOOP") return { error: "is a symbolic link" };
    if (e.code === "NOTFILE") return { error: "is not a regular file" };
    if (e.code === "TOOBIG") return { error: `is larger than ${PROFILE_MAX_BYTES} bytes` };
    return { error: `cannot be read (${e.code || e.message})` };
  }
  let doc;
  try { doc = JSON.parse(text); } catch { return { error: "is not valid JSON" }; }
  if (!doc || typeof doc !== "object" || Array.isArray(doc)) return { error: "is not a JSON object" };
  if (doc.version !== PROFILE_VERSION) return { error: `has an unknown version (${JSON.stringify(doc.version)?.slice(0, 20)}; expected ${PROFILE_VERSION})` };
  if (!Array.isArray(doc.entries)) return { error: "has no entries list" };
  return { doc };
}

/**
 * The valid entries, the refused ones and the launch lines. Never throws.
 * @returns {{ entries: object[], refused: {n:number, rule:string}[], lines: string[], all: object[], error?: string }}
 */
export function readProfile(project, reinHome = join(homedir(), ".rein"), opts = {}) {
  return readProfileAt(profilePath(project, reinHome), { ...opts, project, reinHome }, "");
}

/** The all-projects file, read as a profile; its lines say "all projects". Never throws. */
export function readAllProjects(reinHome = join(homedir(), ".rein"), opts = {}) {
  return readProfileAt(allProjectsPath(reinHome), { ...opts, reinHome, allProjects: true }, "all projects ");
}

/**
 * Built-in, all projects, this project (D-184 r3): the all-projects entries first. Each entry
 * carries its origin. The settings merge removes a value present twice. Never throws.
 */
export function effectiveProfile(project, reinHome = join(homedir(), ".rein"), opts = {}) {
  const a = readAllProjects(reinHome, opts);
  const p = readProfile(project, reinHome, opts);
  return {
    entries: [...a.entries.map((e) => ({ ...e, origin: "all projects" })), ...p.entries.map((e) => ({ ...e, origin: "this project" }))],
    lines: [...a.lines, ...p.lines],
    allProjects: a,
    project: p,
  };
}

function readProfileAt(path, o, label) {
  const out = { entries: [], refused: [], lines: [], all: [] };
  try {
    const raw = readRaw(path);
    if (raw.error) {
      out.error = raw.error;
      out.lines.push(`[SANDBOX_PROFILE_REFUSED] ${path} ${raw.error} — no entries applied`);
      return out;
    }
    if (!raw.doc) return out;
    out.all = raw.doc.entries;
    raw.doc.entries.forEach((e, i) => {
      const n = i + 1;
      const v = n > PROFILE_MAX ? { ok: false, rule: `more than ${PROFILE_MAX} entries` } : validateEntry(e, o);
      if (!v.ok) { out.refused.push({ n, rule: v.rule }); return; }
      const entry = { kind: e.kind, value: e.value, reason: e.reason, n };
      if (e.kind === "exclude") entry.prompt = e.prompt !== false;
      out.entries.push(entry);
      if (e.kind === "write" && !existsSync(e.value)) {
        out.lines.push(`[SANDBOX_PROFILE_WARN] ${label}entry ${n}: ${clean(e.value)} does not exist; the sandbox skips it until it does`);
      }
    });
    if (out.entries.length || out.refused.length) {
      const c = (k) => out.entries.filter((e) => e.kind === k).length;
      const prompts = out.entries.filter((e) => e.kind === "exclude" && e.prompt).length;
      out.lines.unshift(`[SANDBOX_PROFILE] ${label ? label.trim() + ": " : ""}${out.entries.length} entries: ${c("domain")} domain, ${c("write")} write, ${c("exclude")} exclude (${prompts} prompts)`);
    }
    for (const r of out.refused) out.lines.push(`[SANDBOX_PROFILE_REFUSED] ${label}entry ${r.n}: ${clean(r.rule)}`);
  } catch (e) {
    out.entries = [];
    out.lines = [`[SANDBOX_PROFILE_REFUSED] the ${label}profile could not be read (${e.code || e.message}) — no entries applied`];
  }
  return out;
}

/** What the valid entries add to the Engineer's settings (role-settings.mjs merges it). */
export function profileAdditions(entries) {
  const pick = (k) => entries.filter((e) => e.kind === k).map((e) => e.value);
  return {
    domains: pick("domain"),
    allowWrite: pick("write"),
    excludedCommands: pick("exclude"),
    ask: entries.filter((e) => e.kind === "exclude" && e.prompt !== false).map((e) => `Bash(${e.value})`),
  };
}

/** The built-in entries' settings (D-184 r1): excluded, and asked every run. */
export function builtinAdditions() {
  return { excludedCommands: [...BUILTIN_EXCLUDES], ask: BUILTIN_EXCLUDES.map((v) => `Bash(${v})`) };
}

/** A write error that means "this process may not write the role dir" (a role's sandbox). */
const READONLY_CODES = new Set(["EACCES", "EPERM", "EROFS"]);

function writeProfile(path, doc) {
  mkdirSync(dirname(path), { recursive: true });
  const tmp = `${path}.${process.pid}.tmp`;
  try {
    writeFileSync(tmp, JSON.stringify(doc, null, 2) + "\n", { mode: 0o600 });
    renameSync(tmp, path);
  } catch (e) {
    try { unlinkSync(tmp); } catch { /* never made */ }
    throw e;
  }
}

/** Load for a change: the doc to edit, or { error } when the file is unreadable. */
function loadForChange(path) {
  const raw = readRaw(path);
  if (raw.error) return { error: `${path} ${raw.error}; fix or delete it first` };
  return { doc: raw.doc || { version: PROFILE_VERSION, entries: [] } };
}

/**
 * Append one entry. Returns { ok, n, code?, rule? }; code is INVALID, FULL, READONLY or WRITE.
 */
export function addEntry(project, reinHome, entry, opts = {}) {
  const v = validateEntry(entry, { ...opts, project, reinHome });
  if (!v.ok) return { ok: false, code: "INVALID", rule: v.rule };
  const path = opts.allProjects ? allProjectsPath(reinHome) : profilePath(project, reinHome);
  const l = loadForChange(path);
  if (l.error) return { ok: false, code: "INVALID", rule: l.error };
  if (l.doc.entries.length >= PROFILE_MAX) return { ok: false, code: "FULL", rule: `the profile holds ${PROFILE_MAX} entries` };
  const e = { kind: entry.kind, value: entry.value };
  if (entry.kind === "exclude") e.prompt = entry.prompt !== false;
  e.reason = entry.reason;
  e.added_at = opts.now || new Date().toISOString().replace(/\.\d{3}Z$/, "Z");
  l.doc.entries.push(e);
  try { writeProfile(path, l.doc); } catch (err) {
    return { ok: false, code: READONLY_CODES.has(err.code) ? "READONLY" : "WRITE", rule: err.code || err.message };
  }
  return { ok: true, n: l.doc.entries.length };
}

/** Remove entry n (1-based) of this project's file, or of the all-projects file. Returns { ok, entry?, code?, rule? }. */
export function revokeEntry(project, reinHome, n, opts = {}) {
  const path = opts.allProjects ? allProjectsPath(reinHome) : profilePath(project, reinHome);
  const l = loadForChange(path);
  if (l.error) return { ok: false, code: "INVALID", rule: l.error };
  if (!Number.isInteger(n) || n < 1 || n > l.doc.entries.length) return { ok: false, code: "INVALID", rule: `no entry ${n}` };
  const [entry] = l.doc.entries.splice(n - 1, 1);
  try { writeProfile(path, l.doc); } catch (err) {
    return { ok: false, code: READONLY_CODES.has(err.code) ? "READONLY" : "WRITE", rule: err.code || err.message };
  }
  return { ok: true, entry };
}

/** Strip control characters (a reason or value printed to a terminal). */
export function clean(s) {
  return String(s ?? "").replace(/[\x00-\x1f\x7f-\x9f]/g, "?");
}

// ── CLI ───────────────────────────────────────────────────────────────────────────────────
const TAKES_EFFECT = "takes effect at the next 'rein pane engineer'";
const EXCLUDE_WARNING = "this command will run outside the sandbox with your rights; with --no-prompt it runs unasked";

/** Single-quote a word for the operator's shell (the READONLY line they copy). */
function shq(s) {
  return /^[A-Za-z0-9_@%+=:,./-]+$/.test(s) ? s : `'${s.replace(/'/g, `'\\''`)}'`;
}

function expandWrite(v, home, cwd) {
  if (v === "~") return home;
  if (v.startsWith("~/")) return join(home, v.slice(2));
  return resolve(cwd, v);
}

function cli(argv, io = { out: (s) => process.stdout.write(s + "\n"), err: (s) => process.stderr.write(s + "\n") }) {
  const take = (name) => {
    const i = argv.indexOf(name);
    if (i < 0) return undefined;
    const v = argv[i + 1];
    argv.splice(i, 2);
    return v;
  };
  const aiDir = take("--ai-dir");
  const reinHome = take("--rein-home") || join(homedir(), ".rein");
  const reason = take("--reason");
  const noPrompt = argv.includes("--no-prompt");
  const allProjects = argv.includes("--all-projects");
  const args = argv.filter((a) => a !== "--no-prompt" && a !== "--all-projects");
  const [cmd, ...rest] = args;
  const usage = "usage: rein sandbox list | check | revoke [--all-projects] <n> | allow domain|write|exclude <value> --reason <text> [--no-prompt] [--all-projects]";
  if (!aiDir || !isAbsolute(reinHome) || !["list", "check", "revoke", "allow"].includes(cmd)) { io.err(usage); return 2; }
  if (allProjects && !["revoke", "allow"].includes(cmd)) { io.err(usage); return 2; }
  if (!existsSync(aiDir)) { io.err(`rein sandbox: no .ai directory here (${aiDir}) — run it in a Rein project`); return 2; }
  const project = projectRoot(aiDir);
  const path = allProjects ? allProjectsPath(reinHome) : profilePath(project, reinHome);
  const scope = allProjects ? { allProjects: true } : {};

  if (cmd === "list" || cmd === "check") {
    const files = [
      ["all projects", allProjectsPath(reinHome), readAllProjects(reinHome)],
      ["this project", profilePath(project, reinHome), readProfile(project, reinHome)],
    ];
    if (cmd === "check") {
      let bad = false;
      for (const [origin, file, p] of files) {
        if (p.error) { io.err(`[SANDBOX_PROFILE_REFUSED] ${file} ${p.error}`); bad = true; continue; }
        for (const r of p.refused) io.err(`[SANDBOX_PROFILE_REFUSED] ${origin} entry ${r.n}: ${clean(r.rule)}`);
        for (const l of p.lines) if (l.startsWith("[SANDBOX_PROFILE_WARN]")) io.out(l);
        if (p.refused.length) bad = true;
      }
      if (bad) return 1;
      io.out(`ok, ${files[0][2].entries.length} all-projects and ${files[1][2].entries.length} project entries`);
      return 0;
    }
    io.out(`sandbox profiles: ${files[0][1]} (all projects), ${files[1][1]} (this project)`);
    const row = (origin, n, kind, value, prompt, rest) => io.out(`  ${origin.padEnd(12)} ${String(n).padStart(2)}  ${kind.padEnd(7)} ${value}  [${prompt}]  ${rest}`);
    for (const v of BUILTIN_EXCLUDES) row("built-in", "-", "exclude", v, "prompts", "CI runs outside the sandbox (D-184)");
    for (const [origin, file, p] of files) {
      if (p.error) { io.out(`  ${origin.padEnd(12)}  [SANDBOX_PROFILE_REFUSED] ${file} ${p.error} — no entries apply`); continue; }
      const refused = new Map(p.refused.map((r) => [r.n, r.rule]));
      p.all.forEach((e, i) => {
        const n = i + 1;
        const prompt = e?.kind === "exclude" ? (e.prompt === false ? "no-prompt" : "prompts") : "-";
        const state = refused.has(n) ? `  REFUSED: ${clean(refused.get(n))}` : "";
        row(origin, n, clean(e?.kind), clean(e?.value), prompt, `${clean(e?.reason)}  ${clean(e?.added_at)}${state}`);
      });
    }
    io.out("defaults (always on):");
    for (const d of ENGINEER_DOMAINS) io.out(`      domain  ${d}`);
    io.out(`      write   ${join(reinHome, ENGINEER_REIN_WRITABLE)}`);
    io.out("revoke: rein sandbox revoke <n> (this project) or rein sandbox revoke --all-projects <n>");
    return 0;
  }

  if (cmd === "revoke") {
    if (rest[0] === "built-in" || EXCLUDE_REIN_ALLOWED.has(rest.join(" "))) {
      io.err(`[SANDBOX_PROFILE_INVALID] '${BUILTIN_EXCLUDES.join("' and '")}' are built in (D-184 r1): they always prompt and cannot be revoked`);
      return 1;
    }
    const n = rest.length === 1 && /^[1-9]\d{0,3}$/.test(rest[0]) ? Number(rest[0]) : NaN;
    const r = revokeEntry(project, reinHome, n, scope);
    if (!r.ok) return report(r, ["revoke", ...(allProjects ? ["--all-projects"] : []), String(rest[0] ?? "")]);
    io.out(`✓ revoked ${allProjects ? "all projects" : "this project"} ${clean(r.entry.kind)} ${clean(r.entry.value)}`);
    io.out(TAKES_EFFECT);
    return 0;
  }

  // allow
  const [kind, raw] = rest;
  if (!KINDS.includes(kind) || raw === undefined || rest.length !== 2) { io.err(usage); return 2; }
  if (reason === undefined) { io.err(`[SANDBOX_PROFILE_INVALID] --reason <text> is required`); return 1; }
  if (noPrompt && kind !== "exclude") { io.err(`[SANDBOX_PROFILE_INVALID] --no-prompt is for an exclude entry only`); return 1; }
  const value = kind === "write" ? expandWrite(raw, homedir(), process.cwd()) : raw;
  const entry = { kind, value, reason };
  if (kind === "exclude") entry.prompt = !noPrompt;
  const v = validateEntry(entry, { project, reinHome, ...scope });
  if (!v.ok) { io.err(`[SANDBOX_PROFILE_INVALID] ${clean(v.rule)}`); return 1; }
  if (kind === "exclude") io.out(allProjects ? `${EXCLUDE_WARNING}, in every project` : EXCLUDE_WARNING);
  const r = addEntry(project, reinHome, entry, scope);
  if (!r.ok) {
    const again = ["allow", kind, value, "--reason", reason, ...(noPrompt ? ["--no-prompt"] : []), ...(allProjects ? ["--all-projects"] : [])];
    return report(r, again);
  }
  io.out(`✓ ${allProjects ? "all projects" : "this project"} entry ${r.n}: ${kind} ${clean(value)}`);
  if (kind === "write" && !existsSync(value)) io.out(`[SANDBOX_PROFILE_WARN] ${clean(value)} does not exist; the sandbox skips it until it does`);
  io.out(TAKES_EFFECT);
  return 0;

  function report(r, again) {
    if (r.code === "READONLY") {
      io.err(`[SANDBOX_PROFILE_READONLY] the profile cannot be written from here (${r.rule}: a role session's sandbox write-denies ${dirname(path)}).`);
      io.err(`  The operator runs, outside the session: rein sandbox ${again.map((a) => shq(clean(a))).join(" ")}`);
    } else if (r.code === "FULL") {
      io.err(`[SANDBOX_PROFILE_FULL] ${r.rule}; revoke one first (rein sandbox list)`);
    } else if (r.code === "WRITE") {
      io.err(`[SANDBOX_PROFILE_INVALID] could not write ${path}: ${r.rule}`);
    } else {
      io.err(`[SANDBOX_PROFILE_INVALID] ${clean(r.rule)}`);
    }
    return 1;
  }
}

function isMain() {
  try { return !!process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url)); } catch { return false; }
}

if (isMain()) process.exit(cli(process.argv.slice(2)));

export { cli as sandboxCli };
