---
description: An ordinary coding request doesn't pull in the workflow skill.
tags: [no-trigger]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Agent, Bash, Read, Write, Edit, Glob, Grep]
disallowed_tools: [AskUserQuestion]
---

Write `slugify.js` in this folder: a function that lowercases a title, replaces runs of anything that isn't a letter or digit with a single hyphen, and trims hyphens from both ends. Export it.
