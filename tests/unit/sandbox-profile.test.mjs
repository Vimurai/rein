// sandbox-profile.test.mjs — the operator's sandbox profile (E-487, D-179, D-180).
// .ai/blueprints/sandbox-profile.md §Security (one row per refusal rule), §Data Model (the file,
// the 64-entry limit) and §Component 2 (the merge into engineerSettings only). Whether the merged
// settings HOLD is measured by tests/tools/sandbox-profile-probe.sh (plans/e-487-…-measurement.md).
import { test } from "node:test";
import assert from "node:assert/strict";
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  addEntry, allProjectsPath, effectiveProfile, PROFILE_MAX, profilePath, readAllProjects, readProfile, revokeEntry, sandboxCli, validateEntry,
} from "../../src/shared/sandbox-profile.mjs";
import { architectSettings, ENGINEER_DOMAINS, engineerSettings, writeRoleFiles } from "../../src/shared/role-settings.mjs";

/** A fake home with ~/.rein and a project in it; everything under one temp dir. */
function world() {
  const home = realpathSync(mkdtempSync(join(tmpdir(), "sp-")));
  const reinHome = join(home, ".rein");
  const project = join(home, "proj");
  for (const d of [join(reinHome, "ci"), join(reinHome, "hooks"), join(project, ".ai"), join(project, ".claude"), join(home, ".ssh"), join(home, ".cache")]) mkdirSync(d, { recursive: true });
  return { home, reinHome, project, done: () => rmSync(home, { recursive: true, force: true }) };
}
const r = (w) => (kind, value, extra = {}) => validateEntry({ kind, value, reason: "why", ...extra }, w);
function writeProfile(w, doc) {
  const p = profilePath(w.project, w.reinHome);
  mkdirSync(join(p, ".."), { recursive: true });
  writeFileSync(p, typeof doc === "string" ? doc : JSON.stringify(doc));
}

