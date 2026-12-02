# Developing SLOP

For people changing the skill itself. For what it is and how to use it, see [README.md](README.md); the instructions an agent follows are in [skills/slop/SKILL.md](skills/slop/SKILL.md).

## Repository layout

```
.claude-plugin/plugin.json       the plugin manifest (name, version, description)
.claude-plugin/marketplace.json  the marketplace that lists it
skills/slop/
  SKILL.md                       what the skill is, picking the mode, setup, connecting a harness, upgrade, removal
  modes/                         single.md, umbrella.md, migrate.md
  templates/                     one set of templates for both modes (see "Changing the templates")
  scripts/scaffold.py            renders the templates into a target folder, and compares a setup with them (`upgrade`)
  scripts/slop_check.py          the checker; also copied into every scaffold
  scripts/slop_guard.py          the edit hook for Claude Code; copied in with --harness claude-code
tests/                           the test suites and the tools that measure them (see "Tests")
evals/                           behaviour evals for `claude plugin eval` (see "Evals")
.github/workflows/tests.yml      runs the suites on Linux and macOS, and under Python 3.8
```

## The scripts

Both are standard-library Python, 3.8 or later. They can be run without an agent:

```bash
python3 skills/slop/scripts/scaffold.py single   ~/Source/app  --name App --model fast=<id> --model strong=<id>
python3 skills/slop/scripts/scaffold.py umbrella ~/Source/acme --name Acme --project web:Website --project api:API \
    --model small=<id> --model big=<id> --role builder=big
python3 skills/slop/scripts/slop_check.py ~/Source/app
python3 skills/slop/scripts/scaffold.py upgrade  ~/Source/app  [--apply] [--renders <folder>]
```

- **Scaffold:** `--model` takes a name and the id the harness (or the model's runner) expects, cheapest first; `--role` sets a role to a model's name, `session` or `pick`. It writes nothing harness-specific unless `--harness claude-code` is given, writes only files that don't exist yet (the checker included), and never commits or initializes a repo. Its one edit to an existing file is adding `.worktrees/` to a single repo's `.gitignore`. Single mode refuses a target that isn't the root of a git repo, and umbrella mode a project folder named like one of the workflow's own.
  - **The manifest:** `tools/slop.json` in the setup records the options the scaffold was given and a hash of each file it wrote. A run that writes nothing leaves it alone. A later run in the same folder takes each option it isn't given from the manifest (projects add up), so adding the harness's files to a setup doesn't record defaults over the options it was made with.
  - `upgrade <folder>` reads the manifest, renders today's templates with the same options and reports each file as `current`, `replace` (its hash still matches, and the template has changed), `missing`, `edited` (the user's, template unchanged) or `merge` (the user's, and the template has changed). `--apply` writes the `replace` and `missing` ones and records their new hashes; `--renders <folder>` writes today's version of each `merge` file there. It never touches a file whose hash doesn't match.
- **Edit hook:** `slop_guard.py` reads a Claude Code `PreToolUse` event on stdin and exits 2 for an edit to project files outside a worktree. It works out the mode and the root from where it sits, and lets through anything it can't read. `scaffold.sh` tests it.
- **Checker:** with no flags it checks the structure: required files, numbering, the team file, contracts, summaries and statuses, decision records and the umbrella's `.gitignore` and leak rules. It prints `ERROR` and `WARN` lines and exits 1 on any error. The mode comes from the version line at the end of `AGENTS.md`, or `--mode`.
  - `--fast <worktree>` measures one fast-lane change against the limits in the generated `team/fast-lane.md` and the project file's `never_fast` paths, both JSON blocks. In single mode it also refuses `AGENTS.md` and anything under `workflow/`.
  - `--owned <worktree>` checks that a spec's build changed only the files its Contract owns. The Contract is read from the spec as first committed to the branch (in an umbrella, from the umbrella's `HEAD`), so a builder can't widen it for itself.
  - `--docs <worktree>` checks the documenter's pass: what the worktree changes on top of the committed build. Docs pass; a file outside them, or a doc matching the project file's `built_docs` globs, is listed with a `WARN`, which the coordinator answers by having the standard checks run again; the workflow's own machinery is an `ERROR`.
  - `--base-of <worktree>` prints the commit those checks measure from: the latest of where the branch left the main checkout's, where git's reflog says the branch was created, and (single mode) the parent of the commit that added the spec. So a spec cut from another spec's unmerged branch measures only itself. It prints errors to stderr, because roles use it inside `$(…)`.
  - `--base <commit>` overrides that for `--fast` and `--owned`. A base git can't read, or a diff it can't make, is an error: the checks never read a failure as "no changes". Once a spec's docs are committed (closed on its branch in single mode, `ready` in an umbrella), `--owned` asks for `--base HEAD`, which measures a later review round on its own.
  - `--next` prints the next free spec and decision numbers. In single mode the numbering also counts unmerged `spec/` and `meta/` branches that aren't checked out, local or fetched, and the structure check warns when one of them uses a number a checkout also uses.
  - `--repos` (umbrella) also scans each project repo for mentions of the umbrella.
  - The worktree flags also work from inside the worktree: the checker finds the setup around it.

