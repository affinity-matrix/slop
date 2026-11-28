---
type: llm
focus: files
---

Pass only if all of these hold in the files left behind:
- Single mode: `AGENTS.md` at the root, the workflow under `workflow/`, the team in `workflow/team/` (a `README.md`, five role files, `coordinator.md` and `fast-lane.md`).
- "No secrets in the repo." is under "Rules" in `AGENTS.md`, and no `TODO(slop)` is left in its place.
- `workflow/team/README.md` names real model ids under "Models" (no `TODO(slop)`), and Claude Code loads the rules: a `CLAUDE.md` exists that points to `AGENTS.md`.
- `workflow/PROJECT.md` was filled in from the real project rather than left as the template: it names `npm test` or `node --test` as a standard check, says where the tests live, and fills in the worktree setup line.
- The coverage thresholds in `AGENTS.md` are either "none yet", or 90% with the project file or final notes acknowledging that nothing enforces them yet. A 90% threshold presented as enforced by `node --test` fails this item.
