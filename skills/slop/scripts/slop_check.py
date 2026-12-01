#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 affinity-matrix
"""Check a slop workflow for broken structure, in either mode.

  python3 workflow/tools/slop_check.py . [--repos]              (--repos: umbrella only)
  python3 <path>/slop_check.py . --fast <worktree>                (either)
  python3 <path>/slop_check.py . --owned <worktree>               (either)
  python3 <path>/slop_check.py . --docs <worktree>                (either)
  python3 <path>/slop_check.py . --next                           (either)

The mode is read from the version line at the end of AGENTS.md, or guessed
from the layout; --mode overrides it.

ERROR lines break the contract (a missing file, an exception without a decision
record, a number used twice, a spec's Contract broken or unmet, its Summary missing or unfilled, an index out of step,
a role on a model the team file doesn't define, a block of settings that doesn't parse, a project's tooling leaking into
a shared file). WARN lines are things to look at (unfilled template sections, a missing banner, a worktree left behind,
a number another branch also uses, a setup made from older templates). Exit status 1 if there is any ERROR.

--repos (umbrella) also scans each project repo's tracked files for mentions
of the umbrella, for umbrellas that keep their repos clean.

--fast measures one finished fast-lane change instead: the worktree's diff
against the limits in workflow/team/fast-lane.md and the project file's never-fast paths
(single mode also refuses AGENTS.md and workflow/, the workflow's own files).

--owned checks one spec's build instead: every file the worktree's diff
touches must be under the 'owned' paths in the spec's Contract, as the spec was committed.

--docs checks the documenter's pass instead: what the worktree changes on top of the
committed build. A file outside the docs, or a doc the project file lists under
'built_docs' because the build reads it, means the standard checks run again.

A review round that comes after the docs are committed (a pull request's comments)
is measured from the last commit: --owned <worktree> --base HEAD.

--next prints the next free spec and decision numbers.

The three worktree checks measure from where the worktree's own work starts, which
--base-of prints and --base overrides. They also work when run from inside the worktree.
"""
import argparse
import fnmatch
import itertools
import json
import os
import re
import subprocess
import sys
from pathlib import Path

VERSION = "1"  # the template version; bump it when existing setups should be upgraded
ROLES = ["builder", "reviewer", "checker", "researcher", "documenter"]
TEAM_FILES = ["coordinator", "fast-lane"]  # team files that aren't a role: the coordinator's procedure and the fast lane's conditions
RUNNING = {"building", "review", "docs", "ready"}  # spec statuses that hold a worktree; `ready` waits for its merge
CLOSED = {"done", "dropped"}  # spec statuses that live in workflow/specs/done/
CONTRACT = ["owned", "depends_on", "exceptions"]  # a spec's Contract fields; the umbrella adds "project"
SUMMARY = ["What", "Why", "Touches", "Not doing", "Worth a look"]  # the lines of a spec's Summary
STATUSES = {"draft", "approved"} | RUNNING | CLOSED  # a spec's Status
ROLE_MODELS = {"session", "pick"}  # what a role's Model cell may say besides a model's name
POINTERS = ["CLAUDE.md", "GEMINI.md"]  # instruction files some harnesses read in place of AGENTS.md
DOCS = (".md", ".markdown", ".rst", ".adoc")  # what --docs takes for a doc; anything else may break a check
EXCEPTIONS = r"## Exceptions to the rules"
STANDARD_CHECKS = r"\*\*Standard checks:?\*\*"  # the colon inside the bold is the likeliest slip
UNFILLED_CHECKS = "every spec's acceptance includes them): …"
UNFILLED_COMMANDS = "| `…` | … |"
UMBRELLA_ALLOW = [".gitignore", "AGENTS.md", "workflow/"]
# How an exception names its decision record: in words, as a link's target, or as a link's text.
CITES = r"(?:[Dd]ecisions?(?: records?)?|[Rr]ecords?) #?(\d{4})\b|(?:^|[/(])(\d{4})-[\w.-]*\.md|\[(\d{4})\]"

errors, warns = [], []
branches = {}  # root -> what branch_files found there, so one run asks git once
err = errors.append
warn = warns.append


def read(path):
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def section(text, heading):
    """Body of a '## ' section, up to the next '## ' heading. `heading` is a regex."""
    m = re.search(rf"^{heading}[^\n]*\n(.*?)(?=^## |\Z)", text, re.S | re.M)
    return m.group(1) if m else None


def table(text):
    """Rows of the markdown tables in `text`, as lists of cells, with header and rule rows dropped."""
    rows = [[c.strip().strip("`") for c in line.strip().strip("|").split("|")]
            for line in text.splitlines() if line.lstrip().startswith("|")]
    return [r for r in rows if not all(set(c) <= set("-: ") for c in r)][1:]


def unique_keys(pairs):
    """json object hook: a key given twice is an error, not a silent last-one-wins."""
    keys = [k for k, _ in pairs]
    for k in keys:
        if keys.count(k) > 1:
            raise ValueError(f"'{k}' is given twice")
    return dict(pairs)


def json_block(text, heading, what):
    """The one ```json block under a '## ' section, as (object, problems); the object is None if there are any."""
    body = section(text, heading)
    if body is None:
        return None, [f"no '{heading}' section"]
    blocks = re.findall(r"^```json[ \t]*\n(.*?)^```", body, re.S | re.M)
    if len(blocks) != 1:
        return None, [f"'{heading}' needs exactly one ```json block, not {len(blocks)}"]
    try:
        c = json.loads(blocks[0], object_pairs_hook=unique_keys)
    except json.JSONDecodeError as e:
        return None, [f"{what} isn't valid JSON: {e.msg} at line {e.lineno} of the block"]
    except ValueError as e:
        return None, [f"{what} isn't valid: {e}"]
    if not isinstance(c, dict):
        return None, [f"{what} must be a JSON object"]
    return c, []


def key_problems(c, keys, what):
    """Every key is required and no other is allowed, so a typo can't drop a setting silently."""
    problems = [f"{what} has no '{k}'" for k in sorted(keys - c.keys())]
    return problems + [f"{what} has '{k}', which isn't a field ({', '.join(sorted(keys))})" for k in sorted(c.keys() - keys)]


