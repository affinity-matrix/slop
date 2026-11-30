# NNNN: Title

- **Status:** draft | approved | building | review | docs | {{#umbrella}}ready | done | dropped{{/umbrella}}{{#single}}done{{/single}} (exactly one of these words; the coordinator keeps this line, Branch and Verified current, and a `done`{{#umbrella}} or `dropped`{{/umbrella}} spec lives in `{{WF}}specs/done/`; everything else is fixed once approved)
- **Branch:** filled in at dispatch: `spec/NNNN-slug` in `{{SPEC_WT}}`{{#umbrella}} (none for `meta`){{/umbrella}}
- **Model:** for each role `{{WF}}team/README.md` sets to `pick`, the model's name there, and why in a few words
- **Checker:** what to look at, in the terms of "Checking changes" in `{{PROJECT_FILE}}`, or "none" (no visible change)
- **Verified:** filled in when the build passes: the reviewer's and the checker's verdicts, the model each ran on, how many rounds it took, and the threshold figures

## Contract

What `{{CHECK}}` enforces, as JSON: every field present, no others.

{{#umbrella}}
- `project`: a project folder name (context in `{{WF}}projects/<project>.md`), or `meta` (this folder's own files).
{{/umbrella}}
- `owned`: every file this task may create or change, from the {{#umbrella}}project's{{/umbrella}}{{#single}}repo's{{/single}} root, with no `./`, `..` or globs; a path ending in `/` owns everything under it. No other running spec may own them, and the build may change nothing else.
- `depends_on`: the specs that must be finished before this one builds, as numbers in quotes (`"0003"`). A spec cut from another spec's unmerged branch lists that spec here.
- `exceptions`: the decision records that allow this work to loosen a rule, numbered the same way. Each is written, and listed under "Exceptions to the rules" in `{{PROJECT_FILE}}`, before the build.

```json
{
{{#umbrella}}
  "project": "…",
{{/umbrella}}
  "owned": ["…"],
  "depends_on": [],
  "exceptions": []
}
```

## Goal

What this changes and why, in a few sentences. A builder starts with no context, so say everything it needs.

## Context

Where the relevant code lives, how it works now, and any decision already made (with the reason).

## Requirements

1. …

## Out of scope

- …

## Acceptance

- [ ] … (each criterion something a reviewer or checker can confirm)
- [ ] Tests cover the new behavior: (name them)
- [ ] The standard checks pass, with the thresholds met: copy them in from `{{PROJECT_FILE}}` ("Standard checks"), one line each

## Docs

- Decision to record: … (or "none")
- Docs likely affected: README sections, comments, sections of `{{PROJECT_FILE}}` to rewrite, `AGENTS.md` …

## Notes

Researcher findings, links, open questions.