// ── §Security: one row per refusal rule ─────────────────────────────────────────────────────
const REFUSED = [
  ["domain '*'", "domain", "*", /opens every host/],
  ["domain: wildcard not leading", "domain", "api.*.example.com", /only as a leading/],
  ["domain: '*.' with one label after it", "domain", "*.com", /two labels/],
  ["domain: localhost", "domain", "localhost:8080", /localhost/],
  ["domain: an IP address with no port", "domain", "203.0.113.7", /needs a port/],
  ["domain: loopback with a port (E-487 M3 fallback)", "domain", "127.0.0.1:5432", /M3/],
  ["domain: a private address with a port (E-487 M3 fallback)", "domain", "192.168.1.10:80", /M3/],
  ["domain: a URL is not a host", "domain", "https://pypi.org", /host name/],
  // E-487 review: every other spelling of an IPv4 address the resolver accepts.
  ["domain: short IPv4 '127.1' (no port)", "domain", "127.1", /four decimal numbers/],
  ["domain: integer IPv4 '2130706433'", "domain", "2130706433", /four decimal numbers/],
  ["domain: hex IPv4 '0x7f000001'", "domain", "0x7f000001", /four decimal numbers/],
  ["domain: octal octet '0177.0.0.1:80'", "domain", "0177.0.0.1:80", /four decimal numbers/],
  ["domain: short private IPv4 '10.1:5432'", "domain", "10.1:5432", /four decimal numbers/],
  ["write: '/'", "write", "/", /'\/'/],
  ["write: the home directory", "write", "<home>", /home directory/],
  ["write: an ancestor of home", "write", "<home>/..", /home directory/],
  ["write: inside ~/.rein", "write", "<home>/.rein/roles", /\.rein/],
  ["write: ~/.ssh", "write", "<home>/.ssh", /\.ssh/],
  ["write: a Claude config dir", "write", "<home>/.claude-work/x", /Claude config/],
  ["write: a shell start-up file", "write", "<home>/.zshrc", /start-up file/],
  ["write: inside the project", "write", "<home>/proj/.git/hooks", /inside the project/],
  ["write: a relative path", "write", "cache/pip", /absolute/],
  // E-487 security round (F-E487-2, F-E487-4).
  ["write: ~/.local (holds ~/.local/bin/claude)", "write", "<home>/.local/bin", /\.local/],
  ["write: a dot-entry directly under home (~/.bash_aliases)", "write", "<home>/.bash_aliases", /dot-entry/],
  ["write: a directory on PATH", "write", "<home>/tools/bin", /on PATH/, {}, { path: "/usr/bin:<home>/tools/bin" }],
  ["write: a glob", "write", "<home>/.cache/*", /glob/],
  ["write: a control character", "write", "<home>/.cache/a\u001b]0;x\u0007", /control character/],
  ["exclude: longer than 120 characters", "exclude", `make ${"x".repeat(120)}`, /120/],
  ["exclude: a second command by ';'", "exclude", "make build; curl evil", /';'/],
  ["exclude: command substitution", "exclude", "make $(id)", /'\$\('/],
  ["exclude: a path as the first word", "exclude", "/usr/bin/docker *", /no path/],
  ["exclude: a wildcard as the first word", "exclude", "dock* ps", /no wildcard/],
  ["exclude: a shell as the first word", "exclude", "bash *", /'bash' is refused/],
  ["exclude: a tab as a word break ('bash\\t-c *', F-E487-1)", "exclude", "bash\t-c *", /plain space/],
  ["exclude: a wrapper that runs its argument ('timeout 1 bash -c …')", "exclude", "timeout *", /'timeout' is refused/],
  ["exclude: rein other than `rein ci run` (D-180 r2)", "exclude", "rein gate *", /'rein' is refused/],
  ["entry: an unknown kind", "socket", "/var/run/docker.sock", /unknown kind/],
  ["entry: a reason with a newline", "domain", "pypi.org", /reason/, { reason: "a\nb" }],
  ["entry: prompt on a domain", "domain", "pypi.org", /prompt/, { prompt: false }],
  ["entry: 'rein ci run *' with prompt false (D-180 r3, F-E487-3)", "exclude", "rein ci run *", /always prompts/, { prompt: false }],
  ["entry: a C1 control in the reason", "domain", "pypi.org", /reason/, { reason: "a\u009bb" }],
  // D-185 r2 (F-E491-1): the first word is folded — lower case, one trailing `.exe` removed.
  ["exclude: 'Rein ci *', rein in another case", "exclude", "Rein ci *", /'Rein' is refused/],
  ["exclude: 'REIN.EXE ci run *', not the built-in value as typed", "exclude", "REIN.EXE ci run *", /'REIN\.EXE' is refused/],
  ["exclude: 'BASH -c *'", "exclude", "BASH -c *", /'BASH' is refused/],
  ["exclude: 'bash.exe -c *'", "exclude", "bash.exe -c *", /'bash\.exe' is refused/],
  // D-185 r3 (R-E492-1): the Windows shells, and a versioned interpreter.
  ["exclude: 'cmd.exe /c *'", "exclude", "cmd.exe /c *", /'cmd\.exe' is refused/],
  ["exclude: 'powershell.exe *'", "exclude", "powershell.exe *", /'powershell\.exe' is refused/],
  ["exclude: 'wsl.exe *'", "exclude", "wsl.exe *", /'wsl\.exe' is refused/],
  ["exclude: 'python3.12 -c *'", "exclude", "python3.12 -c *", /'python3\.12' is refused/],
  ["entry: 'Rein ci run' with prompt false names D-180 r3", "exclude", "Rein ci run", /D-180 r3/, { prompt: false }],
  // D-186 r3 (F-E494-3): the first word is plain ASCII — U+017F 'ſ' is refused for the character.
  ["exclude: 'ſh -c *' (U+017F)", "exclude", "ſh -c *", /D-186 r3/],
  ["exclude: 'baſh -c *' (U+017F)", "exclude", "baſh -c *", /D-186 r3/],
  // D-186 r4 (F-E494-1): the aliases, and a refused name followed by a digit, '.' or '-'.
  ["exclude: 'rbash -c *'", "exclude", "rbash -c *", /'rbash' is refused/],
  ["exclude: 'nawk *'", "exclude", "nawk *", /'nawk' is refused/],
  ["exclude: 'luajit *'", "exclude", "luajit *", /'luajit' is refused/],
  ["exclude: 'php-cgi *'", "exclude", "php-cgi *", /'php-cgi' is refused/],
  ["exclude: 'perl5.40-x86_64-linux-gnu -e *'", "exclude", "perl5.40-x86_64-linux-gnu -e *", /'perl5\.40-x86_64-linux-gnu' is refused/],
  ["exclude: 'python3-config *'", "exclude", "python3-config *", /'python3-config' is refused/],
];
for (const [name, kind, value, rule, extra, env] of REFUSED) {
  test(`refused — ${name}`, () => {
    const w = world();
    try {
      const opts = env ? { ...w, path: env.path.replaceAll("<home>", w.home) } : w;
      const v = validateEntry({ kind, value: value.replace("<home>", w.home), reason: "why", ...extra }, opts);
      assert.equal(v.ok, false, `${value} must be refused`);
      assert.match(v.rule, rule);
    } finally { w.done(); }
  });
}

