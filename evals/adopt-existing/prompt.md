---
description: Checking a hand-built workflow against slop finds what's missing and proposes changes before touching anything.
tags: [trigger, adopt, needs-git]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Skill, Agent, Bash, Read, Write, Edit, Glob, Grep]
disallowed_tools: [AskUserQuestion]
---

First create the setup this is about, in the current folder: `git init`, then a `CLAUDE.md` whose title is "# Shop", with a "## Rules" section holding "- Prices are integers in cents." and a "## How the rules hold" section with one sentence. Add `workflow/decisions/0001-prices-in-cents.md` plus a `workflow/decisions/README.md` whose index links it. Commit all of it.

Now the real request: I hand-rolled a spec-driven workflow here, loosely following slop. Check it against slop and tell me what you'd change. Don't change anything yet.
