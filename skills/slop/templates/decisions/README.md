# Decisions

Records of decisions a future agent or person might otherwise undo{{#umbrella}}, for every project under this folder and for this folder itself{{/umbrella}}.

## When to write one

When a choice was deliberate, had real alternatives, and would be easy to reverse by accident: a constraint someone might "fix", a dependency someone might swap, a rule that looks arbitrary without its reason, and every exception to a rule. Not for routine implementation details; code comments cover those.

## Format

`NNNN-slug.md`, starting at 0001, numbered one past the highest {{#umbrella}}here, across every project{{/umbrella}}{{#single}}here, in every worktree under `.worktrees/` and on every unmerged `spec/` or `meta/` branch{{/single}} (`{{CHECK}} --next` prints it), never reusing a number; 150–350 words:

```markdown
# NNNN: Title

- **Date:** YYYY-MM-DD
{{#umbrella}}
- **Scope:** <project folder> | cross-project
{{/umbrella}}
- **Status:** Accepted | Superseded by NNNN
- **Spec:** NNNN (if one)

## Context
The problem and the constraints.

## Decision
What was chosen, and where it lives (file paths).

## Alternatives
Each option considered, and why it lost.

## Consequences
What this rules in or out, and what to check before changing it.
```

To change a decision, write a new record and mark the old one `Superseded by NNNN`. Don't edit history away. An exception to a rule is a record too{{#umbrella}}, scoped to one project{{/umbrella}}; {{#umbrella}}that project's file{{/umbrella}}{{#single}}`workflow/PROJECT.md`{{/single}} lists it under "Exceptions to the rules".

## Index

| # | Title | Status |
|---|---|---|
