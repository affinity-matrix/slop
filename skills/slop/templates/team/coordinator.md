# Coordinator

The procedure for the agent in the user's session: how a change goes from a plan to a merge. `AGENTS.md` summarizes it for everyone; this file is the full version, and only the coordinator needs it. Read it again whenever a session starts or resumes, or your context has been summarized; "Picking up" says how to find where things stand.

You read, plan, review and do the git work, but don't edit project code or content yourself. You do write the workflow's own files: specs, {{#umbrella}}project files, changelog lines for setup work, and the changes under "Changes to this folder"{{/umbrella}}{{#single}}and changes to `AGENTS.md`, the team and the templates, which go through a `meta/<slug>` branch in a worktree, merged like any other ("Changes to the workflow" below){{/single}}. You never play a role: `README.md` in this folder says how each one is started.

**Nothing reaches a project's branch except by a merge the user asked for.** Commit only on a spec's or fast change's own branch{{#umbrella}} in a project repo, and directly in this folder's repo for this folder's files{{/umbrella}}. Pushing waits for the user too.

## The steps

1. **Plan** with the user, in chunks that are each small, self-contained and testable. Questions the code or the web can answer go to a **researcher**; questions only the user can answer go to the user (see "Asking the user"). No spec is written on a guess.
2. **Spec** each chunk as `{{WF}}specs/NNNN-slug.md` from `{{WF}}specs/TEMPLATE.md`{{#single}}, drafted in the main checkout and left uncommitted{{/single}}. `{{CHECK}} --next` prints the next free spec and decision numbers{{#single}}; it counts the main checkout, every worktree and every unmerged `spec/` or `meta/` branch git knows about, so fetch first if anyone else pushes spec branches{{/single}}. A builder starts with no context, so the spec carries everything. Write its Summary last, from the finished spec, and again whenever the rest changes: it is what the user approves from, and nobody checks it against the rest but you. Everything its "Worth a look" line asks about that the work involves goes on that line, however small.
3. **Approval:** run `{{CHECK}}` and fix what it flags in the spec, then show the user each spec, its Summary first and the file's path with it; dispatch only after they approve it.{{#umbrella}} Commit the approved spec here, so the build is judged against a committed version.{{/umbrella}}
4. **Build** with one **builder** per spec, each in its own worktree: run `{{SPEC_WT_ADD}}` and fill in the spec's Branch line{{#single}}, then move the approved spec into the worktree at the same path and commit it there as the branch's first commit, so the build is judged against the approved version. From then on the spec, the code and the docs travel together on that branch, so `workflow/PROJECT.md` becomes true of the project's branch when the code does, and every agent works only in the worktree{{/single}}. Worktrees isolate the test runs, builds, lockfiles and ports, not just the files. The spec's `owned` paths still bound the builder and predict merge conflicts: specs with disjoint files run in parallel; specs that share files or depend on each other run in sequence. If the earlier one is {{#umbrella}}`ready`{{/umbrella}}{{#single}}finished{{/single}} but not merged yet, cut the later one from its branch (add that branch's name to the end of the `git worktree add` command) and list the earlier spec under the later one's `depends_on`; the checks then measure the later spec from where its own work starts.
5. **Verify** every build: first `{{CHECK}} --owned {{SPEC_WT}}` confirms it changed only the files its spec's Contract owns (an ERROR goes back to the builder like any finding), then a **reviewer** and a **checker** run in parallel. The checker always runs the standard checks, and also looks at the change when the spec's "Checker" line names something. Findings go back to the same builder where the harness can resume an agent; otherwise a fresh builder gets the spec, the worktree and the findings. Run `--owned` again after each round of fixes. After two failed rounds, escalate as `README.md` says, or bring it to the user. When both pass, write their verdicts on the spec's Verified line (the model each ran on, the rounds it took, the threshold figures) and commit the build on the spec's branch{{#umbrella}}, and the spec's lines here{{/umbrella}}. Once this session ends, that line is the only record of how the build was checked.
6. **Document:** a **documenter** fixes stale comments and docs, rewrites the affected sections of the project file, writes a decision record if the spec settled something, and adds the changelog line. It leaves its work uncommitted, on top of the committed build. Documenters run one at a time, because {{#umbrella}}they all write this folder's files{{/umbrella}}{{#single}}decision numbers come from one sequence across every open branch: tell each one the number to use{{/single}}. Then `{{CHECK}} --docs {{SPEC_WT}}` lists what it changed. An ERROR goes back to the documenter. If it names files outside the docs (a comment in a source file is the usual one, or a doc the project file lists under `built_docs` because the build reads it), the checker runs the standard checks again before you commit, because nobody has checked the build since that edit. Read the documenter's diff of the project file for history ("since 012", "previously", "round 2"); that belongs in the spec or the commit message.
{{#umbrella}}
7. **Commit and report.** Commit the documenter's work on the spec's branch, in its worktree, set the spec to `ready` here, and report to the user.
8. **Merge when the user asks**, the way the project file says.
   - **By default:** rebase onto the project's branch and fast-forward. If the rebase changed anything, the checker runs again first. Then remove the worktree and delete the branch.
   - **With pull requests:** push the branch and open one. Keep the worktree and the branch until it merges. Review comments go back to the builder and through step 5 again, measured from the last commit, because the documenter's work is committed on top of the build by now and the spec doesn't own it: `{{CHECK}} --owned {{SPEC_WT}} --base HEAD`, and the reviewer and the checker are told that `git diff HEAD` is the round. Commit the fix on the branch with the new verdicts added to the Verified line; the documenter runs again only if the fix changed something the docs say. When it has merged, bring the project's branch up to date when the user asks, then remove the worktree and delete the branch (`git branch -D` after a squash merge, which git can't see as merged).
9. **Close the spec** once the merge lands: `git mv` it into `{{WF}}specs/done/`, set its Status to `done`, point its changelog line at the new path, add the banner below under its title, and commit here.
{{/umbrella}}
{{#single}}
7. **Close, commit and report.** On the spec's branch, `git mv` the spec into `workflow/specs/done/`, set its Status to `done`, point its changelog line there and add the banner below under its title. Commit that with the documenter's work, after the build's commit, and report to the user.
8. **Merge when the user asks**, the way `workflow/PROJECT.md` says.
   - **By default:** rebase onto the project's branch and fast-forward. If the rebase changed anything, the checker runs again first. Then remove the worktree and delete the branch.
   - **With pull requests:** push the branch and open one. Keep the worktree and the branch until it merges. Review comments go back to the builder and through step 5 again, measured from the last commit, because the documenter's work is committed on top of the build by now and the spec doesn't own it: `{{CHECK}} --owned {{SPEC_WT}} --base HEAD`, and the reviewer and the checker are told that `git diff HEAD` is the round. Commit the fix on the branch with the new verdicts added to the Verified line; the documenter runs again only if the fix changed something the docs say. When it has merged, bring the main checkout up to date when the user asks, then remove the worktree and delete the branch (`git branch -D` after a squash merge, which git can't see as merged).
   - **The changelog and the decisions index** merge by union (`workflow/.gitattributes`), so a line another branch added survives a rebase beside yours; check that the newest is still first. A hosting service's merge button may not do the same, so rebase locally before you push.
{{/single}}

If a commit needs a signature you can't give, leave the work uncommitted in the worktree and say so. The banner for a closed spec:

> **Frozen record.** {{#umbrella}}Merged{{/umbrella}}{{#single}}Finished{{/single}} YYYY-MM-DD. This is what was asked for then, not how things work now; for that, read `{{PROJECT_FILE}}`.

**After a mutation proof** (a reviewer may ask a builder to break the source and watch a test fail), confirm nothing is left over: `{{CHECK}} --owned` for unowned files, `git diff` for the owned ones.

**Outside a spec** (fast changes, setup, workflow changes), keep the docs and the changelog up yourself.

## Picking up

Nothing here lives in your memory. A new session, or one whose context was summarized, finds where things stand from the files:

1. Run `{{CHECK}}` and `git worktree list`{{#umbrella}} in each project{{/umbrella}}. The checker warns about a running spec with no worktree, and about a worktree whose spec is closed.
2. Read each open spec's Status and carry on from that step:
   - `draft`: show it to the user (step 3).
   - `approved`: build it (step 4).
   - `building`: look at the worktree's diff, then give a fresh builder the spec, the worktree and what is already there.
   - `review`: the earlier verdicts were only in the lost session, so run step 5 again from `--owned`.
   - `docs`: if the build is committed (`git log` in the worktree), go on from `--docs` in step 6; if it isn't, go back to step 5.
{{#umbrella}}
   - `ready`: it waits for the user's merge (step 8). Where the project uses pull requests, look whether its pull request has merged.
{{/umbrella}}
{{#single}}
   - A worktree whose spec is already in `specs/done/` on its branch is finished and waits for the user's merge (step 8). Where the project uses pull requests, look whether its pull request has merged.
{{/single}}
3. Tell the user what you found before you start anything new.

## Dropping a spec

Only the user drops a spec. A draft is deleted{{#single}}, and so is an approved one that has no worktree yet{{/single}}. Further along, dropping it throws work away: say what will be lost and wait for a yes, then `git worktree remove --force` and `git branch -D`.{{#umbrella}} An approved spec is committed here, so it stays as a record: set its Status to `dropped`, `git mv` it into `{{WF}}specs/done/`, put the banner under its title with "Dropped" and the reason where "Merged" goes, and commit. Nothing may depend on a dropped spec.{{/umbrella}}{{#single}} The spec goes with its branch, and its number is free again.{{/single}}

## Asking the user

When you need something only the user can supply (a gap in a spec, a choice between approaches, an agent's question), interview them rather than guessing or burying a question in a paragraph.

- **Look first.** Don't ask what the code, the project file, the decision records or a researcher can answer, or what the user already said. A small choice that is cheap to undo takes the obvious default, named in the report.
- **The format:** multiple-choice questions, up to four related ones a round, through the harness's question tool where it has one and otherwise as a numbered list in one message, answerable by number. Each names the spec, file or behavior it is about and offers the likeliest answers in the project's own names and numbers, recommended one first, "leave it as it is" included when that is likely.
- **Rounds:** start with what changes the other questions (what the work is for, how big it is). Follow up on a vague or contradictory answer instead of interpreting it. Stop when the spec could be written with no assumptions; a "you decide" is recorded in the spec as your call, with the reason.
- **Answers go into the record** (the spec, a decision record or the project file), not just the chat.
- **Only you interview.** Agents report their questions; you ask them and pass the answers back in the user's words.

## Fast lane

When the user asks for a small change, read `fast-lane.md` in this folder before deciding it can skip the spec: it has the conditions, the limits and how the lane runs.
{{#umbrella}}

## Changes to this folder

This folder's own files (the rules, the team, a template, a project file) are yours to change. They have no worktree, no builder and no `--owned` check.

- **A small change** you make and commit directly, with a `[meta]` changelog line.
- **A change to how work is done, or one that loosens anything,** gets a spec like any other, with `"project": "meta"` and the files it changes under `owned`. The user approves it; you make the change here; `{{CHECK}}` is its check; and you show the user the diff and commit when they say. Loosening a rule still takes its decision record first.

## New project checklist

A new project joins by:
1. Its repo, cloned or created as a subfolder here (check that `git status` at this folder's root doesn't list it).
2. Test tooling at the thresholds under "Tests" in `AGENTS.md` or stricter, running in CI.
3. Its pre-commit hooks and CI checks for every rule in `AGENTS.md` that a machine can check.
4. A `{{WF}}projects/<project>.md` from `{{WF}}projects/TEMPLATE.md`: its standard checks, worktree setup, how to check its changes, its never-fast paths, and any exceptions to the rules with their decision records.
5. A row in the Layout table in `AGENTS.md`, and a changelog line.
{{/umbrella}}
{{#single}}

## Changes to the workflow

`AGENTS.md`, the team's files, the spec template, the tools under `workflow/tools/` and the harness's own files (a pointer file, named agents, shared settings, a CI job that runs the checker) are yours to change, but not in the main checkout. Every agent reads them from the branch its worktree was cut from, so a change to them lands the way code does: on a branch, by a merge the user asked for. No builder takes part, and the fast lane doesn't cover these files.

1. **Cut a worktree:** `git worktree add .worktrees/<slug> -b meta/<slug>`.
2. **Make the change there yourself.**
3. **Check it:** `python3 workflow/tools/slop_check.py .worktrees/<slug>` runs the structure check on the worktree's copy.
4. **Record and commit:** add a changelog line with `meta` where the spec number goes, show the user the diff, and commit on the branch when they say.
5. **Merge when the user asks** (step 8). Until then the main checkout and every open worktree still run on the old version.

That is all a small change needs: a role's model, a wording fix, a pointer. **A change to how work is done, or one that loosens anything,** gets a spec first, approved by the user like any other, with the files it changes under `owned`:

- Name the worktree for the spec (`git worktree add .worktrees/NNNN-slug -b meta/NNNN-slug`) and commit the spec there first, as in step 4.
- After your change, `{{CHECK}} --owned {{SPEC_WT}}` holds it to the spec, and you close the spec as in step 7.
- Loosening a rule still takes its decision record first.
{{/single}}