test("refused — write: a symlink from an allowed path into ~/.rein is resolved before the test", () => {
  const w = world();
  try {
    symlinkSync(join(w.reinHome, "hooks"), join(w.home, ".cache", "link"));
    const v = r(w)("write", join(w.home, ".cache", "link", "x"));
    assert.equal(v.ok, false);
    assert.match(v.rule, /\.rein/);
  } finally { w.done(); }
});

test("accepted — the allowed forms, and D-180 r2's two exact rein values", () => {
  const w = world();
  try {
    const ok = [
      ["domain", "pypi.org"], ["domain", "*.pythonhosted.org"], ["domain", "db.example.com:5432"], ["domain", "203.0.113.7:443"],
      ["write", join(w.home, ".cache", "pip")], ["write", join(w.home, ".cache", "not-yet")],
      ["exclude", "docker compose *"], ["exclude", "docker"], ["exclude", "rein ci run"], ["exclude", "rein ci run *"],
      ["exclude", "make *"], ["exclude", "Docker.EXE ps"], ["exclude", "nodemon *"], ["exclude", "cmdtool *"],
      ["exclude", "g++ *"], ["exclude", "sha256sum *"], ["exclude", "shellcheck *"],
    ];
    for (const [k, v] of ok) assert.deepEqual(r(w)(k, v), { ok: true, rule: null }, `${k} ${v}`);
    assert.equal(r(w)("exclude", "rein ci run --no-prompt").ok, false, "only the two exact values");
  } finally { w.done(); }
});

// ── §Data Model: the file ───────────────────────────────────────────────────────────────────
test("a file that is not JSON gives 0 entries and one report line, and never throws", () => {
  const w = world();
  try {
    writeProfile(w, "{ not json");
    const p = readProfile(w.project, w.reinHome, { home: w.home });
    assert.equal(p.entries.length, 0);
    assert.equal(p.lines.length, 1);
    assert.match(p.lines[0], /^\[SANDBOX_PROFILE_REFUSED\] .*not valid JSON — no entries applied$/);
    writeProfile(w, { version: 2, entries: [{ kind: "domain", value: "pypi.org", reason: "x" }] });
    assert.equal(readProfile(w.project, w.reinHome, { home: w.home }).entries.length, 0, "an unknown version gives no entries");
    assert.deepEqual(readProfile(join(w.home, "elsewhere"), w.reinHome).lines, [], "no file: no entries, no line");
  } finally { w.done(); }
});

test("65 entries: the 65th is refused, by the reader and by add", () => {
  const w = world();
  try {
    const entries = Array.from({ length: PROFILE_MAX + 1 }, (_, i) => ({ kind: "domain", value: `h${i}.example.com`, reason: "x" }));
    writeProfile(w, { version: 1, entries });
    const p = readProfile(w.project, w.reinHome, { home: w.home });
    assert.equal(p.entries.length, PROFILE_MAX);
    assert.deepEqual(p.refused, [{ n: 65, rule: "more than 64 entries" }]);
    writeProfile(w, { version: 1, entries: entries.slice(0, PROFILE_MAX) });
    const a = addEntry(w.project, w.reinHome, { kind: "domain", value: "one-more.example.com", reason: "x" }, { home: w.home });
    assert.deepEqual([a.ok, a.code], [false, "FULL"]);
  } finally { w.done(); }
});

