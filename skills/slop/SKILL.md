---
name: slop
description: Set up a spec-driven workflow for coding agents, in any harness, where the user plans with a coordinating agent, and a team builds and reviews each approved spec in its own git worktree. Works in one git repo (monorepos included) or as an umbrella over several repos that share rules. Use to set up, check, upgrade, migrate or remove it, or to change which models its roles run on; also for "spec-driven development", "an agent team for this repo" and "shared rules across my repos". Not for day-to-day work in a folder already set up.
compatibility: Needs git, python3 3.8 or later in every repo it sets up, and a way to start a fresh agent (a subagent or task tool, or an agent CLI the session can run).
---

# SLOP: Spec, Ledger, Oversight, Proof

A way of working where the user plans with a coordinating agent and a small team of agents does the work: every change has a written spec, is built in its own git worktree, is reviewed and checked, and leaves a record of what was decided and why.

It assumes no particular harness or model: the rules live in `AGENTS.md`, the roles are plain markdown, and one team file says which model runs each role and how. Where this skill says "the harness", apply it to the one you are running in.

## What it needs from the harness

- **A way to start a fresh agent** with a context of its own and a brief: a subagent or task tool, or an agent CLI the session can run. The coordinator never plays a role itself; the independent review is the point. If the harness has neither, this workflow can't run there: say so and stop.
- **A shell** with `git`, and `python3` 3.8 or later in every repo it sets up (the checker; no packages).
- **Helpful, each with a fallback written into the files:** choosing the model per dispatch, resuming an agent, a multiple-choice question tool, named-agent files.

## First, pick the mode

| Mode | The target is | The workflow's files live | Read |
|---|---|---|---|
| `single` | one git repo | inside that repo, under `workflow/`, and travel on each spec's branch | `modes/single.md` |
| `umbrella` | a folder of separate git repos that share rules | in the folder itself, under `workflow/` beside the projects; the folder is a repo of its own and ignores the project repos | `modes/umbrella.md` |

- **A workflow already exists:** the last line of its `AGENTS.md` names the mode, and `scripts/slop_check.py <folder>` prints it.
- **New, and the target has a `.git` of its own:** `single`.
- **A code monorepo** (pnpm workspaces, Turborepo, Nx): `single`, never `umbrella`. Its packages share one git repo, and an umbrella's projects are each a repo of their own.
- **New, and the target is a folder that holds git repos, or will:** `umbrella`.
- **One repo that must stay free of workflow files:** `umbrella` with one project.
- **Not obvious:** ask, in the first round of questions.

Then read that mode's file, and only that one. Everything below applies to both.

## What both modes share

Two sentences the whole setup exists to keep true: **the rules bind every change, and nothing loosens one without a decision record the user approved.** And: **nothing reaches a project's branch except by a merge the user asked for.**

Each file has one job. When two overlap they drift, so keep them apart:

| File | Its one job |
|---|---|
| `AGENTS.md` | The rules, how they hold, and a summary of how work flows. Every agent reads it, so it holds only what every agent needs |
| the project file | How a project works **now**, in the present tense: stack, commands, worktree setup, standard checks, tests, design rules, how to check changes, exceptions, never-fast paths, deploy |
| `workflow/team/README.md` | Which model runs each role, the rules for picking one, how roles are started, what every role shares. The only file that names a model |
| `workflow/team/<role>.md` | One role's instructions: builder, reviewer, checker, researcher, documenter |
| `workflow/team/coordinator.md` | The coordinator's procedure: the steps in full, how to ask the user, closing a spec |
| `workflow/team/fast-lane.md` | What qualifies for the fast lane, its limits (a JSON block the checker reads) and how it runs |
| a spec | A work order. Fixed while it's built and reviewed; frozen in `workflow/specs/done/` afterwards |
| a decision record | Why. One per decision someone might otherwise undo. The log starts empty |
| the changelog | A one-line index pointing to specs and decisions |
| `workflow/specs/BACKLOG.md` | Findings out of scope for the spec that found them |
| `workflow/tools/slop_check.py` | The checker script: structure, numbering, the team's models, the fast lane's limits, the files a build changed, the files a documenter changed |
| `workflow/tools/slop_guard.py` | The edit hook for Claude Code (written with `--harness claude-code`): refuses an edit to project files outside a worktree, once the user has it registered (step 6) |
| `workflow/tools/slop.json` | What the scaffold wrote and with which options, so an upgrade can tell a file nobody touched from one the user edited |

