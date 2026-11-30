# Moving between modes

Neither direction is scripted. Do it with the user, one step at a time, and run the checker at the end. Finish or park every open spec first: merge its branch or agree to drop it, and remove its worktree. Migrating with worktrees open loses track of them.

## Single repo to umbrella

Use this when a second repo should answer to the same rules.

1. **Create the umbrella folder** and scaffold it in `umbrella` mode, with the existing repo and the new one as its projects.
2. **Move the repo in**, or clone it fresh (ask first; moving a repo can break the user's editor setup, scripts and paths).
3. **Carry the record over, on a branch of the old repo for the removals:**
   - `workflow/PROJECT.md` becomes `workflow/projects/<folder>.md`, under the umbrella template's header.
   - `workflow/decisions/NNNN-*.md` move to the umbrella's `workflow/decisions/`, each gaining a `Scope:` line (the project's folder name, or `cross-project` for records about the workflow). Renumber them if they clash with records already in the umbrella, and fix the links and the index.
   - `workflow/specs/done/` and `BACKLOG.md` move to the umbrella's `workflow/specs/`, renumbered the same way if they clash.
   - `workflow/CHANGELOG.md` lines move to the umbrella's `workflow/CHANGELOG.md`, each gaining the project's `[tag]`.
   - `workflow/team/README.md`: its models, roles, picking rules and runners replace the umbrella's defaults, unless the user wants different ones for the umbrella. The harness's own files (the pointer, named agents) are set up again at the umbrella's root.
4. **Split the rules.** Rules that should bind both projects go in the umbrella's `AGENTS.md`. Rules that were really about the one project go under "Design rules" in its project file.
5. **Remove the workflow from the repo**, as the skill's "Removing it" says for single mode, in a commit the user asks for. Its history keeps the old record.
6. **Run the umbrella's checker**, with `--repos` to catch mentions left behind.

## Umbrella to single repo

Use this when an umbrella is down to one project and the workflow may live in that repo.

1. **Scaffold the repo** in `single` mode.
2. **Carry the record over, on a branch of the repo:** the project file becomes `workflow/PROJECT.md`; decision records scoped to that project or `cross-project` move to `workflow/decisions/` (drop the `Scope:` lines); done specs and the changelog lines for that project move across, losing their `[tag]`.
3. **Merge the rules:** the umbrella's rules become the repo's "Rules", and the umbrella's `workflow/team/README.md` replaces the scaffold's `workflow/team/README.md`. Set up the harness's own files in the repo again (skill step 4).
4. **Merge that branch when the user asks**, then archive the umbrella repo; don't delete it, since its history is the old record.
5. **Run the repo's checker.**
