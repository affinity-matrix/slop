# {{NAME}}

{{#umbrella}}
Shared rules for every project under this folder, and how work flows. Every agent reads this file; each project adds its own rules in `workflow/projects/<project>.md`.
{{/umbrella}}
{{#single}}
The rules for this repo, and how work flows. Every agent reads this file, then `workflow/PROJECT.md`.
{{/single}}

**The coordinator** is the agent in the user's session, whatever harness and model it runs on. **The team** is the agents it starts for the work; `{{WF}}team/README.md` says which model runs each one and how.

**If you are the coordinator,** read `{{WF}}team/coordinator.md` before you plan, dispatch or commit anything, and again whenever a session starts or resumes or your context has been summarized: it is your procedure, and this file only summarizes it. Everyone else can skip it.

## Layout

{{#umbrella}}
This folder is a git repo of its own, holding everything that isn't itself a project:

- `AGENTS.md`: this file. A harness that reads another file name gets a pointer to this one.
- `workflow/`: everything else the workflow keeps, so the projects are the only other folders here:
  - `projects/<project>.md`: how one project works now. A new one starts from `projects/TEMPLATE.md`.
  - `decisions/`: decision records, for every project and for this folder itself.
  - `specs/`: specs, numbered across all projects (open ones at the top, merged ones in `done/`), and `BACKLOG.md` for findings out of scope for the spec that found them.
  - `CHANGELOG.md`: a one-line index of every change.
  - `team/`: the team. `README.md` says who runs on which model and how each is started, and is the only place a model is named. One file per role (builder, reviewer, checker, researcher, documenter), plus `coordinator.md` (the coordinator's procedure) and `fast-lane.md`.
  - `tools/`: helper scripts. `tools/slop_check.py` checks this folder, the fast lane's limits and which files a build or a documenter changed; any other script belongs to a project, whose file says how to use it.
- `.worktrees/<project>/`: one git worktree per spec or fast change being built, outside every project folder.

**Projects** are subfolders, each its own git repo, which this repo ignores:

| Folder | Project | Context |
|---|---|---|
{{PROJECT_ROWS}}

`.gitignore` allow-lists the files above, so a project folder is ignored without being listed, and a new kind of file at this folder's root (a harness's own folder, say) has to be added to it. The rules are shared and the code isn't: each project keeps its own history, remote and audience.

**Sessions** start from this folder, not a project folder: the harness loads this file from the folder a session starts in, and every path here is relative to it.
{{/umbrella}}
{{#single}}
- `AGENTS.md`: this file. A harness that reads another file name gets a pointer to this one.
- `workflow/PROJECT.md`: how the project works now.
- `workflow/decisions/`: decision records.
- `workflow/specs/`: specs (drafts, then `done/` once finished), and `BACKLOG.md` for findings out of scope for the spec that found them.
- `workflow/CHANGELOG.md`: a one-line index of every change made through this workflow, not the release notes.
- `workflow/team/`: the team. `README.md` says who runs on which model and how each is started, and is the only place a model is named. One file per role (builder, reviewer, checker, researcher, documenter), plus `coordinator.md` (the coordinator's procedure) and `fast-lane.md`.
- `workflow/tools/slop_check.py`: checks this structure, the fast lane's limits and which files a build or a documenter changed.
- `.worktrees/`: one git worktree per spec or fast change being built. Git ignores it.

**Sessions** start from the repo root.
{{/single}}

## Rules

{{RULES}}

## How the rules hold

Every agent reads the same files in the same order: its spec, this file, then `{{PROJECT_FILE}}`{{#umbrella}} for the project its spec names{{/umbrella}}.
- **This file binds every {{#umbrella}}project{{/umbrella}}{{#single}}change{{/single}}**, whatever a spec says and whether or not the project file repeats a rule.
- **The project file adds and tightens, never loosens.** It adds the project's own design rules{{#umbrella}}, may set stricter values{{/umbrella}} and records its tooling, commands, checks and deploy. It doesn't restate this file's rules.
- **Loosening needs a decision record**{{#umbrella}} scoped to the project{{/umbrella}}, approved by the user and listed in the project file under "Exceptions to the rules". Anything not listed there is not an exception. A spec can't loosen anything: it can only name the record, which is written before the build. (Every loosening looks justified to whoever needs it; this keeps each one deliberate, and all of them in one list.)
- **Conflicts:** if two rules seem to disagree, the stricter reading holds until the user decides. Say so in the report; don't pick one quietly.
- **Shared files name no tooling.** The spec template and the team's files point to the project file's "Standard checks" and "Checking changes"{{#umbrella}}, never to one project's commands, ports or sizes, which the next project would trip on{{/umbrella}}.

## How we work

The user plans with the coordinator; the team does the work, so every change has a written spec and an independent review. The coordinator reads, plans, reviews and does the git work, but doesn't edit project code or content itself.

**Nothing reaches a project's branch except by a merge the user asked for.** Pushing waits for the user too.

1. **Plan** with the user, in small, self-contained, testable chunks. A **researcher** answers what the code or the web can; the coordinator asks the user the rest.
2. **Spec** each chunk from `{{WF}}specs/TEMPLATE.md`. Nothing is built until the user approves it.
3. **Build:** one **builder** per spec, in its own worktree, changing only the files the spec owns.
4. **Verify:** `{{CHECK}} --owned` confirms that, then a **reviewer** and a **checker** run in parallel. Findings go back to the builder. The coordinator commits the build once it passes, with the verdicts on the spec's Verified line.
5. **Document:** a **documenter** makes the docs, the project file, the decision records and the changelog true. `{{CHECK}} --docs` lists what it changed, and a change outside the docs sends the build through its checks again.
6. **Commit, close, merge:** the coordinator commits the docs on the spec's branch and closes the spec, and merges when the user asks.

The procedure in full, with its commands, is in `{{WF}}team/coordinator.md`.

**Fast lane:** a small change the user asks for can skip the spec and the documenter, never the builder, the reviewer or the checker. What qualifies, the limits and how it runs are in `{{WF}}team/fast-lane.md`.

### Tests

Every feature ships with tests, and all tests passing is part of every spec's acceptance.
- **Where it's defined:** `{{PROJECT_FILE}}` gives the test tooling and commands, and lists the **standard checks**: the commands every spec's acceptance includes.
{{THRESHOLDS_LINE}}
- **Where tests run:** builders and the checker run them, and CI runs them before deploy. Pre-commit hooks stay fast.
- **No loosening:** never lower a threshold or add coverage excludes or ignores without a decision record.

### Docs and history

Docs are written mainly for future agents: they explain why, so nobody has to dig through chat transcripts. Each kind has one job, because overlapping ones drift:
{{#umbrella}}
- **In project repos:** comments explain non-obvious choices, and the README stays accurate. Nothing in a repo mentions the specs, the team, this folder or the decision records, so the repos read cleanly to anyone outside this workflow and the rules here can be candid.
{{/umbrella}}
{{#single}}
- **In the code:** comments explain non-obvious choices, and the README stays accurate. A comment may point to a decision record, never to a spec.
{{/single}}
- **`{{PROJECT_FILE}}`:** how the project works now, in the present tense, so a cold agent can learn it without opening a spec. A change rewrites the section it affects; nothing says "since NNNN" or tells what used to be. Its history is `git log -p` on the file, and the reasons are in the decision records it links to.
- **`{{WF}}decisions/NNNN-slug.md`:** each decision a future agent might otherwise undo{{#umbrella}}, numbered across everything, with a **Scope**: a project folder name or `cross-project`{{/umbrella}}. The format is in `{{WF}}decisions/README.md`.
- **Specs:** work orders. Once approved, everything under the header stays fixed, so a build can be judged against it; the coordinator keeps the Status, Branch and Verified lines current. A done spec is a frozen record: never read one to learn how things work now.

<!-- slop template v{{VERSION}} ({{MODE}}) -->