`VERSION` in `slop_check.py` is the single source for the template version; the scaffold imports it. "Versions" below says when it changes.

## Tests

```bash
bash tests/all.sh           # every suite, the versions check and the Python 3.8 check: about a minute, no model calls
bash tests/all.sh --cov     # the same, traced: fails if either script is under COV_MIN (default 98) percent line coverage
python3 tests/mutate.py     # break the checker in small ways and see whether the suites notice
```

| File            | What it covers                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `run.sh`        | Both modes end to end: scaffold, check, worktrees, number clashes, the fast lane, the `--owned` check, harness files, older templates                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `guardrails.sh` | Fresh single-mode repos run through the real flow (spec, worktree, build, close, merge), then attacked: widening a contract, awkward filenames, the fast lane's boundaries, statuses, decisions, the team file, every required file, Contract shapes, the Summary's lines, and invariants (read-only, deterministic, no `__pycache__`); then where a worktree's work starts (stacked specs, rebases, a base git can't read), the documenter's pass, `ready` and `dropped`, numbers on other branches, how exceptions may be written, the fast lane's JSON blocks and the changelog's union merge |
| `umbrella.sh`   | Umbrella mode: the `.gitignore` allow-list, the layout table, leak detection, `--repos`, committed versus working-copy specs, a spec built on a `ready` one, stale worktrees and statuses                                                                                                                                                                                                                                                                                                                                                                                                        |
| `scaffold.sh`   | Every combination of scaffold options in both modes must pass the checker; bad options are refused and write nothing; nothing is overwritten; the manifest and every `upgrade` state, against a copy of the skill whose templates have moved on; a later run in the same folder; the edit hook                                                                                                                                                                                                                                                                                                   |
| `lib.sh`        | Shared helpers (`ok`, `fail`, `expect_exit`, `fill`, `spec`, `sedi`, `finish`); source it from a new suite                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `coverage.py`   | Line coverage of both scripts across every Python process a command starts, including the checker copies the scaffold installs; `--min N` fails below N percent                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| `mutate.py`     | Mutation testing (see below)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `py38.py`       | Static check that the scripts parse as Python 3.8 and use nothing added later; it has a self-test. `all.sh` also runs the suites under a real `python3.8` when one is on the PATH                                                                                                                                                                                                                                                                                                                                                                                                                |
| `versions.py`   | The release in `plugin.json`, the headings in `CHANGELOG.md` and `VERSION` in `slop_check.py` agree (see "Versions"); it has a self-test                                                                                                                                                                                                                                                                                                                                                                                                                                                         |

### Writing tests

- **Write the failing test first**, and watch it fail for the right reason before fixing anything.
- A guardrail test breaks one thing in a clean setup and expects the checker to name it. In `guardrails.sh` and `umbrella.sh`, `expect NAME WANT_EXIT PATTERN -- command...` requires the pattern to match an `ERROR` line when the exit is 1, so a `WARN` can't pass for an error.
- A test that expects exit 1 can pass because a different error fired. Make the fixture wrong in one way only.
- Coverage shows that a line ran, not that anything would notice it breaking. That is what `mutate.py` is for.

### Mutation testing

