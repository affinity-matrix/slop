# Single mode: the workflow inside one repo

## Layout

```
<repo>/
  AGENTS.md                      the rules, how they hold, how work flows in brief
  workflow/
    PROJECT.md                   how the project works now
    CHANGELOG.md                 index of changes (not the release notes)
    decisions/                   README.md (format + index), NNNN-slug.md
    specs/                       TEMPLATE.md, BACKLOG.md, drafts, done/
    team/                        README.md (models, dispatch), one file per role,
                                 coordinator.md, fast-lane.md
    tools/                       slop_check.py, slop.json (what the scaffold wrote),
                                 slop_guard.py (the edit hook, with --harness claude-code)
    .gitattributes               the changelog and the decisions index merge by union
  .worktrees/                    one worktree per spec or fast change (git-ignored)
  (the harness's own files)      a pointer to AGENTS.md, named agents: skill step 4
```

## How the branches work

The workflow's files live in the same repo as the code and travel with it. A spec is drafted in the main checkout, uncommitted; once approved it moves into its own worktree on a `spec/NNNN-slug` branch and is committed there first, so the build is judged against the approved version. The build is committed on that branch once it passes review; the project file's rewrite, any decision record, the changelog line and the closed spec follow in a second commit. One merge, when the user asks, brings all of it to the project's branch together, so `workflow/PROJECT.md` becomes true of that branch at the moment the code does.

The coordinator never commits to the project's branch directly, which also fits repos with branch protection or pull requests. Because two open branches can't see each other's files, spec and decision numbers come from one sequence across the main checkout, every worktree and every unmerged `spec/` or `meta/` branch git knows about. The checker's `--next` prints the next free ones, and the structure check reports a number used twice. Two clones that haven't pushed can still pick the same number; the check catches it when the second branch arrives, and the later spec is renumbered before it merges.

Every spec's branch adds a line to `workflow/CHANGELOG.md`, and many add one to the decisions index, so `workflow/.gitattributes` merges both by union: two branches' lines both survive a local merge or rebase. A hosting service's merge button may not honor that, so a pull-request branch is rebased locally before it is pushed.

The trade-off against an umbrella: outside contributors see the specs and decision records. If the repo must stay free of them, use an umbrella with one project.

## What else to gather

- **Merging:** how a finished branch lands. Rebase and fast-forward locally (the default), or push the branch and open a pull request. It goes in `workflow/PROJECT.md` under "Repo".
- **A monorepo's packages:** there is still one project file, so write it per package where the packages differ:
  - **Commands and standard checks:** the task runner's command for one package (its filter flag) beside the whole-repo one, and which of them a spec's acceptance includes.
  - **Design rules and "Checking changes":** a subsection per package that has its own.
  - **`never_fast` paths:** the root lockfile and the workspace and task-runner config, then each package's risky paths.
  - **The root lockfile:** two specs that each add a dependency both change it, so they run in sequence; say so under "Commands".

## Files that already exist

The scaffold lists these as `EXISTS` and leaves them alone:

- **`AGENTS.md`:** keep the user's file. To see what the template would have written, scaffold into an empty temporary folder. Add the template's sections to their file, and ask where their current content belongs: rules go under "Rules", and descriptions of the stack, commands and tests move to `workflow/PROJECT.md`. End the file with the template's version line.
- **Another harness's instructions file** (`CLAUDE.md`, say) with no `AGENTS.md` beside it: the scaffold writes a fresh `AGENTS.md`. Sort the old file's content the same way, into "Rules" or `workflow/PROJECT.md`, keep what is about the harness itself, and add the pointer to `AGENTS.md` at its top (skill step 4).
- **A root `CHANGELOG.md`** is the project's release notes and is never touched. This workflow's index is `workflow/CHANGELOG.md`.
- **Existing named agents with the roles' names, or a `workflow/` folder:** ask before replacing or merging anything.

The scaffold adds a `.worktrees/` line to `.gitignore`, creating the file if there is none. Tools that don't read `.gitignore` still see `.worktrees/`; the skill's step 5 ("Main checkout") covers them.

## Committing the setup

Stop after the checker passes. The scaffold sits uncommitted, and the user decides whether it is committed on the current branch or on a new one for a pull request. Commit only when and where they say.

Tell them what that choice means: a spec's worktree starts from the main checkout's current commit, and its agents read `AGENTS.md`, `workflow/` and the harness's own files from the worktree. Until the setup is committed on the branch specs start from, a worktree has none of them, and the documenter has no project file to rewrite. If the setup goes through a pull request, the first spec waits for that merge. From then on, changes to the workflow itself go through a `meta/<slug>` branch, as "Changes to the workflow" in `workflow/team/coordinator.md` says. Until then there is no branch to cut one from, so everything the setup writes (enforcement and permissions included) is part of that first commit.