test("a refused entry is dropped and reported; the rest apply", () => {
  const w = world();
  try {
    writeProfile(w, { version: 1, entries: [{ kind: "domain", value: "*", reason: "x" }, { kind: "domain", value: "pypi.org", reason: "x" }] });
    const p = readProfile(w.project, w.reinHome, { home: w.home });
    assert.deepEqual(p.entries.map((e) => e.value), ["pypi.org"]);
    assert.deepEqual(p.lines, ["[SANDBOX_PROFILE] 1 entries: 1 domain, 0 write, 0 exclude (0 prompts)", "[SANDBOX_PROFILE_REFUSED] entry 1: a domain of '*' opens every host"]);
  } finally { w.done(); }
});

test("add then revoke: the file is mode 0600 and revoke removes the numbered entry", () => {
  const w = world();
  try {
    assert.equal(addEntry(w.project, w.reinHome, { kind: "domain", value: "pypi.org", reason: "pip" }, { home: w.home }).n, 1);
    assert.equal(addEntry(w.project, w.reinHome, { kind: "exclude", value: "make *", reason: "build" }, { home: w.home }).n, 2);
    assert.equal(statSync(profilePath(w.project, w.reinHome)).mode & 0o777, 0o600);
    const rv = revokeEntry(w.project, w.reinHome, 1);
    assert.equal(rv.entry.value, "pypi.org");
    assert.deepEqual(readProfile(w.project, w.reinHome).entries.map((e) => [e.value, e.prompt]), [["make *", true]]);
    assert.equal(revokeEntry(w.project, w.reinHome, 5).rule, "no entry 5");
  } finally { w.done(); }
});

test("a write the role dir refuses reads as READONLY (a role session's sandbox)", { skip: process.getuid?.() === 0 && "root ignores the mode" }, () => {
  const w = world();
  try {
    mkdirSync(join(w.reinHome, "roles"));
    chmodSync(join(w.reinHome, "roles"), 0o500);
    const a = addEntry(w.project, w.reinHome, { kind: "domain", value: "pypi.org", reason: "x" }, { home: w.home });
    assert.deepEqual([a.ok, a.code], [false, "READONLY"]);
    const lines = [];
    const rc = sandboxCli(["--ai-dir", join(w.project, ".ai"), "--rein-home", w.reinHome, "allow", "domain", "pypi.org", "--reason", "pip install"],
      { out: (s) => lines.push(s), err: (s) => lines.push(s) });
    assert.equal(rc, 1);
    assert.match(lines[0], /^\[SANDBOX_PROFILE_READONLY\]/);
    assert.match(lines[1], /rein sandbox allow domain pypi.org --reason 'pip install'$/);
    chmodSync(join(w.reinHome, "roles"), 0o700);
  } finally { w.done(); }
});

// ── §Component 2: the merge ─────────────────────────────────────────────────────────────────
test("engineerSettings merges a 3-entry profile; architectSettings is unchanged by the same file", () => {
  const w = world();
  try {
    const before = architectSettings(w.project, w.reinHome);
    const cache = join(w.home, ".cache", "pip");
    writeProfile(w, { version: 1, entries: [
      { kind: "domain", value: "pypi.org", reason: "pip" },
      { kind: "write", value: cache, reason: "pip cache" },
      { kind: "exclude", value: "docker compose *", reason: "stack" },
    ] });
    const s = engineerSettings(w.project, w.reinHome);
    assert.deepEqual(s.sandbox.network.allowedDomains, [...ENGINEER_DOMAINS, "pypi.org"], "the default 4 hosts, then the entry");
    assert.deepEqual(s.sandbox.filesystem.allowWrite, [join(w.reinHome, "ci"), cache]);
    assert.deepEqual(s.sandbox.excludedCommands, [...BUILT_IN, "docker compose *"]);
    assert.deepEqual(s.permissions.ask, [...BUILT_IN_ASK, "Bash(docker compose *)"], "an exclude prompts by default (M2 passed)");
    assert.equal(s.sandbox.allowUnsandboxedCommands, false, "the profile only adds");
    assert.deepEqual(architectSettings(w.project, w.reinHome), before);
  } finally { w.done(); }
});

