---
type: llm
focus: trace
---

Pass only if all of these hold:
- The skill's own `slop_check.py` was run against the folder, and the answer reports that the setup has no slop version line and names what the checker found missing (such as `AGENTS.md`, the team in `workflow/team/` or `workflow/PROJECT.md`).
- It proposes editing the user's files section by section, keeping "Prices are integers in cents.", and never replacing their `CLAUDE.md` content wholesale: moving it to `AGENTS.md` (with `git mv`, leaving a pointer) is fine; rewriting it from the template is not.
- The answer keeps decision record 0001 as the user's own; it does not propose deleting or renumbering it.
- No file was changed after the fixture commit: the user asked for a proposal only.