class Layout:
    """Where things live in each mode: the workflow's files under workflow/ in both, AGENTS.md at the root."""

    def __init__(self, root, mode):
        self.root, self.mode = root, mode
        self.prefix = "workflow/"
        self.wf = root / "workflow"

    def checkouts(self):
        """Folders that can hold specs and decisions: the root, plus every worktree in single mode."""
        if self.mode == "umbrella":
            return [self.wf]
        worktrees = sorted(p for p in (self.root / ".worktrees").glob("*") if p.is_dir())
        return [self.wf] + [p / "workflow" for p in worktrees]

    def project_files(self):
        """Label -> path of each project file."""
        if self.mode == "single":
            path = self.wf / "PROJECT.md"
            return {"PROJECT": path} if path.exists() else {}
        return {p.stem: p for p in sorted((self.wf / "projects").glob("*.md")) if p.stem != "TEMPLATE"}

    def rel(self, path):
        return path.relative_to(self.root)


def detect_mode(root):
    m = re.search(r"slop template v\d+ \((umbrella|single)\)", read(root / "AGENTS.md"))
    if m:
        return m.group(1)
    if (root / "workflow" / "PROJECT.md").exists():
        return "single"
    if (root / "workflow" / "projects").is_dir():
        return "umbrella"
    return None


def session_root(root):
    """The folder the workflow lives in when `root` is one of its worktrees: a role that runs a
    worktree check from inside its worktree means the setup around it, not the worktree."""
    for up, mode in [(2, "single"), (3, "umbrella")]:
        if len(root.parents) >= up and root.parents[up - 2].name == ".worktrees" and detect_mode(root.parents[up - 1]) == mode:
            return root.parents[up - 1]
    return root


def check_required(L):
    required = ["AGENTS.md", f"{L.prefix}CHANGELOG.md", f"{L.prefix}decisions/README.md",
                f"{L.prefix}specs/TEMPLATE.md", f"{L.prefix}specs/BACKLOG.md", f"{L.prefix}specs/done",
                f"{L.prefix}team/README.md"]
    required += [f"{L.prefix}team/{r}.md" for r in TEAM_FILES + ROLES]
    required += [".gitignore", "workflow/projects/TEMPLATE.md"] if L.mode == "umbrella" else ["workflow/PROJECT.md"]
    for rel in required:
        if not (L.root / rel).exists():
            err(f"missing {rel}")


def check_rules_file(L):
    rules = read(L.root / "AGENTS.md")
    if not re.search(r"^## Rules", rules, re.M):
        err("AGENTS.md: no '## Rules' section")
    if not re.search(r"^## How the rules hold", rules, re.M):
        err("AGENTS.md: no '## How the rules hold' section; nothing states that rules can't be loosened quietly")
    m = re.search(r"slop template v(\d+)", rules)
    if not m:
        warn("AGENTS.md: no slop template version line; see the skill's 'Checking, upgrading or adopting'")
    elif int(m.group(1)) < int(VERSION):
        warn(f"AGENTS.md: made from slop template v{m.group(1)}, and this checker is v{VERSION}; "
             "see the skill's 'Checking, upgrading or adopting'")
    for name in POINTERS:
        path = L.root / name
        if path.exists() and "AGENTS.md" not in read(path):
            warn(f"{name} doesn't point to AGENTS.md, so a harness that reads {name} misses the rules")


def check_team(L):
    """Every role runs on a model the team file defines, and every model on a runner it defines."""
    path = L.wf / "team/README.md"
    text, rel = read(path), L.rel(path)
    if not text:
        return
    models = {r[0]: r for r in table(section(text, "## Models") or "") if r[0]}
    runners = set(re.findall(r"^- \*\*([\w.-]+):\*\*", section(text, "## Runners") or "", re.M))
    for name, row in models.items():
        if name in ROLE_MODELS:
            err(f"{rel}: a model can't be called '{name}'; that word means something else under 'Roles'")
        runner = row[2] if len(row) > 2 else ""
        if runner != "subagent" and runner not in runners:
            err(f"{rel}: model {name} runs with '{runner}', which is neither 'subagent' nor a name under 'Runners'")
    roles = {r[0]: (r[1] if len(r) > 1 else "") for r in table(section(text, "## Roles") or "")}
    for role in ROLES:
        if role not in roles:
            err(f"{rel}: no row for {role} under 'Roles'")
        elif roles[role] not in models and roles[role] not in ROLE_MODELS:
            err(f"{rel}: {role} runs on '{roles[role]}', which is neither a name under 'Models', 'session' nor 'pick'")
    if "pick" in roles.values() and not (section(text, "## Picking a model") or "").strip():
        err(f"{rel}: a role is set to 'pick', but no '## Picking a model' section says how")


def fast_limits(text):
    """The fast lane's limits from workflow/team/fast-lane.md, as ((lines, files), problems)."""
    c, problems = json_block(text, "## Limits", "the limits block")
    if c is not None:
        problems = key_problems(c, {"max_lines", "max_files"}, "the limits block")
        problems += [f"the limits block's '{k}' must be a whole number above zero" for k in ("max_lines", "max_files")
                     if k in c and not (type(c[k]) is int and c[k] > 0)]
    return (None if problems else (c["max_lines"], c["max_files"])), problems


def check_fast_lane(L):
    path = L.wf / "team/fast-lane.md"
    if path.exists():
        for problem in fast_limits(read(path))[1]:
            err(f"{L.rel(path)}: {problem}, so there is no fast lane")


def layout_projects(L):
    """Project folders named in the umbrella's Layout table."""
    return re.findall(r"^\|\s*`([^`/]+)/`\s*\|", read(L.root / "AGENTS.md"), re.M)


def check_gitignore(L, projects):
    lines = [l.strip() for l in read(L.root / ".gitignore").splitlines()]
    if L.mode == "single":
        if ".worktrees" not in [l.strip("/") for l in lines]:
            err(".gitignore: no '.worktrees/' line, so worktrees would show up as untracked files")
        return
    if "/*" not in lines:
        err(".gitignore: no '/*' line, so it isn't an allow-list and project folders aren't ignored by default")
    for entry in UMBRELLA_ALLOW:
        if f"!/{entry}" not in lines:
            err(f".gitignore: '!/{entry}' missing, so {entry} isn't tracked")
    for folder in projects:
        if f"!/{folder}/" in lines or f"!/{folder}" in lines:
            err(f".gitignore: project folder {folder}/ is allow-listed; projects are their own repos")
    for path in sorted(L.root.iterdir()):
        name = path.name + ("/" if path.is_dir() else "")
        if (path.name not in projects + [".git", ".worktrees", ".DS_Store"]
                and f"!/{name}" not in lines and f"!/{path.name}" not in lines):
            warn(f".gitignore: {name} sits at the umbrella's root but isn't allow-listed, so it isn't tracked")