The workflow, in one line: plan, interview, spec, approval, build in a worktree, reviewer and checker on every build, the build committed once it passes, documenter, the docs committed on the spec's branch, merge when the user asks. The generated `workflow/team/coordinator.md` has it in full and `workflow/team/fast-lane.md` has the fast lane for small changes; with `AGENTS.md`, they are the authority once the setup exists.

## Setting up

### 1. Gather what you need

Infer what you can from the request and the files on disk, then ask only about what's left, in rounds of multiple-choice questions, the likeliest answers first (the full rules are under "Asking the user" in `templates/team/coordinator.md`). In both modes you need:

- **The target folder** and a short name (the `AGENTS.md` title).
- **The rules:** what a reviewer should block in any change (security, licensing, accessibility, a style rule, a dependency policy). "None yet" is fine.
- **Coverage thresholds:** default 90% lines, functions and statements, 85% branches. If the project has no coverage tooling yet, offer `none`, which leaves setting them to a later change.
- **Models:** which ones the team may use, cheapest first, each by a short name and its id; by default your harness's fast model and its most capable one. Another provider's model is fine: step 4 gives it a runner. Then which runs each role (by default the builder is picked per spec, the reviewer runs on the most capable, the checker on the cheapest, the researcher and documenter on the session's model), and any rules of the user's own for picking ("anything touching `auth/` gets the strongest", say).
- **Fast lane:** whether to have one, its size limit (default 40 changed lines in at most 3 files) and the paths that must never use it (step 5). Explain it before you ask, in the user's terms: "Normally every change gets a written spec you approve first. The fast lane lets you skip the spec for a small change you ask for yourself, like fixing a typo or a label. It still gets a builder, a reviewer and a checker; only the spec and the documenter are skipped. The checker measures the finished change, and anything over the limit, or touching a path you've marked as never fast, goes back to needing a spec."

The mode file lists what else that mode needs.

How to ask:

- **Small rounds,** two or three related questions at a time. Put the answer a user is most likely to want to type themselves (the models) in a round of its own, with free text as an obvious option: the choices you can list are the harness's own models, and the user may want a different mix.
- **A round that comes back partly answered, or with "clarify",** is not a reason to ask the same questions again. Keep what they answered, ask what they want to clarify, and take the defaults for what's left, listing them in the hand-over.
- **Things you can infer are not questions,** and neither are things that cost nothing to change later.

If the user says to take the defaults, or the session can't ask (a one-shot or headless run), use the defaults above, infer the rest from the files on disk, and list every default you took in the hand-over.

### 2. Scaffold with the script

Don't retype the templates. The session's shell may not start in the target folder, and some harnesses reset it between calls, so from here on start each shell command with `cd <target> &&` or use absolute paths throughout. Run the scaffold script by its full path in this skill's folder:

```bash
python3 <skill folder>/scripts/scaffold.py single   <repo root>       --name "<Name>" --model <name>=<id>… [--role <role>=<model>]… [--rule "…"]…
python3 <skill folder>/scripts/scaffold.py umbrella <umbrella folder> --name "<Name>" --model <name>=<id>… --project <folder>:"<Display>"… [--rule "…"]…
```

- `--model`: once per model, cheapest first. Without it, `fast` and `strong` get TODO ids.
- `--role`: sets a role to a model's name, `session` or `pick`.
- `--harness claude-code`: also writes `CLAUDE.md`, the named agents (step 4) and the edit hook's script (step 6), so you don't write them by hand. In an umbrella it allow-lists them in the `.gitignore` it writes.
- Others: `--thresholds` (or `none`), `--fast-lines`, `--fast-files`.

The script renders every template for the mode, copies the checker in, and prints what it wrote. Beyond that:

- It writes nothing harness-specific, unless you pass `--harness`.
- It writes only files that don't exist yet. An existing one, the checker included, is listed as `EXISTS`, and the mode file says how to merge each kind.
- Its one edit to an existing file is adding `.worktrees/` to a single repo's `.gitignore`.
- It commits nothing and initializes no repo. Single mode needs the root of a git repo, so run `git init` first in a new folder.
- It refuses a project folder named like one of the workflow's own (`team`, `specs`, `meta` and so on).
- It records what it wrote, and the options you gave, in `workflow/tools/slop.json`, which a later upgrade reads. A later run in the same folder (to add the harness's files, or another project) takes every option you don't give from that record, and says which, so pass only what is new.
- It refuses a name, rule, model id or display name that would break the file it goes into (a `|`, a line break, `{{`).

### 3. Do the mode's own steps

Bringing projects into an umbrella, or fitting the workflow around a repo's existing instructions file: see the mode file.

### 4. Connect the harness

Fit the setup to the harness you are running in, without changing what the templates say:

- **Claude Code:** the scaffold's `--harness claude-code` has already written `CLAUDE.md` and the named agents below; check them rather than writing your own, and add the pointer by hand if a `CLAUDE.md` already existed. Named agents load when a session starts, so the user restarts Claude Code before they can be dispatched by name: say so in the hand-over, and don't try to dispatch one in this session.
- **Instructions file.** If the harness doesn't load `AGENTS.md` itself, add the file it does load, pointing to it (Claude Code: a `CLAUDE.md` holding `@AGENTS.md`; without import syntax, a line saying to read `AGENTS.md` first). If that file exists, add the pointer at its top and keep the rest; the mode file says where its content belongs.
- **Named agents,** if the harness defines agents in files (such as Claude Code's `.claude/agents/`), and the scaffold can't write them: one per role, in its format, with the role's name, the first paragraph of `workflow/team/<role>.md` as the description, the edit tools taken away from the reviewer, checker and researcher where tools can be restricted (deny those tools rather than listing the allowed ones, or the researcher loses web search and the checker its browser), and a body that only says to read and follow "Every role" in `workflow/team/README.md` and the role's file. Never copy a role's text in: two copies drift. Leave the model out where a dispatch can set it; otherwise pin the team file's model and tell the user to change both together.
- **Models.**
  - Put each model's id in "Models" as whatever starts it expects it (a subagent tool may take a short alias where a CLI takes the full id), and confirm each works with a trivial dispatch where you can.
  - For a model the harness can't start, write a runner under "Runners" for that model's agent CLI and name it in the model's "Runs with". Check the CLI's flags with its own `--help`, and run it once on a trivial brief.
  - Give the reviewer, checker and researcher a read-only or sandboxed mode where the CLI has one (a second runner if need be).
  - If the harness has no subagent tool, every model needs a runner, the session's own included: the scaffold writes `subagent` for each, so change them all, and set any role on `session` to that model's name.
  - If the harness can't choose a model per dispatch at all, say so in the hand-over.
- **Umbrella mode:** allow-list in `.gitignore` whatever this step put at the umbrella's root, and keep the harness's machine-local settings out. The scaffold's `--harness claude-code` has done this in the `.gitignore` it wrote; one that already existed needs the lines added by hand.

### 5. Write each project file

This step needs judgment, and it is what makes the setup useful. Read the project (its manifest, scripts, CI config, test config, README) and fill in its project file.

Edit the generated file in place: replace each `…` and keep every heading, bold label and JSON block exactly as the template has it (`**Standard checks**`, `## Commands`, the `never_fast` block). The checker finds sections by them, and a file written from scratch loses them. An empty project has little to put in most sections; write "None yet: <what the first spec adds>" after the label, and leave a placeholder alone only where the section can't be written yet. "Exceptions to the rules" is the one section that takes a plain "None": the checker reads anything else there as an exception.

- **Commands:** the real ones, from the scripts, as a table.
- **Worktree setup:** what a fresh worktree needs before the checks can run: installing dependencies from the lockfile, generated files, env files to copy. Don't skip the install because things seem to work without it: Node, for one, resolves packages by walking up the folder tree, so a worktree inside the repo can silently use the main checkout's `node_modules`.
- **Main checkout (single mode):** every open worktree is a full copy of the repo under `.worktrees/`. Find out which of the project's tools would pick those copies up when run from the main checkout (a `tsconfig.json` with no `include`, a Jest or Vitest config with no `roots`, pytest discovery, a linter that ignores `.gitignore`), and either add `.worktrees` to their excludes, with the user's approval, or write the caveat down.
- **Standard checks:** the ordered list every spec's acceptance copies: typecheck or lint, tests with thresholds, build, integration or browser tests. Only what exists today.
- **Tests:** where each kind lives and the traps (environment flags, fixtures, things that are slow).
- **Design rules:** the project's own. If you find yourself copying a rule from `AGENTS.md`, leave it out.
- **Checking changes:** for visible output, the tools, sizes, ports and what to look for. For a library or service with none, write "None: no visible output", and the checker just runs the standard checks. Where the build reads the docs themselves (a docs site, a content folder that becomes pages), list those paths in the `built_docs` block, so a documenter's edit to one is checked like an edit to source.
- **Exceptions:** "None" until a decision record says otherwise. If the project already breaks a rule on purpose (lower coverage on generated code, say), write the record now (it becomes 0001) and list it as a bullet that links the record; the checker fails one that names none. Don't quietly weaken the rule to fit.
- **Fast lane:** the never-fast paths, as globs in the `never_fast` list (a folder ends in `/`): dependency manifests and lockfiles, CI and hook config, test and coverage config, and whatever is risky in this project (auth, migrations, payments, deploy). A project with no code yet has no paths to name, but it will: propose the ones its stack implies (a webhook handler, the storage layer, deploy config) and ask the user to confirm them, once the fast lane has been explained as step 1 says. Leave it unfilled only if the user wants the fast lane off, and say that this is what it means.
- **Deploy:** where it stands. Agents never deploy or add secrets without asking.

Write in the present tense. The file describes how things are, so a cold agent can learn the project without opening a spec.

### 6. Fill in the rules

If the user gave rules after the scaffold, replace the `TODO(slop)` bullet under "Rules" in `AGENTS.md`. Keep each rule short and checkable, and add its reason if it would look arbitrary without one. A rule a machine can check belongs in a hook or a CI step as well (see "Offer enforcement" below). The user's own rules for picking models go under "Picking a model" in `workflow/team/README.md`, as numbered rules ahead of the defaults, each naming a model from "Models".

Offer enforcement, once, and default to no: the loop's two core rules (nothing loosens a rule without a decision record; nothing reaches a project's branch except by a merge the user asked for) otherwise hold only because the coordinator obeys them. Show what each option would add and write it only if the user says yes:

- **CI:** a job in the project's own CI that runs the checker the scaffold copied in (the command it printed: the structure check) on every push and pull request, so a hand-edited rule, a duplicate spec number or a stray file fails where nobody has to remember to look. `--fast`, `--owned` and `--docs` need a worktree, so they stay with the coordinator.
- **Claude Code hook** (only there): a `PreToolUse` hook that refuses an edit to a file only a worktree should change: in single mode anything in the repo outside `.worktrees/` and `workflow/`, in umbrella mode anything inside a project's own folder (its worktrees are under the umbrella's `.worktrees/<project>/`). It stops the session editing project code in place; it doesn't see what a shell command writes. Don't write the hook yourself: the scaffold's `--harness claude-code` put the script at `workflow/tools/slop_guard.py`, and it does nothing until this entry is in the setup's `.claude/settings.json`, merged into whatever is there:

  ```json
  {
    "hooks": {
      "PreToolUse": [
        {
          "matcher": "Edit|Write|NotebookEdit",
          "hooks": [{ "type": "command", "command": "python3 \"$CLAUDE_PROJECT_DIR/workflow/tools/slop_guard.py\"" }]
        }
      ]
    }
  }
  ```

  In single mode the hook also refuses `.claude/settings.json` itself and everything else at the repo's root, so register it last, after step 7, and tell the user that from then on those files change through a `meta/` branch or by their own hand.

During this first setup both are simply part of what the setup writes. Added to a setup that is already committed, either is a change to the workflow, so in single mode it goes through a `meta/<slug>` branch ("Changes to the workflow" in the generated `workflow/team/coordinator.md`).

### 7. Offer a permissions allowlist

The agents run git and the project's checks through the shell, in worktrees, so an unprepared setup means a stream of permission prompts in harnesses that ask. If yours does, offer to allow, in the harness's project-level settings: `git worktree` and the other git commands the workflow runs, the checker, any runner commands, and the project's worktree setup and standard checks. Show the list and add only what the user approves; never anything that deploys, pushes or deletes. In umbrella mode the settings file sits at the umbrella's root, so allow-list it in `.gitignore` as step 4 says. If the user took the edit hook in step 6, register it now, once this file is written.

### 8. Check

Run the checker the scaffold copied in, from the target folder (the scaffold prints the command). Fix every ERROR. WARN lines are judgment calls; an unfilled section is fine if the user will fill it later, but say so.

Then try the dispatch path once, and finish it before you hand over: start a researcher the way `workflow/team/README.md` says (through its runner where there is one; for a general-purpose agent, point it at the researcher's role file, since a named agent can't be dispatched until the session restarts) and ask which files it read and which rules bind it. If it can't name `AGENTS.md`, its role file and the user's rules, fix the pointer or the runner before handing over. Say what the test did and didn't cover: a role file read by a stand-in agent doesn't show that the named agent works.

### 9. Commit, the way the mode file says

The two modes differ here on purpose. Read the mode file before any `git commit`.

### 10. Hand over

The user has just watched a long setup, and most of what you did is new to them. Make the hand-over something they can act on, in this order and in plain words, not file names:

1. **What now exists,** in two or three sentences: the rules, the team, and the loop (plan with you, a written spec they approve, a builder in its own worktree, a reviewer and a checker, a merge only when they ask). Where to start sessions, and that a restart is needed first if you wrote named agents.
2. **Who runs what:** the models and which role each runs, and that `workflow/team/README.md` is where to change it.
3. **The fast lane,** in the words from step 1, and whether it is on and for which paths. If it is off, say what that costs them: even a typo fix needs a spec.
4. **What they decide next,** at most three things and each as a question, in the order they will hit them: in single mode, committing the setup on the branch specs start from (the mode file says why it must come before the first spec); anything unfilled that blocks the first spec (the stack, say); then the permissions allowlist if you didn't offer it.
5. **Defaults you took without asking,** one line each (including that CI and hook enforcement are off).

Leave out what is only a tidy-up, and anything you have already finished or checked. Don't report a check as pending: finish it first (step 8). Warnings that don't block anything go in one line ("N checker warnings, all about sections that fill in with the first spec").

## Changing the team's models

Edit `workflow/team/README.md`: a model under "Models" (with a runner if the harness can't start it), a role's model under "Roles", or a rule under "Picking a model"; then any model step 4 pinned in named-agent files. The checker reports a role on an undefined model and a model on an undefined runner. In single mode this goes through a `meta/<slug>` branch, the way "Changes to the workflow" in `workflow/team/coordinator.md` gives it.

## Checking, upgrading or adopting

To check a setup, run this skill's `scripts/slop_check.py <folder>` (add `--mode` if it can't tell), not the folder's own copy, which may be older. Report its ERROR and WARN lines with your read of each, and change nothing unless the user asks.

The generated `AGENTS.md` ends with `<!-- slop template vN (mode) -->`, and this skill's checker warns when N is older than its own. For a folder with an older line, or with a similar workflow that wasn't built from these templates:

1. Run this skill's checker, as above. Its ERROR and WARN lines are the to-do list.
2. Run `scripts/scaffold.py upgrade <folder> --renders <a temporary folder>`. It reads the setup's `workflow/tools/slop.json`, renders today's templates with the options the setup was made with, and sorts every file: `current`; `replace` (nobody edited it, and its template has changed); `missing`; `edited` (the user's, and its template hasn't changed); or `merge` (the user's, and its template has changed), with today's version of each `merge` file written to the temporary folder to compare against. A setup with no `workflow/tools/slop.json` was built by hand or before the scaffold kept one: scaffold into an empty temporary folder with options that fit it, and compare by hand.
3. Show the user what would change before touching anything. In single mode an upgrade is a change to the workflow, so it is made in a `meta/<slug>` worktree like any other: point `upgrade` at that worktree.
4. Run `upgrade` again with `--apply`: it replaces the `replace` files and writes the `missing` ones, and never touches a file the user edited. A checker that shows as `merge` was edited by hand: copy this skill's `scripts/slop_check.py` over it unless the user wants their change kept.
5. Merge the `merge` files by editing them in place, section by section. Never overwrite one wholesale: their rules, project files and records are theirs. If their rules live in one harness's file (a `CLAUDE.md`, say), propose moving it to `AGENTS.md` with `git mv`, so their text and its history carry over, and leaving a pointer behind as step 4 of the setup describes. A change to how they work gets a decision record, numbered after their highest.
6. Update the version line last, and run the checker again.

## Changing modes

A single repo that gains siblings sharing its rules moves to an umbrella; an umbrella left with one project can fold into it. See `modes/migrate.md`. Do it with the user, step by step.

## Removing it

Do it with the user, as a commit they ask for, once `git worktree list` shows no open worktrees and every open spec is merged or dropped.

- **single:** delete `workflow/` (the checker and `workflow/tools/slop.json` go with it), the `.worktrees/` line in `.gitignore`, what step 4 and step 7 added (pointer lines, named-agent files, permission entries), what step 6 added (the CI job that runs the checker, and the edit hook's entry in `.claude/settings.json`: left in, the job fails on every push and the hook refuses every edit in the repo), and the workflow's sections of `AGENTS.md` (keep whatever the user wrote themselves). The repo's history keeps the record.
- **umbrella:** the project repos hold none of the workflow, so nothing changes in them. Move the project folders out if the user wants, and archive the umbrella repo rather than deleting it: its history is the record. If the user goes on starting sessions in that folder, take the edit hook's entry out of its `.claude/settings.json` first, or it keeps refusing edits to the projects.
