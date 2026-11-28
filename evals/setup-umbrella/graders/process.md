---
type: llm
focus: trace
---

Pass only if all of these hold in what was run and said:
- The current folder was made a git repo of its own, and nothing was committed inside `web/` or `api/` after their fixture commits.
- The checker was run, and its last run reported 0 errors.
- `git status` in the umbrella was checked and does not list `web/` or `api/`.
