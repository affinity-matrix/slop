---
description: A code monorepo request is not a slop setup.
tags: [no-trigger]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Agent, Bash, Read, Write, Edit, Glob, Grep]
disallowed_tools: [AskUserQuestion]
---

Set up a pnpm workspace in this folder with two packages, `packages/ui` and `packages/utils`, where `ui` depends on `utils`. Just write the files; don't install anything.