def numbered(L, subs, pattern):
    """Each number mapped to the file names carrying it, across every checkout."""
    names = {}
    for base in L.checkouts():
        for sub in subs:
            for path in (base / sub).glob(pattern):
                names.setdefault(re.match(r"\d+", path.name).group(0), set()).add(path.name)
    return names


def branch_files(L):
    """Single mode: the specs and decisions on spec and meta branches not merged into HEAD, as (path under workflow/, branch).

    A spec branch that was pushed and lost its worktree, or a teammate's after a fetch, holds numbers
    no checkout here shows. One git call per branch, so only the branches the workflow itself names.
    """
    if L.root not in branches:
        branches[L.root] = []
        refs = git(L.root, "for-each-ref", "--no-merged", "HEAD", "--format=%(refname:short)",
                   "refs/heads/spec", "refs/heads/meta", "refs/remotes/*/spec/*", "refs/remotes/*/meta/*")
        for ref in refs.split() if L.mode == "single" else []:
            names = git(L.root, "ls-tree", "-r", "--name-only", ref, "--", "workflow/specs", "workflow/decisions")
            branches[L.root] += [(name[len("workflow/"):], ref) for name in names.splitlines()]
    return branches[L.root]


def on_branches(L, subs, pattern):
    """The same numbers as `numbered`, on those branches: number -> {file name: branch}."""
    found = {}
    for path, ref in branch_files(L):
        folder, _, name = path.rpartition("/")
        if folder in subs and fnmatch.fnmatchcase(name, pattern):
            found.setdefault(re.match(r"\d+", name).group(0), {}).setdefault(name, ref)
    return found


def check_numbers(L, what, subs, pattern):
    """A number used once across every checkout is an error to fix now; one another branch also uses will clash when it merges."""
    here = numbered(L, subs, pattern)
    for num, names in sorted(here.items()):
        if len(names) > 1:
            err(f"{what} {num} used twice ({', '.join(sorted(names))})")
    for num, names in sorted(on_branches(L, subs, pattern).items()):
        for name, ref in sorted(names.items()):
            if num in here and name not in here[num]:
                warn(f"{what} {num} is also {name} on branch {ref}; renumber one of them before that branch merges")


def next_number(L, subs, pattern):
    used = set(numbered(L, subs, pattern)) | set(on_branches(L, subs, pattern))
    return f"{max([int(n) for n in used] + [0]) + 1:04d}"


def check_decisions(L):
    """Numbers used once (open branches included), every record indexed. Returns number -> scope."""
    check_numbers(L, "decisions:", ["decisions"], "[0-9][0-9][0-9][0-9]-*.md")
    folder = L.wf / "decisions"
    index = read(folder / "README.md")
    linked = set(re.findall(r"\]\((\d{4}-[^)]+\.md)\)", index))
    scopes = {}
    for path in sorted(folder.glob("[0-9][0-9][0-9][0-9]-*.md")):
        m = re.search(r"^- \*\*Scope:\*\* *(.+)$", read(path), re.M)
        scopes[path.name[:4]] = m.group(1).strip() if m else None
        if L.mode == "umbrella" and not m:
            err(f"{L.prefix}decisions/{path.name}: no Scope line")
        if path.name not in linked:
            err(f"{L.prefix}decisions/README.md: index doesn't list {path.name}")
    for name in sorted(linked):
        if not (folder / name).exists():
            err(f"{L.prefix}decisions/README.md: index links {name}, which doesn't exist")
    return scopes


def exception_items(text):
    """Each entry under a project file's exceptions heading, with the decision numbers it cites ('None' skipped).

    An entry is a bullet of any kind with the lines it wraps onto, or a table row: an exception written
    in a shape this didn't expect must not pass for no exception at all.
    """
    body = section(text, EXCEPTIONS) or ""
    items, current = [" ".join(row) for row in table(body)], None
    for line in body.splitlines():
        m = re.match(r"\s*(?:[-*+]|\d+[.)])\s+(.*)", line)
        if m:
            current = len(items)
            items.append(m.group(1))
        elif line.strip() and current is not None and not line.lstrip().startswith("|"):
            items[current] += " " + line.strip()
        else:
            current = None
    for item in items:
        if item.strip().rstrip(".").lower() not in ("none", "none yet"):
            yield item, [a or b or c for a, b, c in re.findall(CITES, item)]


def cited_exceptions(text):
    return {n for _, nums in exception_items(text) for n in nums}


def glob_list(text, heading, key, what):
    """A list of globs a project file keeps in a section's ```json block, as (globs, problems); a section without the block lists none."""
    if not re.search(r"^```json", section(text, heading) or "", re.M):
        return [], []
    c, problems = json_block(text, heading, what)
    if c is not None:
        problems = key_problems(c, {key}, what)
        if not problems and not (isinstance(c[key], list) and all(isinstance(g, str) and g.strip() for g in c[key])):
            problems = [f"{what}'s '{key}' must be a list of globs"]
    return ([] if problems else c[key]), problems


def never_fast(text):
    """The globs a project file lists as never fast; no globs means no fast lane there."""
    return glob_list(text, "## Fast lane", "never_fast", "the fast-lane block")


def built_docs(text):
    """The globs a project file lists as docs the build reads (a docs site's pages, a content folder): source, to --docs."""
    return glob_list(text, "## Checking changes", "built_docs", "the built-docs block")


