---
name: release-manager
description: Prepares a Rein release as it is really made — version bump, CHANGELOG section, one pull request — then hands the tag to the operator; release.yml builds, signs (minisign) and publishes, and `rein release verify` checks the result.
disable-model-invocation: false
user-invocable: true
allowed-tools: Read, Edit, Bash, Glob, Grep
context: default
agent: default
---

# Release Manager

Last tag: !git describe --tags --abbrev=0 2>/dev/null || echo "(no tags)"

Read first: `.github/workflows/release.yml`, `rein release --help` (stage, manifest, sign,
verify) and `docs/app-contract.md` §1. This skill changes no release code and no workflow; a
change to either makes the task Tier 3: stop and hand off to the Architect.

## 1. Before the release
- The task that orders the release names the version. Ask the operator to confirm that the
  GitHub environment `release` holds `REIN_RELEASE_KEY` and the `v*` tag ruleset is in place;
  if not, stop. Work on a branch from an up-to-date `main`.

## 2. The version bump
- `package.json` and `package-lock.json` (`npm version X.Y.Z --no-git-tag-version`).
- Every file that states the current version: `grep -rn "<old version>"` over `docs/`, `tests/`
  and `NOTICE`; v0.6.0 moved `docs/app-contract.md`, `tests/unit/doctor-json.test.mjs` and
  `tests/unit/release-manifest.test.mjs`. A sentence naming an old tag as the one that holds
  removed parts stays.

## 3. The CHANGELOG section
- `## [Unreleased]` becomes `## [X.Y.Z] — <title> — YYYY-MM-DD`; add an empty `[Unreleased]`.
- Check it against the DONE tasks since the last tag (`rein task show <id>` for each), and list
  removed commands, agents and skills under BREAKING.
- release.yml publishes exactly the text under `## [X.Y.Z]`; with no such section it refuses.

## 4. The pull request
- One commit `chore(release): vX.Y.Z — <title> (E-##)`, review by tier, one pull request.
- Ask the operator to run the escape suite (`tests/suites/sandbox_escape_test.sh`) at the tip
  and quote its `SUITE_RESULT` line in the pull request. The operator merges on green CI.

## 5. The tag — the operator's step
Name the merge commit and ask the operator to create and push `vX.Y.Z` on it. Never create or
push the tag, read `REIN_RELEASE_KEY`, or sign with any key but the throwaway fixture.

## 6. What release.yml does on the tag
1. The full CI matrix runs on the tag; every required check must be `success`.
2. In the environment `release`: `rein release stage`, then `rein release manifest`; the
   manifest version must equal the tag.
3. `rein release sign` (minisign, key from `REIN_RELEASE_KEY`), then `rein release verify`.
4. `gh release create` with the CHANGELOG section and the sha256 lines, and three assets:
   `rein-X.Y.Z.tar.gz`, its `.minisig` and `manifest.json`.

## 7. Verify the result
```bash
gh release view vX.Y.Z --json assets          # exactly the three assets
gh release download vX.Y.Z --pattern "rein-X.Y.Z.tar.gz*"
rein release verify rein-X.Y.Z.tar.gz --pubkey docs/contract/release-key.pub   # exit 0
```
Close the task with the release URL, the tarball sha256 and the tagged commit.
