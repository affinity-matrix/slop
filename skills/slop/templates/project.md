# Project: {{TITLE}}

How {{THIS}} works now, for agents starting cold. Write it in the present tense: a change rewrites the section it affects. It adds to the rules in `AGENTS.md` and never loosens them, except where "Exceptions to the rules" lists a decision record.

## Repo

- **Remote and branch:** where it lives, the branch work merges into, and who can see it.
- **Merging:** how a spec's branch lands on that branch: rebase and fast-forward (the default), or push and open a pull request.
- **Stack:** languages, frameworks, hosting.
- **The README:** what it covers.
- **Hooks:** what the pre-commit hook runs, and how it's enabled per clone.

## Commands

| Command | What it does |
|---|---|
| `…` | … |

**Worktree setup** (what a fresh worktree needs before the checks can run: dependencies installed from the lockfile, generated files, env files to copy; install even when the checks seem to pass without it, since some tools, Node for one, look for packages in parent folders and would silently use another checkout's): …
{{#single}}

**Main checkout:** how the project's own tools skip `.worktrees/`, where every open worktree is a full copy of the repo (a typecheck, test runner or linter that doesn't read `.gitignore` will otherwise pick those copies up): …
{{/single}}

**Standard checks** (in this order; every spec's acceptance includes them): …

## Tests

Where each kind of test lives, what it covers, the helpers and fixtures, and the traps a builder would otherwise rediscover.

## Design rules

The project's own rules: what a reviewer checks a change against, on top of the rules in `AGENTS.md`.

## Checking changes

What the checker looks at for a visible change, and how: the tools, the sizes or targets, the ports, and what to look for. "None: no visible output" if the project has none.

`built_docs` lists the docs the build itself reads (a docs site's pages, a content folder), as globs like `never_fast` below. A documenter's edit to one sends the build through its checks again, as an edit to source does. It stays empty where docs are only read by people.

```json
{
  "built_docs": []
}
```

## Exceptions to the rules

Each loosens a rule in `AGENTS.md`{{#umbrella}} for this project only{{/umbrella}}, by a decision record{{#umbrella}} scoped to it{{/umbrella}}. Nothing else here does. One bullet each, linking its record, like `[0007]({{#umbrella}}../{{/umbrella}}decisions/0007-slug.md): what it loosens`; the checker fails a bullet that names no record.

- None.

## Fast lane

The fast lane lets a small change the user asks for skip the spec and the documenter; the reviewer and the checker still run. `never_fast` lists the paths where every change takes a spec however small, as globs: dependency manifests and lockfiles, CI and hook config, test and coverage config, and whatever is risky here. A trailing `/` covers a whole folder, and a name with no `/` matches in any folder. The fast lane is off{{#umbrella}} for this project{{/umbrella}} until the list has an entry.

```json
{
  "never_fast": []
}
```

## Deploy

Where it deploys, how, and where that stands. Never deploy or add secrets without asking.