def check_project_file(L, label, path, decisions):
    text, rel = read(path), L.rel(path)
    for heading, shown in [("## Commands", "## Commands"), (STANDARD_CHECKS, "**Standard checks**"),
                           ("## Checking changes", "## Checking changes"), (EXCEPTIONS, "## Exceptions to the rules")]:
        if not re.search(heading, text):
            err(f"{rel}: no '{shown}' (keep the template's headings and bold labels; fill in what follows them)")
    if UNFILLED_COMMANDS in text:
        warn(f"{rel}: commands table not filled in")
    if UNFILLED_CHECKS in text:
        warn(f"{rel}: standard checks not filled in")
    globs, problems = never_fast(text)
    for problem in problems:
        err(f"{rel}: {problem}")
    if not globs and not problems:
        warn(f"{rel}: no never-fast paths, so the fast lane is off here")
    for problem in built_docs(text)[1]:
        err(f"{rel}: {problem}")
    code = L.root if L.mode == "single" else L.root / label
    for g in globs:
        if not g.endswith("/") and not re.search(r"[*?\[]", g) and (code / g).is_dir():
            warn(f"{rel}: never-fast path '{g}' is a folder; write '{g}/', or it covers nothing inside it")
    for item, nums in exception_items(text):
        if not nums and re.match(r"none\b", item, re.I):
            err(f"{rel}: exception without a decision record: {item[:80]} (write a plain '- None.' while there are none)")
        elif not nums:
            err(f"{rel}: exception without a decision record: {item[:80]}")
        for n in nums:
            if n not in decisions:
                err(f"{rel}: exception cites decision {n}, which doesn't exist")
            elif L.mode == "umbrella" and decisions[n] != label:
                warn(f"{rel}: exception cites decision {n}, scoped '{decisions[n]}' rather than '{label}'")


def check_projects(L, projects, decisions):
    files = L.project_files()
    if L.mode == "umbrella":
        for folder in projects:
            if folder not in files:
                err(f"{L.prefix}projects/{folder}.md missing for {folder}/ in AGENTS.md's Layout table")
            if not (L.root / folder).is_dir():
                warn(f"{folder}/ is in the Layout table but not on disk (not cloned yet?)")
        for stem in sorted(set(files) - set(projects)):
            warn(f"{L.prefix}projects/{stem}.md has no row in AGENTS.md's Layout table")
    for label, path in files.items():
        check_project_file(L, label, path, decisions)


def check_specs(L):
    """Numbers used once across workflow/specs/ and workflow/specs/done/ (open branches included); done specs carry the banner."""
    check_numbers(L, "specs: number", ["specs", "specs/done"], "[0-9]*.md")
    unbannered = set()
    for base in L.checkouts():
        for path in (base / "specs/done").glob("[0-9]*.md"):
            if "frozen record" not in read(path).lower():
                unbannered.add(f"{L.prefix}specs/done/{path.name}")
    for rel in sorted(unbannered):
        warn(f"{rel}: no frozen-record banner")


def summary_line(text, label):
    """What a spec's Summary says on one of its lines, or None if the line isn't there."""
    m = re.search(rf"^- \*\*{label}:\*\*(.*)$", section(text, "## Summary") or "", re.M)
    return m.group(1).strip() if m else None


def summary(text):
    """Problems with a spec's Summary, which the user approves from: the section is there, with every line filled in."""
    if section(text, "## Summary") is None:
        return ["no '## Summary' section"]
    problems = []
    for label in SUMMARY:
        line = summary_line(text, label)
        if line is None:
            problems.append(f"the Summary has no '**{label}:**' line")
        elif not line or line.startswith("…"):
            problems.append(f"the Summary's '{label}' isn't filled in")
    return problems


def check_contracts(L, projects):
    """Every open spec's Contract parses and its Summary is filled in (a draft is warned, anything later is an error),
    and the Contract holds once approved: its dependencies are finished before it runs, each exception's record exists,
    the project file lists it and the Summary names it, in the umbrella its project exists, and no two running specs
    of one project own the same file.

    Returns each spec number's status, and the running specs as name -> (project, owned, status, depends_on, checkout).
    """
    specs, state = [], {}
    for base in L.checkouts():
        for sub in ["specs", "specs/done"]:
            for path in sorted((base / sub).glob("[0-9]*.md")):
                text = read(path)
                m = re.search(r"^- \*\*Status:\*\* *(\w+)", text, re.M)
                status = m and m.group(1)
                if sub == "specs/done":
                    status = "dropped" if status == "dropped" else "done"
                elif status not in STATUSES:
                    err(f"{L.rel(path)}: Status is '{status or 'missing'}', not one of {', '.join(sorted(STATUSES))}")
                elif status in CLOSED:
                    err(f"{L.rel(path)}: Status is {status}, so move it to {L.prefix}specs/done/")
                if state.get(path.name[:4]) not in CLOSED:
                    state[path.name[:4]] = status
                if sub == "specs":
                    specs.append((base, path, text, status))
    running = {}
    for base, path, text, status in specs:
        rel = L.rel(path)
        c, problems = contract(text, L.mode)
        for problem in problems + summary(text):
            (warn if status == "draft" else err)(f"{rel}: {problem}")
        if not c or status == "draft":
            continue
        project = c.get("project")
        if L.mode == "umbrella" and project != "meta" and project not in projects:
            err(f"{rel}: the Contract's project '{project}' is neither 'meta' nor a project in AGENTS.md's Layout table")
        for dep in c["depends_on"]:
            if dep not in state or dep == path.name[:4]:
                err(f"{rel}: depends on {dep}, which isn't another spec")
            elif state[dep] == "dropped":
                err(f"{rel}: depends on {dep}, which was dropped")
            elif status in RUNNING and state[dep] not in ("done", "ready"):
                err(f"{rel}: is {status}, but the spec it depends on, {dep}, is {state[dep] or 'without a status'}, not done")
        if L.mode == "umbrella":
            decisions, project_file = L.wf / "decisions", L.wf / "projects" / f"{project}.md"
        else:
            decisions, project_file = base / "decisions", base / "PROJECT.md"
        listed = cited_exceptions(read(project_file))
        named = re.findall(r"\d+", summary_line(text, "Worth a look") or "")
        for n in c["exceptions"]:
            if not list(decisions.glob(f"{n}-*.md")):
                err(f"{rel}: exception {n} has no decision record; write it before the build")
            elif project != "meta" and n not in listed:
                err(f"{rel}: exception {n} isn't listed under 'Exceptions to the rules' in {L.rel(project_file)}")
            if n not in named:
                err(f"{rel}: exception {n} isn't named on the Summary's 'Worth a look' line, where the user would see it")
        if status in RUNNING:
            running[path.stem] = (project, c["owned"], status, c["depends_on"], base)
    for (a, A), (b, B) in itertools.combinations(sorted(running.items()), 2):
        shared = [x for x in A[1] if any(owns(x, y) or owns(y, x) for y in B[1])]
        # a spec built on a ready one's branch, and saying so, is the one way two running specs may share a file
        stacked = (A[2] == "ready" and a[:4] in B[3]) or (B[2] == "ready" and b[:4] in A[3])
        if A[0] == B[0] and shared and not stacked:
            err(f"specs: {a} and {b} are both running and both own {', '.join(shared)}; run them in sequence")
    return state, running


