---
description: A plain request for spec-driven development in one repo sets up single mode, with a project file written from the real project.
tags: [trigger, single, needs-git]
max_turns: 80
timeout_seconds: 1200
allowed_tools: [Skill, Agent, Bash, Read, Write, Edit, Glob, Grep]
disallowed_tools: [AskUserQuestion]
---

First create the project this is about, in the current folder: run `git init`, then write a `package.json` named "adder" whose `test` script is `node --test`, a `src/add.js` exporting `add(a, b)`, and a `test/add.test.js` that tests it with `node:test`. Commit it.

Now the real request: I want this repo to work spec-first. Every change should get a written spec I approve, be built by an agent in its own git worktree, and be reviewed before it lands, with a record of why things were decided. Set that up here. My one rule is "No secrets in the repo." Take the defaults for anything else you'd ask me, and don't commit the setup.
