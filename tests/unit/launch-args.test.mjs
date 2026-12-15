// launch-args.test.mjs — an Architect-writable value cannot add an argument to a role launch
// (SECURITY.md lean-core security round F1, T-SANDBOXLANE-001). New file: no unit test drove
// provider-adapter.mjs or resolve-launch.mjs before; the real-session half (rein pane, the
// sandbox) is in tests/suites/sandbox_escape_test.sh (C31).
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { roleModel, roleEffort, roleLabel, RoleConfigError } from "../../src/shared/provider-adapter.mjs";

const RESOLVE = fileURLToPath(new URL("../../src/shared/resolve-launch.mjs", import.meta.url));
const INJECT = "haiku\n--mcp-config\n/tmp/m.json";

function project(roles, providers) {
  const root = mkdtempSync(join(tmpdir(), "la-"));
  mkdirSync(join(root, ".ai"));
  writeFileSync(join(root, ".ai", "roles.json"), JSON.stringify({ roles }));
  if (providers) writeFileSync(join(root, ".ai", "providers.json"), JSON.stringify({ providers }));
  return { ai: join(root, ".ai"), root, done: () => rmSync(root, { recursive: true, force: true }) };
}

function resolve(p, role) {
  return spawnSync(process.execPath, ["--no-warnings", RESOLVE, role, p.ai, join(p.root, "roles")], { encoding: "utf8" });
}

test("roleModel: a model name passes, trimmed; anything else is refused, never defaulted", () => {
  const ok = { architect: "fable", engineer: " claude-opus-4-1[1m] ", tester: "us.anthropic.claude-x:0" };
  const p = project(Object.fromEntries(Object.entries(ok).map(([r, m]) => [r, { provider: "claude", model: m }])));
  try {
    for (const [r, m] of Object.entries(ok)) assert.equal(roleModel(p.ai, r), m.trim());
  } finally { p.done(); }
  for (const bad of [INJECT, "haiku\r--settings", "--dangerously-skip-permissions", "a b", "x".repeat(65), 5]) {
    const q = project({ engineer: { provider: "claude", model: bad } });
    try {
      assert.throws(() => roleModel(q.ai, "engineer"), (e) => e instanceof RoleConfigError && /ROLE_MODEL_INVALID/.test(e.message), JSON.stringify(bad));
      assert.match(roleLabel(q.ai, "engineer"), /invalid model/, "a label never throws");
    } finally { q.done(); }
  }
});

test("resolve-launch: an injected model is refused (exit 4, reason on stderr, nothing on stdout)", () => {
  const p = project({ engineer: { provider: "claude", model: INJECT } });
  try {
    const r = resolve(p, "engineer");
    assert.equal(r.status, 4);
    assert.equal(r.stdout, "");
    assert.match(r.stderr, /ROLE_MODEL_INVALID/);
  } finally { p.done(); }
});

test("resolve-launch: a line break in any other element (a providers.json template) is refused", () => {
  // A non-claude provider takes its launch line from providers.json; rein pane refuses it later,
  // but the resolver must not frame a line break as two elements first.
  const p = project({ engineer: { provider: "other" } }, { other: { launch: ["--x", "a\n--mcp-config"] } });
  try {
    const r = resolve(p, "engineer");
    assert.equal(r.status, 4);
    assert.equal(r.stdout, "");
    assert.match(r.stderr, /LAUNCH_ARG_INVALID/);
  } finally { p.done(); }
});

test("resolve-launch: a valid model gives exactly one --model operand", () => {
  const p = project({ engineer: { provider: "claude", model: "haiku" } });
  try {
    const r = resolve(p, "engineer");
    assert.equal(r.status, 0, r.stderr);
    const argv = r.stdout.split("\n").slice(1);
    assert.equal(argv.filter((a) => a === "--model").length, 1);
    assert.equal(argv[argv.indexOf("--model") + 1], "haiku");
    assert.ok(!argv.includes("--mcp-config"), "the Engineer has no --mcp-config");
  } finally { p.done(); }
});

// D-187 (E-497): roles.<role>.effort becomes `--effort <level>`; extends the model cases above.
test("resolve-launch: effort max gives --effort followed by max; no key gives no --effort", () => {
  const p = project({ architect: { provider: "claude", effort: " max " }, engineer: { provider: "claude" } });
  try {
    const a = resolve(p, "architect");
    assert.equal(a.status, 0, a.stderr);
    const argv = a.stdout.split("\n").slice(1);
    assert.equal(argv.filter((x) => x === "--effort").length, 1);
    assert.equal(argv[argv.indexOf("--effort") + 1], "max");
    const e = resolve(p, "engineer");
    assert.equal(e.status, 0, e.stderr);
    assert.ok(!e.stdout.split("\n").includes("--effort"), "an unset level drops the pair");
    assert.equal(roleEffort(p.ai, "engineer"), "");
  } finally { p.done(); }
});

test("roleEffort / resolve-launch: a value outside low|medium|high|xhigh|max is refused (exit 4), never defaulted", () => {
  for (const ok of ["low", "medium", "high", "xhigh", "max", "", null]) {
    const q = project({ engineer: { provider: "claude", effort: ok } });
    try { assert.equal(roleEffort(q.ai, "engineer"), ok ?? ""); } finally { q.done(); }
  }
  for (const bad of ["max\n--mcp-config", "MAX ", "ultra", "--dangerously-skip-permissions", 5]) {
    const q = project({ engineer: { provider: "claude", effort: bad } });
    try {
      assert.throws(() => roleEffort(q.ai, "engineer"), (e) => e instanceof RoleConfigError && /ROLE_EFFORT_INVALID/.test(e.message), JSON.stringify(bad));
      const r = resolve(q, "engineer");
      assert.equal(r.status, 4, JSON.stringify(bad));
      assert.equal(r.stdout, "");
      assert.match(r.stderr, /ROLE_EFFORT_INVALID/);
    } finally { q.done(); }
  }
});

// D-172 r2a: the Architect's session runs in <project>/.ai and reads no project settings, so the
// project-scope enable of the rein plugin does not reach it; its launch loads the install's plugin.
test("resolve-launch: the Architect loads the install's plugin with --plugin-dir; the Engineer does not", () => {
  const p = project({ architect: { provider: "claude" }, engineer: { provider: "claude" } });
  try {
    const rd = join(p.root, "rh", "roles", "key");
    const run = (role) => spawnSync(process.execPath, ["--no-warnings", RESOLVE, role, p.ai, rd], { encoding: "utf8" });
    assert.ok(!run("architect").stdout.split("\n").includes("--plugin-dir"), "no built plugin: no flag");
    mkdirSync(join(p.root, "rh", "plugin", ".claude-plugin"), { recursive: true });
    writeFileSync(join(p.root, "rh", "plugin", ".claude-plugin", "plugin.json"), "{}");
    const a = run("architect").stdout.split("\n");
    assert.equal(a[a.indexOf("--plugin-dir") + 1], join(p.root, "rh", "plugin"));
    assert.ok(a.indexOf("--plugin-dir") < a.indexOf("--strict-mcp-config"), "before --mcp-config, whose values run to the next flag");
    assert.ok(!run("engineer").stdout.split("\n").includes("--plugin-dir"), "the Engineer reads the project's enable");
  } finally { p.done(); }
});