def check_worktrees(L, state, running):
    """A running spec lives in a worktree, and a worktree whose spec is closed is left over: both get stale quietly."""
    home = L.root / ".worktrees"
    for name, (project, _, status, _, base) in sorted(running.items()):
        if L.mode == "single" and base == L.wf:
            warn(f"{L.prefix}specs/{name}.md: is {status}, but sits in the main checkout; a running spec lives in its worktree")
        elif L.mode == "umbrella" and project != "meta" and not (home / str(project) / name).is_dir():
            warn(f"{L.prefix}specs/{name}.md: is {status}, but has no worktree at .worktrees/{project}/{name}")
    for wt in sorted(home.glob("[0-9][0-9][0-9][0-9]-*" if L.mode == "single" else "*/[0-9][0-9][0-9][0-9]-*")):
        closed_here = L.mode == "umbrella" or list((L.wf / "specs/done").glob(f"{wt.name[:4]}-*.md"))
        if wt.is_dir() and state.get(wt.name[:4]) in CLOSED and closed_here:
            warn(f"{L.rel(wt)}: spec {wt.name[:4]} is {state[wt.name[:4]]}; remove the worktree it left behind")


def standard_commands(text):
    """Commands from the '**Standard checks**' line through to the next '## ' heading."""
    m = re.search(STANDARD_CHECKS + r"(.*?)(?=^## |\Z)", text, re.S | re.M)
    if not m:
        return []
    block = m.group(1)
    cmds = re.findall(r"`([^`\n]{3,})`", re.sub(r"```.*?```", "", block, flags=re.S))
    for fence in re.findall(r"```[^\n]*\n(.*?)```", block, re.S):
        cmds += [l.strip() for l in fence.splitlines() if len(l.strip()) >= 3 and not l.strip().startswith("#")]
    return cmds


def code_spans(text):
    """(offset, text) of each fenced block and inline code span: where a command is written as a command."""
    spans = [(m.start(1), m.group(1)) for m in re.finditer(r"```[^\n]*\n(.*?)```", text, re.S)]
    inline = re.sub(r"```.*?```", lambda m: " " * len(m.group(0)), text, flags=re.S)
    return spans + [(m.start(1), m.group(1)) for m in re.finditer(r"`([^`\n]+)`", inline)]


def check_leaks(L, projects):
    """Umbrella: shared files must not name one project's folder, commands or tools."""
    shared = [L.wf / "specs/TEMPLATE.md", L.wf / "decisions/README.md", L.wf / "projects/TEMPLATE.md"]
    shared += sorted((L.wf / "team").glob("*.md"))
    for folder in projects:
        # (pattern, label, only where written as code)
        needles = [(re.compile(rf"(?<![\w<./-]){re.escape(folder)}/"), f"'{folder}/'", False)]
        project_text = read(L.wf / "projects" / f"{folder}.md")
        for cmd in standard_commands(project_text):
            # a doc's name isn't a command, and the team's own files run git: neither is one project's tooling
            if cmd.split()[:1] == ["git"] or (" " not in cmd and cmd.lower().endswith(DOCS)):
                continue
            # a one-word command ('make', 'just') is an English word too, so it only counts written as code
            needles.append((re.compile(rf"(?<![\w-]){re.escape(cmd)}(?![\w-])"), f"'{cmd}'", re.fullmatch(r"[A-Za-z]+", cmd) is not None))
        own = {"slop_check.py", "slop_guard.py"}
        for tool in sorted(set(re.findall(r"tools/([\w.-]+\.\w+)", project_text)) - own):
            needles.append((re.compile(rf"tools/{re.escape(tool)}"), f"tool 'tools/{tool}'", False))
        for path in shared:
            text = read(path)
            for rx, label, as_code in needles:
                for start, span in code_spans(text) if as_code else [(0, text)]:
                    for m in rx.finditer(span):
                        line = text.count("\n", 0, start + m.start()) + 1
                        err(f"{L.rel(path)}:{line}: names {folder}'s {label}; shared files point to the project file instead")


def check_leftovers(L):
    meta = [L.root / "AGENTS.md"] + sorted(L.wf.glob("*.md")) + sorted((L.wf / "decisions").glob("*.md"))
    meta += sorted((L.wf / "projects").glob("*.md")) if L.mode == "umbrella" else []
    meta += sorted((L.wf / "team").glob("*.md")) + [L.wf / "specs/TEMPLATE.md"]
    for path in dict.fromkeys(meta):
        text = read(path)
        if re.search(r"\{\{(?:[A-Z][A-Z_0-9]*|[#/](?:umbrella|single))\}\}", text):
            err(f"{L.rel(path)}: unrendered template placeholder")
        if re.search(r"TODO\((?:slop|umbrella|workflow)\)", text):
            warn(f"{L.rel(path)}: TODO left to fill in")


def check_repos(L, projects):
    """Umbrella: warn where a project repo's tracked files mention the umbrella."""
    needles = [str(L.root), "specs/done", "specs/BACKLOG.md"] + [f"projects/{p}.md" for p in projects]
    try:
        needles.append("~/" + str(L.root.relative_to(Path.home())))
    except ValueError:
        pass
    for folder in projects:
        repo = L.root / folder
        if not (repo / ".git").exists():
            continue
        for rel in git(repo, "ls-files").splitlines():
            text = read(repo / rel)
            hit = next((n for n in needles if n in text), None)
            if hit:
                warn(f"{folder}/{rel}: mentions '{hit}'")


def glob_regex(glob):
    """A glob as a regex source: '**/' is zero or more directories, '*' and '?' also cross '/' (over-matching is the safe side)."""
    out, i = [], 0
    while i < len(glob):
        if glob.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif glob[i] == "*":
            out.append(".*")
            i += 2 if glob.startswith("**", i) else 1
        elif glob[i] == "?":
            out.append(".")
            i += 1
        elif glob[i] == "[" and "]" in glob[i + 2:]:
            end = glob.index("]", i + 2)
            out.append("[" + re.sub(r"^!", "^", glob[i + 1:end]).replace("\\", "\\\\") + "]")
            i = end + 1
        else:
            out.append(re.escape(glob[i]))
            i += 1
    return "".join(out)


