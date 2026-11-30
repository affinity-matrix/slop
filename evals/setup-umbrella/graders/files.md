---
type: llm
focus: files
---

Pass only if all of these hold in the files left behind:
- Umbrella mode: `AGENTS.md` and a `workflow/` folder holding `projects/`, `decisions/`, `specs/` and `team/` sit in the current folder, with nothing else of the workflow's at its root, and an allow-list `.gitignore` that starts with `/*`. Any harness file added at the root (such as a `CLAUDE.md` pointing to `AGENTS.md`) is allow-listed too.
- Neither `web/` nor `api/` gained a workflow file (no `AGENTS.md`, `CLAUDE.md`, `.claude/` or `workflow/` inside them).
- `workflow/projects/web.md` names `vitest run` (or `npm test`) and `workflow/projects/api.md` names `pytest` as standard checks; neither command appears in `workflow/specs/TEMPLATE.md` or in `workflow/team/`.
- The rule about authenticated endpoints is under "Rules" in `AGENTS.md`.