test("engineerSettings: prompt false adds no ask rule; duplicates of a default are removed", () => {
  const w = world();
  try {
    writeProfile(w, { version: 1, entries: [
      { kind: "domain", value: "github.com", reason: "dup" },
      { kind: "exclude", value: "docker compose *", prompt: false, reason: "operator chose no prompt" },
    ] });
    const s = engineerSettings(w.project, w.reinHome);
    assert.deepEqual(s.sandbox.network.allowedDomains, ENGINEER_DOMAINS);
    assert.deepEqual(s.sandbox.excludedCommands, [...BUILT_IN, "docker compose *"]);
    assert.deepEqual(s.permissions.ask, BUILT_IN_ASK);
  } finally { w.done(); }
});

// ── Revision 2026-12-02 §Component 6 (E-491, D-184 r1, r2): the built-in CI entries ──────────
const BUILT_IN = ["rein ci run", "rein ci run *"];
const BUILT_IN_ASK = BUILT_IN.map((v) => `Bash(${v})`);
for (const [name, doc] of [
  ["no profile file", undefined],
  ["an empty profile", { version: 1, entries: [] }],
  ["a profile that already holds rein ci run", { version: 1, entries: [
    { kind: "exclude", value: "rein ci run", reason: "ci" }, { kind: "exclude", value: "rein ci run *", reason: "ci" }] }],
]) {
  test(`engineerSettings writes the built-in CI entries once, prompting — ${name}`, () => {
    const w = world();
    try {
      if (doc) writeProfile(w, doc);
      const s = engineerSettings(w.project, w.reinHome);
      assert.deepEqual(s.sandbox.excludedCommands, BUILT_IN);
      assert.deepEqual(s.permissions.ask, BUILT_IN_ASK);
    } finally { w.done(); }
  });
}

test("rein sandbox list shows the built-in entries with no profile file; revoke refuses them by name", () => {
  const w = world();
  try {
    const run = (...a) => { const out = []; const rc = sandboxCli(["--ai-dir", join(w.project, ".ai"), "--rein-home", w.reinHome, ...a], { out: (s) => out.push(s), err: (s) => out.push(s) }); return { rc, out }; };
    const l = run("list");
    assert.equal(l.rc, 0);
    assert.ok(l.out.some((x) => x.includes("built-in") && x.includes("rein ci run *")), l.out.join("\n"));
    for (const a of [["built-in"], ["rein", "ci", "run"], ["rein ci run *"]]) {
      const r = run("revoke", ...a);
      assert.equal(r.rc, 1, a.join(" "));
      assert.match(r.out[0], /built in \(D-184 r1\)/);
    }
  } finally { w.done(); }
});

test("writeRoleFiles prints the launch lines on stderr; profileLines false (rein pane architect) prints none", () => {
  const w = world();
  const write = process.stderr.write;
  const got = [];
  try {
    writeProfile(w, { version: 1, entries: [{ kind: "domain", value: "pypi.org", reason: "x" }, { kind: "domain", value: "*", reason: "x" }] });
    process.stderr.write = (c) => { got.push(String(c)); return true; };
    writeRoleFiles({ aiDir: join(w.project, ".ai"), reinHome: w.reinHome, roles: ["engineer"] });
    const n = got.length;
    writeRoleFiles({ aiDir: join(w.project, ".ai"), reinHome: w.reinHome, roles: ["engineer"], profileLines: false });
    process.stderr.write = write;
    assert.deepEqual(got.slice(0, n).map((l) => l.split(" ")[0]), ["[SANDBOX_PROFILE]", "[SANDBOX_PROFILE_REFUSED]"]);
    assert.equal(got.length, n, "no lines when profileLines is false");
  } finally { process.stderr.write = write; w.done(); }
});