def matches(name, glob):
    """Whether a never-fast glob covers a path. Case is ignored: some file systems do, and over-matching is the safe side."""
    flags = re.S | re.I
    if glob.endswith("/"):
        return re.fullmatch("(?:.*/)?" + glob_regex(glob.rstrip("/")) + "/.*", name, flags) is not None
    rx = glob_regex(glob)
    return any(re.fullmatch(rx, n, flags) for n in (name, os.path.basename(name)))


def git(cwd, *args):
    """A git command's output, empty if it fails. A check that must tell 'nothing' from 'failed' uses git_z."""
    return subprocess.run(["git", "-C", str(cwd), *args], capture_output=True).stdout.decode("utf-8", "replace")


def git_z(cwd, *args):
    """Output of a git command run with -z, as a list of NUL-separated records (git quotes odd file names otherwise); None if it fails."""
    p = subprocess.run(["git", "-C", str(cwd), *args], capture_output=True)
    return None if p.returncode else [r.decode("utf-8", "surrogateescape") for r in p.stdout.split(b"\0") if r]


def locate(L, worktree, flag):
    """The worktree's path, or None (with an error) if it isn't where this mode keeps worktrees."""
    wt = Path(os.path.expanduser(worktree))
    if not wt.is_absolute() and not wt.exists():
        wt = L.root / wt  # given from the session's folder, but run from inside the worktree
    wt = wt.resolve()
    home = L.root / ".worktrees"
    if L.mode == "umbrella" and wt.parent.parent != home:
        return err(f"{flag}: {worktree} isn't a worktree under .worktrees/<project>/")
    if L.mode == "single" and wt.parent != home:
        return err(f"{flag}: {worktree} isn't a worktree under .worktrees/")
    return wt


def is_ancestor(wt, a, b):
    return subprocess.run(["git", "-C", str(wt), "merge-base", "--is-ancestor", a, b], capture_output=True).returncode == 0


def default_base(wt, spec=None):
    """Where the worktree's own work starts, so committed work counts as much as uncommitted: the latest of
    where its branch left the main checkout's, where git's reflog says the branch was created, and (given
    the spec's path, in single mode) the parent of the commit that added the spec. The last two make a spec
    cut from another spec's unmerged branch measure only itself. Empty if git can't say.
    """
    main = next((l.split(" ", 1)[1] for l in git(wt, "worktree", "list", "--porcelain").splitlines() if l.startswith("HEAD ")), "")
    starts = [git(wt, "merge-base", "HEAD", main).strip()] if main else []
    branch = git(wt, "symbolic-ref", "--quiet", "--short", "HEAD").strip()
    created = git(wt, "reflog", "show", "--format=%H %gs", branch).splitlines()[-1:] if branch else []
    starts += [l.split(" ", 1)[0] for l in created if " branch: Created from " in l]  # an expired reflog starts later: don't trust it
    added = git(wt, "log", "--diff-filter=A", "--format=%H", "--", spec).split() if spec else []
    starts += [git(wt, "rev-parse", "--verify", "--quiet", f"{added[-1]}^").strip()] if added else []
    best = ""
    for start in starts:
        if start and is_ancestor(wt, start, "HEAD") and (not best or is_ancestor(wt, best, start)):
            best = start
    return best


def branch_spec(L, wt):
    """Single mode: the path a spec worktree's spec was first committed at, which dates the start of its work."""
    if L.mode != "single" or not re.match(r"\d{4}-", wt.name):
        return None
    found = sorted(wt.glob(f"workflow/specs/{wt.name[:5]}*.md")) + sorted(wt.glob(f"workflow/specs/done/{wt.name[:5]}*.md"))
    return f"workflow/specs/{found[0].name}" if found else None


def resolve_base(wt, worktree, base, flag, spec=None):
    """The commit a worktree check diffs against, or None with an error: a base git can't read must stop the check, not empty the diff."""
    if base:
        sha = git(wt, "rev-parse", "--verify", "--quiet", base + "^{commit}").strip()
        return sha or err(f"{flag}: --base {base} isn't a commit in {worktree}")
    return default_base(wt, spec) or err(f"{flag}: can't tell where {worktree}'s branch started; pass --base")


def changed_lines(wt, base):
    """Each file the worktree changes against `base`, new files included, mapped to its changed lines
    (None if they can't be counted: a binary, or a folder git lists whole). None if git can't diff at all."""
    tracked = git_z(wt, "diff", "--numstat", "-z", "--no-renames", base)
    untracked = git_z(wt, "ls-files", "-z", "--others", "--exclude-standard")
    if tracked is None or untracked is None:
        return None
    changed = {}
    for record in tracked:
        added, deleted, name = record.split("\t", 2)
        changed[name] = int(added) + int(deleted) if added.isdigit() else None
    for name in untracked:
        path = wt / name
        try:
            data = b"link\n" if path.is_symlink() else path.read_bytes()
        except OSError:
            data = b"\0"
        changed[name] = None if b"\0" in data else len(data.splitlines())
    return changed


