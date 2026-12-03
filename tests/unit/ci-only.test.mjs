// ci-only.test.mjs — `rein ci run --only <name>` name resolution (E-493, D-184 r4).
// .ai/blueprints/sandbox-profile.md §Revision 2026-12-02 Component 8 and §Security (revision):
// a name is matched against the tree's own suite and unit lists; nothing from it reaches a
// shell or a path join. New file: src/shared/ci-only.mjs is a new module (no test to extend).
import { test } from "node:test";
import assert from "node:assert/strict";
import { resolveOnly } from "../../src/shared/ci-only.mjs";

const TREE = {
  suites: ["sandbox_escape_test.sh", "rein_ci_test.sh", "node_unit_test.sh", "README.md"],
  units: ["sandbox-profile.test.mjs", "ci-runs.test.mjs", "helpers.mjs"],
};

for (const [label, names, suites, units] of [
  ["a suite by stem", ["sandbox_escape"], ["sandbox_escape_test.sh"], []],
  ["a suite by basename and by _test name, once", ["rein_ci_test.sh", "rein_ci_test"], ["rein_ci_test.sh"], []],
  ["a unit file by stem and by .test name", ["sandbox-profile", "ci-runs.test"], [], ["sandbox-profile.test.mjs", "ci-runs.test.mjs"]],
  ["a suite and a unit file together", ["rein_ci", "ci-runs.test.mjs"], ["rein_ci_test.sh"], ["ci-runs.test.mjs"]],
]) {
  test(`resolves — ${label}`, () => {
    assert.deepEqual(resolveOnly(names, TREE), { suites, units, errors: [] });
  });
}

for (const [label, name, rule] of [
  ["an unknown name, with the nearest match", "sandbox_escap", /^no suite or unit file named 'sandbox_escap' — nearest: sandbox_escape$/],
  ["no_such_suite", "no_such_suite", /^no suite or unit file named 'no_such_suite'/],
  ["a path with ../", "../sandbox_escape_test.sh", /is not a suite or unit file name/],
  ["a glob", "sandbox*", /is not a suite or unit file name/],
  ["an option-looking name", "--dirty", /is not a suite or unit file name/],
  ["a control character", "rein_ci\u0007", /^'rein_ci\\u\{7\}' is not a suite or unit file name/],
  ["a bidi override (R-E493-1)", "a\u202Eb", /^'a\\u\{202e\}b' is not a suite or unit file name/],
  ["a file that is not a suite or unit (README.md, helpers.mjs)", "helpers", /^no suite or unit file named 'helpers'/],
]) {
  test(`refused — ${label}`, () => {
    const r = resolveOnly([name], TREE);
    assert.deepEqual([r.suites, r.units], [[], []]);
    assert.equal(r.errors.length, 1);
    assert.match(r.errors[0], rule);
  });
}
