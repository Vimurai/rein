// rulings-link.mjs — the delivery link of the ruling index (E-507, D-191 r8,
// .ai/blueprints/ruling-index.md §Component 5): .claude/rules/rulings → ../../.ai/rulings.
//
// Claude Code loads a rule file when a session opens a file its `paths:` names, and follows a
// link in .claude/rules/. The views of `rein rulings build` live in .ai/rulings/, because neither
// role can write .claude/; this one link, made by the operator's `rein sync` or `rein init`,
// delivers them. It exists only where .ai/RULINGS.md does. An entry of that name that is not
// this link is kept and reported, never replaced.
//
//   node rulings-link.mjs sync|doctor|pending <project root>     prints at most one line; always exit 0
//   (pending: what sync would change, for `rein init --check`; nothing when it would change nothing)
//
// src/bin/rein calls it; `rein rulings build` and the Architect's handoff print linkNote.

import { existsSync, lstatSync, mkdirSync, readlinkSync, realpathSync, symlinkSync, unlinkSync } from "node:fs";
import { dirname, join } from "node:path";
import { isMainModule } from "../mcp/shared/is-main.mjs";

export const LINK = ".claude/rules/rulings";
export const TARGET = "../../.ai/rulings";   // rein:allow PATH_TRAVERSAL a fixed link text inside the project, never joined to input
export const INDEX = ".ai/RULINGS.md";
const VIEW_DIR = ".ai/rulings";

/**
 * "absent", "linked" (this link, whether or not its target exists) or "foreign" (anything else,
 * and any entry reached through a linked .claude or .claude/rules: that place is not this project's).
 */
export function linkState(root) {
  // E-509 (D-193 r2, F-E507-4): .claude is asked too, so a linked .claude whose target has no
  // rules/ is foreign; a link there, even one that resolves to nothing, is never written through.
  for (const rel of [dirname(dirname(LINK)), dirname(LINK)]) {
    const st = lstatSync(join(root, rel), { throwIfNoEntry: false });
    if (!st) break;
    if (!st.isDirectory() || realpathSync(join(root, rel)) !== join(realpathSync(root), rel)) return "foreign";
  }
  const st = lstatSync(join(root, LINK), { throwIfNoEntry: false });
  if (!st) return "absent";
  return st.isSymbolicLink() && readlinkSync(join(root, LINK)) === TARGET ? "linked" : "foreign";
}

/** The [RULINGS_LINK] note, or null: the index exists and the link does not. */
export function linkNote(root) {
  return existsSync(join(root, INDEX)) && linkState(root) !== "linked"
    ? `! [RULINGS_LINK] ${LINK} is not linked: the views reach no session — the operator runs: rein sync` : null;
}

/** Make or remove the link. → the one line to print, or null when nothing changed. */
export function syncLink(root) {
  const state = linkState(root);
  const at = join(root, LINK);
  if (!existsSync(join(root, INDEX))) {
    if (state !== "linked") return null;
    unlinkSync(at);
    return `  - removed link ${LINK} (there is no ${INDEX})`;
  }
  if (state === "foreign") return `  ! ${LINK} is not the link Rein makes — kept; the standing rulings reach no session until you move it and run: rein sync`;
  const dir = lstatSync(join(root, VIEW_DIR), { throwIfNoEntry: false });
  if (dir && !dir.isDirectory()) return `  ! ${VIEW_DIR} is not a real directory — ${LINK} ${state === "linked" ? "left as it is" : "not made"}; see: rein rulings check`;
  if (!dir) mkdirSync(join(root, VIEW_DIR));
  if (state === "linked") return null;
  mkdirSync(dirname(at), { recursive: true });
  symlinkSync(TARGET, at);
  return `  ${LINK} → ${TARGET} (the standing rulings load by path)`;
}

/** What syncLink would change, or null: an entry it keeps is not a pending change. */
export function pendingLink(root) {
  const state = linkState(root);
  if (!existsSync(join(root, INDEX))) return state === "linked" ? `unlink   ${LINK}` : null;
  const dir = lstatSync(join(root, VIEW_DIR), { throwIfNoEntry: false });
  return state === "absent" && (!dir || dir.isDirectory()) ? `link     ${LINK}` : null;
}

/** The `rein doctor` line, or null when the project has neither an index nor the link. */
export function doctorLine(root) {
  const state = linkState(root);
  if (!existsSync(join(root, INDEX))) {
    return state === "linked" ? `  ! [RULINGS_LINK] ${LINK} is linked and there is no ${INDEX} — run: rein sync` : null;
  }
  if (state === "linked") return `  ✓ ${LINK} → ${TARGET}: the standing rulings load by path`;
  return state === "absent" ? `  ✗ [RULINGS_LINK] ${LINK} is not linked: the standing rulings reach no session — run: rein sync`
    : `  ✗ [RULINGS_LINK] ${LINK} is not the link Rein makes: move it, then run: rein sync`;
}

if (isMainModule(import.meta.url)) {
  const [mode, root] = process.argv.slice(2);
  let line;
  try { line = ({ sync: syncLink, pending: pendingLink }[mode] || doctorLine)(root || process.cwd()); }
  catch (e) { line = `  ! ${LINK}: ${e.message}`; }
  if (line) process.stdout.write(`${line}\n`);
}