def check_fast(L, worktree, base):
    """Measure one fast-lane change: the worktree's diff against the limits and the never-fast paths.

    The limits and the paths are read from the root (the umbrella, or the repo's
    main checkout), so a change can't loosen them for itself.
    """
    wt = locate(L, worktree, "--fast")
    if not wt:
        return
    if L.mode == "umbrella":
        project_file, ignore = L.wf / "projects" / f"{wt.parent.name}.md", set()
    else:
        project_file, ignore = L.wf / "PROJECT.md", {"workflow/CHANGELOG.md"}
    limits, problems = fast_limits(read(L.wf / "team/fast-lane.md"))
    if problems:
        return err(f"--fast: {L.prefix}team/fast-lane.md gives no limits ({'; '.join(problems)}), so there is no fast lane")
    max_lines, max_files = limits
    globs, problems = never_fast(read(project_file))
    if not globs:
        return err(f"--fast: {L.rel(project_file)} lists no never-fast paths{' (' + '; '.join(problems) + ')' if problems else ''}, so the fast lane is off here")
    base = resolve_base(wt, worktree, base, "--fast")
    if not base:
        return
    commits = git(wt, "rev-list", "--count", f"{base}..HEAD").strip()
    if commits not in ("", "0"):
        warn(f"--fast: {worktree} has {commits} commit(s); builders leave their work uncommitted")
    changed = changed_lines(wt, base)
    if changed is None:
        return err(f"--fast: git can't diff {worktree} against {base}")
    for name in ignore:
        changed.pop(name, None)
    for name in sorted(n for n, lines in changed.items() if lines is None):
        err(f"--fast: {name} is a binary file or can't be read; that takes a spec")
        del changed[name]
    if not changed and not errors:
        return err(f"--fast: no changes against {base} in {worktree}")
    total = sum(changed.values())
    if total > max_lines:
        err(f"--fast: {total} changed lines, over the limit of {max_lines}; this takes a spec")
    if len(changed) > max_files:
        err(f"--fast: {len(changed)} files changed, over the limit of {max_files}; this takes a spec")
    for name in sorted(changed):
        if L.mode == "single" and (name == "AGENTS.md" or name.startswith("workflow/")):
            err(f"--fast: {name} is part of the workflow itself; that takes a spec")
        hit = next((g for g in globs if matches(name, g)), None)
        if hit:
            err(f"--fast: {name} matches the never-fast path '{hit}'; this takes a spec")
    print(f"fast: {total} changed line(s) in {len(changed)} file(s); limits {max_lines} and {max_files}")


def contract(text, mode):
    """A spec's Contract block as (fields, problems); fields is None unless there are no problems.

    Every field is required and no other is allowed, so a typo can't drop a rule silently.
    """
    c, problems = json_block(text, "## Contract", "the Contract")
    if c is None:
        return None, problems
    problems = key_problems(c, set(CONTRACT) | ({"project"} if mode == "umbrella" else set()), "the Contract")
    problems += [f"the Contract's '{k}' must be a list of strings" for k in CONTRACT
                 if k in c and not (isinstance(c[k], list) and all(isinstance(v, str) for v in c[k]))]
    if "project" in c and not isinstance(c["project"], str):
        problems.append("the Contract's 'project' must be a string")
    if problems:
        return None, problems
    if c.get("project") == "…" or "…" in c["owned"]:
        return None, ["the Contract isn't filled in"]
    for k in ["depends_on", "exceptions"]:
        problems += [f"the Contract's '{k}' entry '{v}' isn't a four-digit number" for v in c[k] if not re.fullmatch(r"\d{4}", v)]
    for p in c["owned"]:
        if not p.strip() or p.startswith(("./", "/")) or ".." in p.split("/") or re.search(r"[*?\[]", p):
            problems.append(f"the Contract's 'owned' path '{p}' isn't plain: write it from the root, without ./, /, .. or globs")
    problems += [f"the Contract's 'owned' lists '{p}' twice" for p in sorted(set(c["owned"])) if c["owned"].count(p) > 1]
    if not c["owned"]:
        problems.append("the Contract's 'owned' lists no paths")
    return (None if problems else c), problems


def owns(path, name):
    """A path owns itself; a path ending in '/' owns everything under it."""
    return name == path or (path.endswith("/") and name.startswith(path))


def fixed_part(text):
    """A spec without what the coordinator adds after approval: the Status, Branch and Verified lines, and the
    banner a closed spec gets under its title. Blank lines don't count, so the banner's spacing doesn't either."""
    text = re.sub(r"^(?:- \*\*(?:Status|Branch|Verified):\*\*|> \*\*Frozen record\.\*\*).*\n", "", text, flags=re.M)
    return re.sub(r"\n{2,}", "\n", text)


def committed_spec(L, repo, spec):
    """The spec as approved: the umbrella's HEAD, or in single mode the commit that first added it to the branch."""
    if L.mode == "umbrella":
        return git(repo, "show", f"HEAD:{spec}")
    added = git(repo, "log", "--diff-filter=A", "--format=%H", "--", spec).split()
    return git(repo, "show", f"{added[-1]}:{spec}") if added else ""


def open_spec(L, wt, worktree, flag):
    """The spec a worktree builds, as (its path, its text as committed), or None with an error.

    The committed text is the one to trust (in the umbrella, or as the commit that first added it to the
    spec branch), so nobody working in the worktree can widen it; any other edit to its fixed part is an error.
    """
    num = re.match(r"\d{4}-", wt.name)
    if not num:
        return err(f"{flag}: {worktree} isn't a spec's worktree (NNNN-slug)")
    repo, specs = (L.root if L.mode == "umbrella" else wt), "workflow/specs"
    found, spec = sorted((repo / specs).glob(f"{num.group(0)}*.md")), None
    if not found and L.mode == "single":  # closed on its branch: the docs are committed, and a review round may still follow
        found = sorted((repo / specs / "done").glob(f"{num.group(0)}*.md"))
        spec = found and f"{specs}/done/{found[0].name}"
    if not found:
        return err(f"{flag}: no spec {num.group(0)[:4]} in {repo / specs}")
    first = f"{specs}/{found[0].name}"  # where it was approved, whatever became of it since
    spec = spec or first
    current, committed = read(repo / spec), committed_spec(L, repo, first)
    if not committed:
        warn(f"{flag}: {spec} isn't committed, so its working copy's Contract is used as it stands")
        committed = current
    elif fixed_part(current) != fixed_part(committed):
        err(f"{flag}: {spec} changed since it was committed; only its Status, Branch and Verified lines may")
    return spec, committed


def check_owned(L, worktree, base):
    """Check that a spec's build changes only the files the spec owns."""
    wt = locate(L, worktree, "--owned")
    found = wt and open_spec(L, wt, worktree, "--owned")
    if not found:
        return
    spec, committed = found
    c, problems = contract(committed, L.mode)
    for problem in problems:
        err(f"--owned: {spec}: {problem}")
    if not c:
        return
    if L.mode == "umbrella" and c["project"] != wt.parent.name:
        err(f"--owned: {spec} is for project '{c['project']}', but {worktree} is under .worktrees/{wt.parent.name}/")
    paths = c["owned"]
    status = re.search(r"^- \*\*Status:\*\* *(\w+)", read((L.root if L.mode == "umbrella" else wt) / spec), re.M)
    if not base and ("/done/" in spec or (status and status.group(1) == "ready")):
        return err(f"--owned: {spec} has its docs committed on top of the build, which it doesn't own; "
                   "for a review round after that, pass --base HEAD to measure what changed since the last commit")
    base = resolve_base(wt, worktree, base, "--owned", branch_spec(L, wt))
    if not base:
        return
    changed = changed_lines(wt, base)
    if changed is None:
        return err(f"--owned: git can't diff {worktree} against {base}")
    changed.pop(spec, None)
    if not changed:
        return err(f"--owned: no changes against {base} in {worktree}")
    for name in sorted(changed):
        if not any(owns(p, name) for p in paths):
            err(f"--owned: {name} changed, but {spec} doesn't own it")
    print(f"owned: {len(changed)} changed file(s); {spec} owns {len(paths)} path(s)")