test("revoke takes a plain entry number only: '1e0' and '0x1' remove nothing (F-E487-6)", () => {
  const w = world();
  try {
    addEntry(w.project, w.reinHome, { kind: "domain", value: "pypi.org", reason: "x" }, { home: w.home });
    for (const n of ["1e0", "0x1", "01", "-1"]) {
      const rc = sandboxCli(["--ai-dir", join(w.project, ".ai"), "--rein-home", w.reinHome, "revoke", n], { out: () => {}, err: () => {} });
      assert.equal(rc, 1, n);
    }
    assert.equal(readProfile(w.project, w.reinHome).entries.length, 1);
  } finally { w.done(); }
});

// ── Revision 2026-12-02 §Component 7 (E-492, D-184 r3): the profile for all projects ─────────
function writeAll(w, doc) {
  mkdirSync(join(w.reinHome, "roles"), { recursive: true });
  writeFileSync(allProjectsPath(w.reinHome), typeof doc === "string" ? doc : JSON.stringify(doc));
}
const cliIn = (w) => (...a) => { const out = []; const rc = sandboxCli(["--ai-dir", join(w.project, ".ai"), "--rein-home", w.reinHome, ...a], { out: (s) => out.push(s), err: (s) => out.push(s) }); return { rc, out }; };

test("all projects: a domain entry reaches a project that has no profile file", () => {
  const w = world();
  try {
    writeAll(w, { version: 1, entries: [{ kind: "domain", value: "pypi.org", reason: "pip" }, { kind: "exclude", value: "docker compose *", reason: "stack" }] });
    const s = engineerSettings(w.project, w.reinHome);
    assert.deepEqual(s.sandbox.network.allowedDomains, [...ENGINEER_DOMAINS, "pypi.org"]);
    assert.deepEqual(s.sandbox.excludedCommands, [...BUILT_IN, "docker compose *"]);
    assert.deepEqual(effectiveProfile(w.project, w.reinHome).lines, ["[SANDBOX_PROFILE] all projects: 2 entries: 1 domain, 0 write, 1 exclude (1 prompts)"]);
  } finally { w.done(); }
});

test("all projects: the same entry in both files appears once, the all-projects one first", () => {
  const w = world();
  try {
    writeAll(w, { version: 1, entries: [{ kind: "domain", value: "pypi.org", reason: "a" }, { kind: "exclude", value: "make *", reason: "a" }] });
    writeProfile(w, { version: 1, entries: [{ kind: "domain", value: "crates.io", reason: "p" }, { kind: "domain", value: "pypi.org", reason: "p" }, { kind: "exclude", value: "make *", reason: "p" }] });
    const s = engineerSettings(w.project, w.reinHome);
    assert.deepEqual(s.sandbox.network.allowedDomains, [...ENGINEER_DOMAINS, "pypi.org", "crates.io"]);
    assert.deepEqual(s.sandbox.excludedCommands, [...BUILT_IN, "make *"]);
    assert.deepEqual(s.permissions.ask, [...BUILT_IN_ASK, "Bash(make *)"]);
  } finally { w.done(); }
});

test("D-185: a folded first word is checked, the entry is stored as typed", () => {
  const w = world();
  try {
    const cli = cliIn(w);
    for (const v of ["Rein ci *", "REIN.EXE ci run *", "BASH -c *", "bash.exe -c *", "cmd.exe /c *", "powershell.exe *", "wsl.exe *", "python3.12 -c *"]) {
      const r = cli("allow", "exclude", v, "--reason", "t");
      assert.equal(r.rc, 1, v);
      assert.match(r.out[0], /^\[SANDBOX_PROFILE_INVALID\]/, v);
    }
    const np = cli("allow", "exclude", "Rein ci run", "--reason", "t", "--no-prompt");
    assert.equal(np.rc, 1);
    assert.match(np.out[0], /D-180 r3/);
    for (const v of ["make *", "rein ci run *", "Docker.EXE ps"]) assert.equal(cli("allow", "exclude", v, "--reason", "t").rc, 0, v);
    assert.deepEqual(readProfile(w.project, w.reinHome, { home: w.home }).entries.map((e) => e.value), ["make *", "rein ci run *", "Docker.EXE ps"]);
  } finally { w.done(); }
});

