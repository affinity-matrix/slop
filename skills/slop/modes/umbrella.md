# Umbrella mode: shared rules over several repos

An umbrella folder that is its own git repo, holding the rules and the record. Each project is a subfolder with its own git repo, which the umbrella ignores. The rules are shared and the code isn't: every project keeps its own history, remote and audience, and still answers to the same rules.

## Layout

```
<umbrella>/                      a git repo of its own
  AGENTS.md                      rules for every project, how they layer, how work flows in brief
  workflow/                      everything else the workflow keeps, out of the projects' way
    projects/
      TEMPLATE.md
      <project>.md               how one project works now
    CHANGELOG.md                 index of changes
    decisions/                   README.md (format + index), NNNN-slug.md
    specs/                       TEMPLATE.md, BACKLOG.md, open specs, done/
    team/                        README.md (models, dispatch), one file per role,
                                 coordinator.md, fast-lane.md
    tools/                       slop_check.py, slop.json (what the scaffold wrote),
                                 slop_guard.py (the edit hook, with --harness claude-code)
  (the harness's own files)      a pointer to AGENTS.md, named agents: skill step 4
  .worktrees/<project>/          one worktree per spec or fast change
  .gitignore                     allow-list: tracks only the files above
  <project>/                     each its own git repo, ignored by the umbrella

`AGENTS.md` stays at the root because harnesses load it from the folder a session starts in. Everything else lives under `workflow/`, so at a glance the only other folders are projects.
```

## How the rules layer

Every agent reads its spec, then `AGENTS.md`, then the project file its spec names. That reading order is the whole inheritance mechanism: no imports, no config merging. A project file adds and tightens; loosening takes a decision record scoped to that project. Shared files (the spec template, the team) never name one project's tooling, and the checker's leak check enforces it. The team and its models are shared too: one `workflow/team/README.md` for every project.

## What else to gather

- **Projects:** each folder name and display name. Do they exist yet, are they elsewhere on disk, or are they cloned from a remote?
- **Repo hygiene:** by default nothing in a project repo mentions the specs, the team or the umbrella, so the repos read cleanly to outside contributors and the rules can be candid. If the user wants repos to be able to link to decision records, change that bullet under "Docs and history" in the generated `AGENTS.md`.
- **The umbrella's own remote:** local-only, or pushed somewhere private. Its history is the record, so it is worth backing up.

## After the scaffold

1. **`git init`** in the umbrella if it isn't a repo yet. The allow-list `.gitignore` (`/*`, then `!/AGENTS.md`, `!/workflow/` and the harness's files) keeps project folders out without listing them, so no project's code can land in the umbrella's history by accident.
2. **Bring the projects in:**
   - **New projects:** `git init` or clone inside the umbrella.
   - **Existing repos elsewhere on disk:** ask before moving one. Moving a repo can break the user's editor setup, scripts and paths. A fresh clone into the umbrella is the gentler option.
   - **A repo with its own `AGENTS.md` (or another harness's instructions file):** many harnesses still load it when an agent works inside that repo, so it acts as part of the project's layer. Ask the user whether to fold its project-specific rules into `workflow/projects/<project>.md` and delete it, or keep it (for contributors outside this workflow) and treat it as adding to the root, never loosening it.
3. **Confirm the umbrella ignores each project:** `git -C <umbrella> status --short` should not list it.

## Committing the setup

Once the checker passes, commit the umbrella (its first commit). The coordinator commits the umbrella's own files directly from then on. Don't commit inside project repos: they belong to the user, and the coordinator commits there only on a spec's own branch.

## Notes for this mode

- **`--repos`** makes the checker also scan each project repo's tracked files for mentions of the umbrella.
- **Work that spans projects** has no built-in form yet: write one spec per project and order them with each Contract's `depends_on`.
- **A spec waits as `ready`** between its last commit and its merge, and closes (`done`, in `workflow/specs/done/`) only once the merge lands. A later spec may be built on a `ready` one's branch if it lists it under `depends_on`.
- **A change to the umbrella itself** has no worktree: the generated `workflow/team/coordinator.md` says when it needs a spec (`"project": "meta"`) and how it is made.