`python3 tests/mutate.py [--sample N] [--seed S] [--file slop_check.py|scaffold.py]` changes one token at a time (`==` to `!=`, `<` to `<=`, `and` to `or`, a deleted `not`, `err` to `warn`, a number off by one) in a private copy of the repo and runs the suites there. A mutant that every suite lets through has _survived_. Each survivor is either a test to write or an equivalent change (a message's truncation length, an index into a cell that is always there), which you can leave. It takes about fifteen seconds of wall time per mutant on ten cores and samples, so use a different `--seed` now and then; a mutant that hangs a suite counts as killed. On the last runs, 92 percent of the checker's mutants were killed (74 of 80) and 93 percent of the scaffold's (46 of 49), and what survived was equivalent or cosmetic.

### Where they run

The suites run on macOS and Linux and keep to bash 3.2: edit a file in place with `sedi` from `lib.sh` rather than `sed -i`, whose flags differ between BSD and GNU, and compare with `cksum` rather than `md5`. `.github/workflows/tests.yml` runs them on both systems with coverage, and once more in a `python:3.8` container, where `python3` is the oldest version the skill promises. To do the same locally:

```bash
docker run --rm --user 1001 -e HOME=/tmp -v "$PWD":/repo:ro -w /repo python:3.8 bash tests/all.sh
```

Not as root: one test needs a folder it can't write to.

## Evals

```bash
claude plugin eval . --runs 1 --allow-tools Bash Write Edit --trust-plugin --scaffold
```

These use Claude Code's eval runner against eleven cases, so they cost tokens:

- **The skill** (tags `trigger`, `adopt`, `check`, `models`, `remove`, `no-trigger`): two setups (single and umbrella), adopting an existing workflow, checking a setup, changing a role's model, removing a workflow (with and without open work), and two requests that must not trigger the skill.
- **The workflow it installs** (tag `loop`): in a repo already set up, one spec taken from request to a closed spec on its branch, and a fast-lane request for a never-fast path that must be turned back. These must not load the skill: they test whether the generated files alone carry the procedure, which is most of what a user ever runs. The first is long (it starts five agents) and has not been run anywhere `git` works in the sandbox.

Six cases build their fixture with a `scaffold_script`, which the runner only runs with `--scaffold`: without it they start in an empty folder and fail. Results are written to `evals/results/`, which git ignores.

Nine cases are tagged `needs-git` and need a sandbox where `git` runs and `.claude/` is writable. The macOS eval sandbox allows neither, so they fail there for reasons that have nothing to do with the skill: run them elsewhere, or run only `--tag no-trigger` locally.

## Changing the templates

Edit the files under `skills/slop/templates/` and run `bash tests/all.sh`.

- **Modes:** text for one mode goes inside `{{#single}}…{{/single}}` or `{{#umbrella}}…{{/umbrella}}`; anything outside a block must read correctly in both. `{{PLACEHOLDERS}}` are filled by `scaffold.py`; the checker flags any that are left.
- **Labels the checker reads:** it finds sections and fields by exact heading and bold label, such as `## Contract`, `## Limits`, `## Fast lane`, `## Exceptions to the rules`, `**Standard checks`** and the `- **Status:\*\*` line. Renaming one means changing both the template and the checker.
- **Settings are JSON, not prose:** a number or a list the checker acts on (a spec's Contract, the fast lane's limits, a project's `never_fast` paths and `built_docs`) goes in a ````json` block under its heading, with every key required and no other allowed. Don't make the checker read one out of a sentence.
- **Every template is in the manifest:** `upgrade` compares each file the scaffold writes, so a new template needs no extra step, but a renamed one shows up in existing setups as one `missing` file and one the manifest no longer knows.
- **Shared files name no tooling:** the spec template and the team files point to the project file's "Standard checks" and "Checking changes". In an umbrella, the checker fails a shared file that names one project's folder, commands or tools.
- **Upgrades:** when a change means existing setups should be upgraded, bump `VERSION` in `slop_check.py`, add a "From vN" note under "Checking, upgrading or adopting" in `SKILL.md` for anything `scaffold.py upgrade` can't do by replacing files (a format the user's own files must move to, say), and name the new version in the changelog's heading: `## Unreleased (template vN)`. A template version goes up at most once between releases: while it is unreleased, change it in place instead.

## Changing the checker

- A new rule needs a test in the suite that fits it, written first, and an entry in the checker's docstring.
- Keep it standard library and Python 3.8; `tests/py38.py` enforces the common slips.
- `scaffold.py` copies `slop_check.py` into every setup, so a change to the checker reaches existing setups only through the upgrade steps in `SKILL.md`.
- The worktree checks fail closed: when git can't answer, report an error rather than carry on with an empty answer. `git_z()` returns `None` for a diff git couldn't make, and a `--base` is resolved to a commit before anything is measured against it.
- The checker only reads. `guardrails.sh` checks that a run leaves the working tree as it found it.
- Run `bash tests/all.sh --cov`, then `python3 tests/mutate.py` with a couple of seeds, and read any survivors near the code you changed.

## Versions

There are two numbers, and `tests/versions.py` fails the suites when they and the changelog disagree.

- **The release** is `version` in `.claude-plugin/plugin.json`, as X.Y.Z. Claude Code offers an installed plugin an update only when that string changes, so nothing pushed to `main` reaches plugin users until it is bumped. A symlinked or copied skill is whatever commit it was taken from.
- **The template version** is `VERSION` in `slop_check.py`, a whole number the scaffold writes into each setup's `AGENTS.md` and `workflow/tools/slop.json`. It goes up only when existing setups should be upgraded ("Changing the templates" has the steps), so most releases leave it alone.

What a change does to the release number:

- **Patch:** a fix, or wording. Existing setups have nothing to do.
- **Minor:** something new. If it raises the template version, `scaffold.py upgrade` brings a setup up to date by replacing files.
- **Major:** a new template version that needs a "From vN" note, because the user's own files must change.

Every change a user of the skill would notice adds a line to `CHANGELOG.md` in the same commit, under `## Unreleased` at the top (add the heading if the last release is the first one there). A change to this repository alone (tests, evals, CI, this file) needs no line.

## Releasing

1. Pick the release number from the lines under `## Unreleased`. Set `version` in `.claude-plugin/plugin.json` to it, and rename that heading to `## X.Y.Z (template vN)`.
2. Run `bash tests/all.sh --cov`.
3. Commit that as `chore(release): X.Y.Z`, push, and check that the run of `.github/workflows/tests.yml` on `main` passed.
4. Run the evals somewhere `git` works in the sandbox.
5. Tag it with `claude plugin tag --push`, which checks the manifest and creates and pushes `slop--vX.Y.Z`.