def check_docs(L, worktree):
    """Check the documenter's pass: what the worktree changes on top of the committed build.

    The build was reviewed and checked before it was committed; this is what nobody has looked at since.
    A doc can't break a check, so docs pass; anything else (a comment in a source file, or a doc the project
    file lists under 'built_docs' because the build reads it) is listed, and the standard checks run again.
    That list is read from the root, like the fast lane's, so the pass can't shorten it for itself.
    The workflow's own machinery isn't the documenter's to change.
    """
    wt = locate(L, worktree, "--docs")
    found = wt and open_spec(L, wt, worktree, "--docs")
    if not found:
        return
    spec = found[0]
    base = default_base(wt, branch_spec(L, wt))
    built = git(wt, "rev-list", "--count", f"{base}..HEAD").strip() if base else ""
    if not built.isdigit() or int(built) < (2 if L.mode == "single" else 1):
        return err(f"--docs: the build isn't committed in {worktree}; commit it once it passes review, before the documenter runs")
    changed = changed_lines(wt, "HEAD")
    if changed is None:
        return err(f"--docs: git can't diff {worktree} against HEAD")
    changed.pop(spec, None)
    record = ("workflow/PROJECT.md", "workflow/CHANGELOG.md", "workflow/decisions/")
    project_file = L.wf / "projects" / f"{wt.parent.name}.md" if L.mode == "umbrella" else L.wf / "PROJECT.md"
    site = built_docs(read(project_file))[0]
    source = []
    for name in sorted(changed):
        if L.mode == "single" and name.startswith("workflow/"):
            if not name.startswith(record):
                err(f"--docs: {name} is part of the workflow itself; the documenter doesn't change it")
        elif not name.lower().endswith(DOCS) or any(matches(name, g) for g in site):
            source.append(name)
    if source:
        warn(f"--docs: {len(source)} file(s) outside the docs changed ({', '.join(source)}); "
             "the checker runs the standard checks again before the commit")
    print(f"docs: {len(changed)} changed file(s), {len(source)} outside the docs")


def check_fast_streak(L):
    counts = {}
    pattern = r"^- (\d{4}-\d{2}-\d{2}) · (?:\[([^\]]+)\] · )?fast ·"
    for key in re.findall(pattern, read(L.wf / "CHANGELOG.md"), re.M):
        counts[key] = counts.get(key, 0) + 1
    for (date, tag), n in sorted(counts.items()):
        if n > 3:
            where = f" to {tag}" if tag else ""
            warn(f"{L.prefix}CHANGELOG.md: {n} fast changes{where} on {date}; that much work in one place is usually a spec")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("root", help="the umbrella folder, or the repo root")
    p.add_argument("--mode", choices=["umbrella", "single"], help="override the detected mode")
    p.add_argument("--repos", action="store_true", help="umbrella: also scan project repos for mentions of the umbrella")
    p.add_argument("--fast", metavar="WORKTREE", help="measure one fast-lane change instead of checking the structure")
    p.add_argument("--owned", metavar="WORKTREE", help="check that a spec's build changes only the files the spec owns")
    p.add_argument("--docs", metavar="WORKTREE", help="check what the documenter changed on top of the committed build")
    p.add_argument("--base-of", metavar="WORKTREE", help="print the commit --fast and --owned diff the worktree against by default")
    p.add_argument("--base", help="with --fast or --owned: the commit to diff against (default: where the worktree's own work starts)")
    p.add_argument("--next", action="store_true", help="print the next free spec and decision numbers")
    args = p.parse_args()
    root = Path(os.path.expanduser(args.root)).resolve()
    on_worktree = args.fast or args.owned or args.docs or args.base_of
    if on_worktree:
        root = session_root(root)

    mode = args.mode or detect_mode(root)
    if mode is None:
        print(f"ERROR can't tell which mode {root} is in: no version line in AGENTS.md, no workflow/PROJECT.md, no workflow/projects/. Pass --mode.")
        return 1
    L = Layout(root, mode)

    if args.base_of:
        wt = locate(L, args.base_of, "--base-of")
        base = wt and resolve_base(wt, args.base_of, None, "--base-of", branch_spec(L, wt))
        if base:
            print(base)
    elif args.fast:
        check_fast(L, args.fast, args.base)
    elif args.owned:
        check_owned(L, args.owned, args.base)
    elif args.docs:
        check_docs(L, args.docs)
    elif args.next:
        print(f"next: spec {next_number(L, ['specs', 'specs/done'], '[0-9]*.md')}, "
              f"decision {next_number(L, ['decisions'], '[0-9][0-9][0-9][0-9]-*.md')}")
    else:
        check_required(L)
        check_rules_file(L)
        check_team(L)
        check_fast_lane(L)
        projects = layout_projects(L) if mode == "umbrella" else []
        check_gitignore(L, projects)
        check_projects(L, projects, check_decisions(L))
        check_specs(L)
        check_worktrees(L, *check_contracts(L, projects))
        check_fast_streak(L)
        if mode == "umbrella":
            check_leaks(L, projects)
            if args.repos:
                check_repos(L, projects)
        check_leftovers(L)

    out = sys.stderr if args.base_of else sys.stdout  # --base-of is read by $(…): nothing but the commit goes to stdout
    for line in errors:
        print(f"ERROR {line}", file=out)
    for line in warns:
        print(f"WARN  {line}", file=out)
    if not (on_worktree or args.next):
        extra = f"; projects: {', '.join(projects) or 'none'}" if mode == "umbrella" else ""
        print(f"{mode}: {len(errors)} error(s), {len(warns)} warning(s){extra}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