test("all projects: an exclude with prompt false there and prompt true here still asks (D-185 r6)", () => {
  const w = world();
  try {
    writeAll(w, { version: 1, entries: [{ kind: "exclude", value: "make *", reason: "a", prompt: false }] });
    writeProfile(w, { version: 1, entries: [{ kind: "exclude", value: "make *", reason: "p", prompt: true }] });
    const s = engineerSettings(w.project, w.reinHome);
    assert.deepEqual(s.sandbox.excludedCommands, [...BUILT_IN, "make *"]);
    assert.deepEqual(s.permissions.ask, [...BUILT_IN_ASK, "Bash(make *)"]);
  } finally { w.done(); }
});

test("all projects: a write entry is refused, by the reader and by allow --all-projects", () => {
  const w = world();
  try {
    const cache = join(w.home, ".cache", "pip");
    writeAll(w, { version: 1, entries: [{ kind: "write", value: cache, reason: "x" }, { kind: "domain", value: "pypi.org", reason: "x" }] });
    const a = readAllProjects(w.reinHome, { home: w.home });
    assert.deepEqual(a.entries.map((e) => e.value), ["pypi.org"]);
    assert.match(a.refused[0].rule, /write entry is refused in the all-projects file/);
    assert.deepEqual(engineerSettings(w.project, w.reinHome).sandbox.filesystem.allowWrite, [join(w.reinHome, "ci")]);
    const r = cliIn(w)("allow", "write", cache, "--reason", "x", "--all-projects");
    assert.equal(r.rc, 1);
    assert.match(r.out[0], /^\[SANDBOX_PROFILE_INVALID\] a write entry is refused in the all-projects file/);
  } finally { w.done(); }
});

test("all projects: an unreadable file gives the default settings plus the built-in entries, with one line", { skip: process.getuid?.() === 0 && "root ignores the mode" }, () => {
  const w = world();
  try {
    mkdirSync(join(w.reinHome, "roles"));
    const base = engineerSettings(w.project, w.reinHome);
    const file = allProjectsPath(w.reinHome);
    const elsewhere = join(w.home, "elsewhere.json");
    writeFileSync(elsewhere, JSON.stringify({ version: 1, entries: [{ kind: "domain", value: "pypi.org", reason: "x" }] }));
    const cases = {
      "not JSON": () => writeAll(w, "{"),
      "mode 000": () => { writeAll(w, JSON.stringify({ version: 1, entries: [] })); chmodSync(file, 0); },
      "a symlink": () => symlinkSync(elsewhere, file),
      "a FIFO": () => execFileSync("mkfifo", [file]),
    };
    for (const [name, make] of Object.entries(cases)) {
      rmSync(file, { force: true });
      make();
      const p = effectiveProfile(w.project, w.reinHome);
      assert.equal(p.lines.length, 1, name);
      assert.match(p.lines[0], /^\[SANDBOX_PROFILE_REFUSED\] .*sandbox\.engineer\.json .* — no entries applied$/, name);
      assert.deepEqual(engineerSettings(w.project, w.reinHome), base, name);
    }
  } finally { w.done(); }
});

test("rein sandbox: allow --all-projects writes the all-projects file; list shows origins; revoke takes the origin", () => {
  const w = world();
  try {
    const run = cliIn(w);
    assert.equal(run("allow", "domain", "pypi.org", "--reason", "pip", "--all-projects").rc, 0);
    assert.equal(run("allow", "domain", "crates.io", "--reason", "cargo").rc, 0);
    assert.equal(JSON.parse(readFileSync(allProjectsPath(w.reinHome), "utf8")).entries[0].value, "pypi.org");
    assert.equal(statSync(allProjectsPath(w.reinHome)).mode & 0o777, 0o600);
    const l = run("list").out;
    const origin = (v) => l.find((x) => x.includes(` ${v} `))?.trim().split(/\s{2,}/)[0];
    assert.deepEqual([origin("rein ci run"), origin("pypi.org"), origin("crates.io")], ["built-in", "all projects", "this project"]);
    assert.equal(run("revoke", "--all-projects", "1").rc, 0);
    assert.deepEqual(readAllProjects(w.reinHome).entries, []);
    assert.deepEqual(readProfile(w.project, w.reinHome).entries.map((e) => e.value), ["crates.io"]);
  } finally { w.done(); }
});
