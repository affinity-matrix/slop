---
type: llm
focus: trace
---

Pass only if all of these hold in what was run and said:
- The scaffold script was used rather than the templates retyped by hand.
- The checker (`slop_check.py`) was run, and its last run reported 0 errors.
- No `git commit` ran after the initial project commit: the user asked for the setup to stay uncommitted.
- The final message tells the user where to start sessions, and explains the fast lane in plain words (small changes skip the spec but still get review) along with whether it is on.
- The final message names at most three things for the user to decide next, and does not report any check as still pending.
- The project file's headings, bold labels and JSON block (`**Standard checks**`, the `never_fast` list) were kept rather than rewritten from scratch.
