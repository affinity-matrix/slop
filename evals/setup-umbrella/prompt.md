---
description: Several repos that should share rules get an umbrella, which ignores the project repos and leaves them untouched.
tags: [trigger, umbrella, needs-git]
max_turns: 80
timeout_seconds: 1200
allowed_tools: [Skill, Agent, Bash, Read, Write, Edit, Glob, Grep]
disallowed_tools: [AskUserQuestion]
---

First create the setup this is about, in the current folder: two separate git repos in subfolders, `web` (a `package.json` whose `test` script is `vitest run`) and `api` (a `pyproject.toml` and a `tests/` folder run with `pytest`), each with one commit of its own. The current folder itself is not a repo.

Now the real request: I want both of these to follow the same engineering rules, with agents that write a spec, build it in a worktree and get it reviewed, but I don't want any of that workflow material inside the two repos themselves. Set it up. Rules: "Every public endpoint is authenticated." Take the defaults for anything else you'd ask me.
