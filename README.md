# SLOP: Spec, Ledger, Oversight, Proof

**You stay in charge of what your agents build, and a script, not an agent, checks that the rules were kept.**

SLOP is an agent skill that sets up spec-driven development with a team of agents. You plan with a coordinating agent, and a small team does the work, each agent with a fresh context and one job, so none of them checks its own work.

- **Spec:** every change starts as a written work order: what to build, which files it may touch and how it will be checked. Nothing is built until you approve it.
- **Ledger:** decisions are written down with their reasons, a changelog lists every change, and each finished spec carries the reviewer's and the checker's verdicts. A month later you can still answer "what changed, who checked it, and why?"
- **Oversight:** each change is built on its own branch, in its own git worktree. A reviewer reads it against the spec and your rules in `AGENTS.md`, a checker runs the tests, and nothing reaches your main branch until you say so.
- **Proof:** a plain Python script with no dependencies, `slop_check.py`, decides what can be decided mechanically. The same input always gives the same answer, and a failure sends the change back.

The script checks that:

- Builds only touch the files in their spec
- Fast-lane changes stay within size and path limits
- The documentation pass can't slip in a code change nobody checked
- Every exception to a rule has a decision record behind it

The coordinator's procedure runs it at fixed points in every change. Nothing forces an agent to follow its procedure, so setup also offers a CI job and an edit-blocking hook.

It is built to help you keep up with your agents, not to make them write better code. If they also do, that's a bonus.

## How a change goes

1. **You describe what you want.** The coordinator asks what it can't work out, in short multiple-choice rounds, then shows you a spec. It opens with a five-line summary of what you are agreeing to, including anything worth a second look, such as a new package or a change to stored data. A researcher answers questions along the way.
2. **You approve the spec.** A builder implements it in its own worktree, a reviewer and a checker go over the result, and the build is committed once it passes. A documenter then updates the docs and the changelog.
3. **The coordinator reports.** Everything is committed on the spec's branch, and you decide when it merges.

Each spec gets one builder at a time, and specs that touch different files can be built in parallel. Work too big for one builder is planned as several smaller specs.

**Fast lane:** a small fix, like a typo or a label, skips the spec and the documenter but still gets a builder, a reviewer and a checker. The script measures the finished change, and anything too big, or touching a path you've marked as spec-only (dependency files, CI, migrations), goes back to needing a spec.

## Is it for you?

It suits people who would rather have a written trail than a pile of unexplained diffs.

It costs time and tokens: every change gets a builder, a reviewer and a checker. If you'd rather have an agent edit files without that structure, this is more process than you need.

You need `git`, `python3` 3.8 or later in each repo it sets up, and an agent harness that can start a fresh agent (a subagent or task tool, or an agent CLI it can run). There are no packages to install.

It isn't tied to one harness or one model provider: the roles are plain markdown, and a single team file says which model runs each role. Claude Code is the one harness the scaffold writes files for and the evals run in. In any other, the agent wires things up by hand during setup, following the same steps.

## Install

Put the `skills/slop` folder wherever your harness looks for skills:

```bash
ln -s <path-to-this-repo>/skills/slop ~/.claude/skills/slop    # Claude Code
ln -s <path-to-this-repo>/skills/slop ~/.agents/skills/slop    # harnesses that read ~/.agents/skills
```

If a symlink isn't picked up, copy the folder instead, and copy again after changes.

In Claude Code it also installs as a plugin: `/plugin install slop --marketplace affinity-matrix/slop` (Claude Code 2.1.275 or later). To try it from a local clone: `/plugin marketplace add <path-to-this-repo>`, then `/plugin install slop@affinity-matrix`.

A harness without skills can still use it: point the agent at `skills/slop/SKILL.md` and ask it to follow it.

## Use

Use the `/slop` skill command, or ask your agent to:

- "set up slop in this repo", or "set up spec-driven development with an agent team here"
- "set up a slop umbrella for these repos"
- "check the slop setup"

It asks what it can't infer (your rules, coverage thresholds, which models run which roles, which paths must always take a spec), writes the files, connects them to your harness, reads your project to fill in its project file, runs the checker, and tells you what's left.

There are two modes, and it works out which one fits:

- **single:** inside one git repo. The workflow's files live under `workflow/` and travel with each spec's branch.
- **umbrella:** over several separate repos that share rules. The workflow lives in a folder of its own, which is its own repo and ignores the projects. Its files sit under `workflow/` there too, so the projects are the only other folders beside `AGENTS.md`.

## After setup

The skill only installs the workflow. After that, everything the agents need is in your own files, and day-to-day work never loads the skill: you start a session in the folder and say what you want. The workflow keeps running in a harness that doesn't have the skill installed.

What setup writes is a starting point, and it's meant to be changed:

- **Rules and roles:** add a rule, give a role extra context about your project, or adjust a step that doesn't suit how you work. Keep the headings and the small JSON blocks, since the checker finds its settings by them, and run it afterwards.
- **Models:** edit the team file, `workflow/team/README.md`. Nothing else names a model.

You come back to the skill only to work on the setup itself: to check it, bring a hand-built workflow in line, upgrade it to newer templates, move between the two modes, or remove it.

## Contributing

See [DEVELOPMENT.md](DEVELOPMENT.md) for the repository layout, the scripts, the tests and how to change the templates.

## License

MIT, see [LICENSE](LICENSE). The copy of `slop_check.py` that setup puts in your repo carries its own license header, so you don't need to do anything to keep it there.
