# The team

Who does the work, on which model, and how the coordinator starts each one. This is the only file that names a model: to change who runs what, edit it here.

## Roles

| Role | Model | Does |
|---|---|---|
| builder | {{BUILDER_MODEL}} | builds one approved spec or fast-lane brief in its worktree |
| reviewer | {{REVIEWER_MODEL}} | reviews the change against the spec and the rules; read-only |
| checker | {{CHECKER_MODEL}} | runs the standard checks and looks at the change; doesn't edit source |
| researcher | {{RESEARCHER_MODEL}} | answers a question before a spec is written; read-only |
| documenter | {{DOCUMENTER_MODEL}} | makes the docs, the project file, the decisions and the changelog tell the truth after review |

The coordinator isn't a role: it is the user's session, and its procedure is in `coordinator.md`.

A role's **Model** is a name from "Models", `session` (whatever the coordinator's own session runs on) or `pick` (chosen per dispatch by "Picking a model").

## Models

The models this team uses, from the cheapest to the most capable. **Model** is the id as whatever runs it expects it; **Runs with** is `subagent` or a name from "Runners".

| Name | Model | Runs with |
|---|---|---|
{{MODEL_ROWS}}

## Picking a model

For a role set to `pick`, the coordinator chooses when it writes the spec (or starts a fast change) and puts the choice, with the reason, on the spec's Model line. The first rule that fits wins:

1. **{{FIRST_MODEL}}** for well-defined, mechanical work: a clear spec, few files, obvious checks.
2. **{{LAST_MODEL}}** for anything needing judgment: design, tricky logic, changes across many files.

**Escalation:** a builder that fails review twice is dispatched again on the next, more capable model in the "Models" table (the next row down); past the last row, the coordinator brings it to the user.

## Runners

How a model is started. `subagent` needs no entry: it is the harness's own way to start a fresh agent (a subagent or task tool), with the model set for that dispatch where the harness allows it. A model the harness's subagents can't run, such as another provider's, needs a command here, one line each:

```
- **<name>:** `<command, using {model}, {worktree} and {brief}>`
```

The coordinator runs it from the session's folder with `{model}`, `{worktree}` and `{brief}` (the path of a file holding the brief) filled in, and what it prints is the role's report.

- None.

## Dispatching

Every role starts fresh, with a context of its own, never as the coordinator playing it: an independent review is the point. The brief names the role and its file in `{{WF}}team/`, the worktree by its absolute path (so a command that takes it works from wherever the agent runs it), the spec's path or the fast-lane request, and anything the role's file asks to be given. Where the harness has named-agent files for these roles, dispatch through them; they point here, and the role's file stays the one source of its instructions.

If the harness can't run a role on the model this file names, the coordinator says so in its report instead of quietly running another.

## Every role

What all five share; each role's file adds its own, and says so where it differs.

- **Read first:** the spec (or the fast-lane brief, or for a researcher the question), `AGENTS.md`, then `{{PROJECT_FILE}}`{{#umbrella}} for the spec's project{{/umbrella}}. Their rules all bind you, as "How the rules hold" in `AGENTS.md` says.
{{#umbrella}}
- **Where you are:** the session started in the umbrella, the folder holding `AGENTS.md`; each project is a subfolder with its own git repo, and paths are relative to the umbrella. Work only in the worktree you are given (`.worktrees/<project>/…`), never in the project's own folder: where the spec says `<project>/path`, that path inside the worktree.
{{/umbrella}}
{{#single}}
- **Where you are:** everything you read and change is inside the worktree you are given (a folder under `.worktrees/`), and paths are relative to it. Never touch the main checkout or another worktree. The commands in your role's file work from the worktree or from the repo's root, given the worktree's absolute path where they take `<worktree>`.
{{/single}}
- **A spec's Summary is for the user.** Requirements and Acceptance are what you build and judge against. If the Summary says something they don't, report it; don't act on it.
- **A fresh worktree** needs the project file's worktree setup before any check can run.
- **No git state changes:** no commit, push, stash, checkout, reset or anything else that changes git state. The coordinator commits.
- **No deploys,** and no adding secrets.
- **Questions go in your report.** Only the coordinator talks to the user. If the spec is ambiguous or wrong in a way that changes the result, stop and report the question instead of guessing.
- **Scratch files** (captures, logs, unpacked packages) go in a temporary folder outside every repo (`mktemp -d`).
{{#umbrella}}
- **What repos may say:** a project repo mentions the specs, the team or this folder only as far as `AGENTS.md` allows.
{{/umbrella}}
