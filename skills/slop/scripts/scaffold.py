#!/usr/bin/env python3
"""Scaffold a slop workflow into a folder, in one of two modes, or report how one compares with today's templates.

  scaffold.py umbrella ~/Source/acme --name Acme --project web:Website --project api:API
  scaffold.py single   ~/Source/app  --name App --model fast=<model id> --model strong=<model id>
  scaffold.py upgrade  ~/Source/app  [--apply] [--renders <folder>]

umbrella: the target is a folder of separate git repos; it becomes a repo of
          its own holding the shared rules, and ignores the project folders.
single:   the target is one git repo; the workflow travels on each spec's branch.

Either way AGENTS.md goes at the target's root and everything else the workflow
keeps under workflow/.

A file that already exists is never overwritten, the checker included: it is
listed at the end so you can merge it by hand. The one edit to an existing file
is adding '.worktrees/' to a single repo's .gitignore. Nothing is committed and
no repo is initialized.

Nothing is harness-specific unless you pass --harness claude-code, which also
writes CLAUDE.md (a pointer to AGENTS.md), .claude/agents/<role>.md and
workflow/tools/slop_guard.py (an edit-blocking hook, inert until the user has it registered).

The scaffold records what it wrote, and the options it was given, in
workflow/tools/slop.json. A later run in the same folder takes any option it isn't given
from there, so adding one thing doesn't reset the rest. upgrade reads that back, renders today's templates with the
same options and says, file by file, whether the setup's copy is current, was
never edited (--apply replaces those), or is the user's own and needs a merge
by hand (--renders writes today's version of each of those to compare with).
"""
import argparse
import datetime
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TEMPLATES = HERE.parent / "templates"
sys.dont_write_bytecode = True  # importing the checker mustn't leave __pycache__ in the skill
sys.path.insert(0, str(HERE))
from slop_check import ROLE_MODELS, ROLES, TEAM_FILES, VERSION  # noqa: E402  (one source for both scripts)

WF = "workflow/"  # where the workflow's files live, under the umbrella or the repo
MANIFEST = f"{WF}tools/slop.json"
LISTS = {"project", "rule", "model", "role"}  # options given once per item
DEFAULTS = {"thresholds": "90% lines, 90% functions, 90% statements and 85% branches", "fast_lines": 40, "fast_files": 3}
OPTIONS = ["name", "project", "rule", "thresholds", "model", "role", "harness", "fast_lines", "fast_files", "date"]  # what a render depends on
# Folder names the workflow uses itself, or that mean something in a spec ('meta') or a branch name ('spec/', 'fast/').
RESERVED = {"meta", "workflow", "projects", "decisions", "specs", "team", "tools", "spec", "fast", "done"}
READ_ONLY_ROLES = {"reviewer", "checker", "researcher"}
UPGRADE = {  # state -> (what it means, what --apply made of it)
    "current": ("matches today's template", None),
    "replace": ("never edited, and its template has changed: --apply replaces it", "replaced"),
    "missing": ("not there: --apply writes it", "wrote"),
    "edited": ("yours, and its template hasn't changed: nothing to do", None),
    "merge": ("yours, and its template has changed: merge by hand", None),
}


def render(text, mode, values):
    """Keep this mode's {{#mode}}…{{/mode}} blocks, drop the other mode's, then fill {{PLACEHOLDERS}}."""
    other = "single" if mode == "umbrella" else "umbrella"
    text = re.sub(rf"^\{{\{{#{other}\}}\}}\n.*?^\{{\{{/{other}\}}\}}\n", "", text, flags=re.S | re.M)
    text = re.sub(rf"\{{\{{#{other}\}}\}}.*?\{{\{{/{other}\}}\}}", "", text, flags=re.S)
    text = re.sub(rf"^\{{\{{[#/]{mode}\}}\}}\n", "", text, flags=re.M)
    text = re.sub(rf"\{{\{{[#/]{mode}\}}\}}", "", text)
    for key, value in values.items():
        text = text.replace("{{" + key + "}}", value)
    return text


def thresholds_line(thresholds, mode):
    if thresholds.strip().lower() in ("", "none"):
        return ("- **Thresholds:** none yet. Setting them is a change to the rules, made with the user; "
                "once set, lowering them takes a decision record.")
    stricter = " A project may set stricter ones." if mode == "umbrella" else ""
    return f"- **Thresholds:** {thresholds}, enforced by the test command itself.{stricter}"


def agent_file(role, wf, template):
    """A Claude Code agent file: the role's first paragraph as the description, and a body that only points to the team files."""
    paragraphs = [t for t in re.split(r"\n\s*\n", template) if t.strip() and not t.lstrip().startswith("#")]
    description = " ".join(paragraphs[0].split()).replace('"', '\\"')
    lines = ["---", f"name: {role}", f'description: "{description}"']
    if role in READ_ONLY_ROLES:
        # take the edit tools away and keep the rest: an allow-list would also drop web search and any browser tools
        lines.append("disallowedTools: Edit, Write, NotebookEdit")
    lines += ["---", "", f'Read and follow "Every role" in `{wf}team/README.md`, then your role file `{wf}team/{role}.md`.', ""]
    return "\n".join(lines)


def template(name):
    return (TEMPLATES / name).read_text(encoding="utf-8")


def digest(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def build(args, mode):
    """Everything a scaffold with these options writes, rendered: a list of (destination, text). Exits on a bad option."""
    if mode == "single" and args.project:
        sys.exit("--project is for umbrella mode; a single repo has one project file")
    for flag, items in [("--name", [args.name]), ("--rule", args.rule), ("--thresholds", [args.thresholds])]:
        for item in items:
            if "{{" in item or "\n" in item:
                sys.exit(f"{flag} {item!r}: it must be one line, without '{{{{', which the templates use for their own placeholders")
    projects = []
    for item in args.project:
        folder, _, display = item.partition(":")
        if not re.fullmatch(r"[\w.-]+", folder):
            sys.exit(f"--project {item}: the folder name must be a plain name")
        if folder.lower() in RESERVED or folder.startswith("."):
            sys.exit(f"--project {item}: '{folder}' is a name the workflow uses itself; the project's folder needs another")
        if re.search(r"[|\n]|\{\{", display):
            sys.exit(f"--project {item}: the display name goes in a table row, so it can't hold '|', '{{{{' or a line break")
        projects.append((folder, display or folder))

    models = []
    for item in args.model or ["fast=TODO(slop)", "strong=TODO(slop)"]:
        name, _, model_id = item.partition("=")
        if not re.fullmatch(r"[\w.-]+", name) or not model_id or name in ROLE_MODELS:
            sys.exit(f"--model {item}: give NAME=ID, with a plain name other than {' or '.join(sorted(ROLE_MODELS))}")
        if re.search(r"[|`\s]|\{\{", model_id):
            sys.exit(f"--model {item}: the id goes in a table row as code, so it can't hold '|', a backtick, '{{{{' or a space")
        models.append((name, model_id))
    names = [n for n, _ in models]
    roles = {"builder": "pick", "reviewer": names[-1], "checker": names[0],
             "researcher": "session", "documenter": "session"}
    for item in args.role:
        role, _, model = item.partition("=")
        if role not in ROLES or model not in names + sorted(ROLE_MODELS):
            sys.exit(f"--role {item}: give ROLE=MODEL, a role of {', '.join(ROLES)} "
                     f"and a model of {', '.join(names + sorted(ROLE_MODELS))}")
        roles[role] = model

    wf = WF
    umbrella = mode == "umbrella"
    values = {
        "NAME": args.name,
        "DATE": args.date,
        "MODE": mode,
        "VERSION": VERSION,
        "RULES": "\n".join(f"- {r}" for r in args.rule) or "- TODO(slop): the rules a reviewer should block on in any change.",
        "THRESHOLDS_LINE": thresholds_line(args.thresholds, mode),
        "MODEL_ROWS": "\n".join(f"| {n} | `{i}` | subagent |" for n, i in models),
        "FIRST_MODEL": names[0],
        "LAST_MODEL": names[-1],
        **{f"{r.upper()}_MODEL": f"`{m}`" for r, m in roles.items()},
        "FAST_LINES": str(args.fast_lines),
        "FAST_FILES": str(args.fast_files),
        # an umbrella tracks only what its .gitignore allow-lists, so the harness's files are added to it
        "HARNESS_FILES": "!/CLAUDE.md\n!/.claude/\n/.claude/settings.local.json\n" if args.harness == "claude-code" else "",
        "PROJECT_ROWS": "\n".join(f"| `{f}/` | {d} | `{wf}projects/{f}.md` |" for f, d in projects),
        "WF": wf,
        "PROJECT_FILE": f"{wf}projects/<project>.md" if umbrella else f"{wf}PROJECT.md",
        "CHECK": f"python3 {wf}tools/slop_check.py .",
        "SPEC_WT": ".worktrees/<project>/NNNN-slug" if umbrella else ".worktrees/NNNN-slug",
        "FAST_WT": ".worktrees/<project>/<slug>" if umbrella else ".worktrees/<slug>",
        "SPEC_WT_ADD": ("git -C <project> worktree add ../.worktrees/<project>/NNNN-slug -b spec/NNNN-slug" if umbrella
                        else "git worktree add .worktrees/NNNN-slug -b spec/NNNN-slug"),
        "FAST_WT_ADD": ("git -C <project> worktree add ../.worktrees/<project>/<slug> -b fast/<slug>" if umbrella
                         else "git worktree add .worktrees/<slug> -b fast/<slug>"),
    }

    # (template, destination, extra values)
    plan = [
        ("AGENTS.md", "AGENTS.md", {}),
        ("spec.md", f"{wf}specs/TEMPLATE.md", {}),
        ("backlog.md", f"{wf}specs/BACKLOG.md", {}),
        ("changelog.md", f"{wf}CHANGELOG.md", {}),
        ("decisions/README.md", f"{wf}decisions/README.md", {}),
    ]
    plan += [(f"team/{r}.md", f"{wf}team/{r}.md", {}) for r in ["README"] + TEAM_FILES + ROLES]
    if umbrella:
        plan.append(("gitignore.umbrella", ".gitignore", {}))
        plan.append(("project.md", f"{wf}projects/TEMPLATE.md", {"TITLE": "<folder> (<name>)", "THIS": "`<folder>/`"}))
        plan += [("project.md", f"{wf}projects/{f}.md", {"TITLE": f"{f} ({d})", "THIS": f"`{f}/`"}) for f, d in projects]
    else:
        plan.append(("project.md", "workflow/PROJECT.md", {"TITLE": args.name, "THIS": "this project"}))
        plan.append(("gitattributes.single", "workflow/.gitattributes", {}))
    files = [(dest, render(template(name), mode, {**values, **extra})) for name, dest, extra in plan]
    files.append((f"{wf}tools/slop_check.py", (HERE / "slop_check.py").read_text(encoding="utf-8")))
    if args.harness == "claude-code":
        files.append(("CLAUDE.md", "@AGENTS.md\n"))
        files += [(f".claude/agents/{role}.md", agent_file(role, wf, template(f"team/{role}.md"))) for role in ROLES]
        files.append((f"{wf}tools/slop_guard.py", (HERE / "slop_guard.py").read_text(encoding="utf-8")))
    return files


def settle(args, recorded):
    """Fill in each option this run wasn't given: from the options an earlier run recorded in this folder, else
    from the defaults. Returns the names taken from the record. A run that adds one thing to a setup (the
    harness's files, another project) would otherwise record defaults over what the setup was made with,
    and a later upgrade would render the wrong files from them.
    """
    kept = []
    for key in OPTIONS:
        given = getattr(args, key)
        if key == "project" and given and recorded.get(key):  # projects add up: the earlier ones are still there
            folders = {item.partition(":")[0] for item in given}
            setattr(args, key, [item for item in recorded[key] if item.partition(":")[0] not in folders] + given)
        elif given in (None, []) and recorded.get(key) not in (None, []):
            setattr(args, key, recorded[key])
            kept += [key.replace("_", "-")] if key != "date" else []
        elif given is None:
            setattr(args, key, datetime.date.today().isoformat() if key == "date" else DEFAULTS.get(key))
    return kept


def existing_note(dest):
    """Why the scaffold left a file that was already there, and what to do about it."""
    if dest.endswith("tools/slop_check.py"):
        return "differs from this skill's; the upgrade steps replace it"
    if dest == "CLAUDE.md":
        return "not touched; add '@AGENTS.md' at its top by hand"
    if dest.startswith(".claude/agents/"):
        return "not touched; ask before replacing"
    return "not touched; merge by hand"


def upgrade(target, apply, renders):
    """Compare a scaffolded setup with today's templates, using the options and hashes its manifest recorded."""
    path = target / MANIFEST
    if not path.exists():
        sys.exit(f"{target} has no {MANIFEST}: it was set up by hand, or before the scaffold kept one. "
                 "Follow the skill's upgrade steps by hand.")
    manifest = json.loads(path.read_text(encoding="utf-8"))
    print(f"slop {manifest['mode']} setup in {target}, scaffolded from template v{manifest['version']}; this skill is v{VERSION}")
    by_hand = 0
    args = argparse.Namespace(**{key: [] if key in LISTS else None for key in OPTIONS})
    settle(args, manifest["args"])  # an option this skill has gained since the setup was made takes its default
    for dest, text in build(args, manifest["mode"]):
        file, was = target / dest, manifest["files"].get(dest)
        now = file.read_text(encoding="utf-8", errors="replace") if file.exists() else None
        state = ("missing" if now is None else "current" if now == text else "replace" if digest(now) == was
                 else "edited" if digest(text) == was else "merge")
        note, done = UPGRADE[state]
        if apply and done:
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(text, encoding="utf-8")
            state, note = done, "now today's template"
        if apply and state in ("current", "replaced", "wrote"):
            manifest["files"][dest] = digest(text)
        if state == "merge":
            by_hand += 1
            if renders:
                (renders / dest).parent.mkdir(parents=True, exist_ok=True)
                (renders / dest).write_text(text, encoding="utf-8")
        print(f"  {state:9}{dest}  ({note})")
    if apply:
        manifest["version"] = VERSION
        path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    if by_hand:
        where = f"today's versions are under {renders}" if renders else "pass --renders <folder> to get today's versions to compare with"
        print(f"{by_hand} file(s) to merge by hand; {where}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("mode", choices=["umbrella", "single", "upgrade"])
    p.add_argument("target", help="the umbrella folder, or the repo root")
    p.add_argument("--name", help="short name, used as the AGENTS.md title (required to scaffold)")
    p.add_argument("--project", action="append", default=[], metavar="FOLDER:DISPLAY",
                   help="umbrella only, once per project: its folder name and display name")
    p.add_argument("--rule", action="append", default=[], help="a rule for AGENTS.md, once per rule")
    p.add_argument("--thresholds",
                   help="coverage thresholds, or 'none' for a project without coverage tooling "
                        "(default: 90%% lines, functions and statements, 85%% branches)")
    p.add_argument("--model", action="append", default=[], metavar="NAME=ID",
                   help="a model the team uses, cheapest first, once per model: the name the team file "
                        "calls it and the id its harness expects (default: fast and strong, ids left TODO)")
    p.add_argument("--role", action="append", default=[], metavar="ROLE=MODEL",
                   help="the model a role runs on: a --model name, 'session' or 'pick' (default: builder "
                        "pick, reviewer the last model, checker the first, researcher and documenter session)")
    p.add_argument("--harness", choices=["claude-code"],
                   help="also write this harness's own files: a pointer to AGENTS.md and one named agent per role")
    p.add_argument("--fast-lines", type=int, help="the fast lane's limit on changed lines (default: 40)")
    p.add_argument("--fast-files", type=int, help="the fast lane's limit on changed files (default: 3)")
    p.add_argument("--date", help="the date on the changelog's first line (default: today)")
    p.add_argument("--apply", action="store_true", help="upgrade: write the missing files and replace the ones nobody edited")
    p.add_argument("--renders", metavar="FOLDER", help="upgrade: write today's version of each file that needs a hand merge here")
    args = p.parse_args()

    mode = args.mode
    target = Path(args.target).expanduser().resolve()
    if not target.is_dir():
        sys.exit(f"{target} is not a folder")
    if mode == "upgrade":
        return upgrade(target, args.apply, args.renders and Path(args.renders).expanduser().resolve())
    wf = WF
    manifest = target / MANIFEST
    record = json.loads(manifest.read_text(encoding="utf-8")) if manifest.exists() else {"files": {}}
    kept = settle(args, record.get("args", {}))
    if not args.name:
        p.error("--name is required")
    files = build(args, mode)
    if mode == "single":
        top = subprocess.run(["git", "-C", str(target), "rev-parse", "--show-toplevel"], capture_output=True)
        if top.returncode or Path(top.stdout.decode("utf-8", "replace").strip()).resolve() != target:
            sys.exit(f"{target} isn't the root of a git repo, and single mode lives inside one: "
                     "run git init there first, or give the repo's root")
    written, skipped, failed = [], [], []

    def write(dest, text, label=None):
        """Write one file, or note why it couldn't be written and carry on with the rest."""
        path = target / dest
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
        except OSError as e:
            failed.append((dest, e.strerror or str(e)))
            return False
        written.append(label or dest)
        return True

    hashes = {}
    for dest, text in files:
        path = target / dest
        if not path.exists():
            if write(dest, text):
                hashes[dest] = digest(text)
        elif dest.endswith("tools/slop_check.py") and path.read_text(encoding="utf-8", errors="replace") == text:
            skipped.append((dest, "already current"))
        else:
            skipped.append((dest, existing_note(dest)))

    done = f"{wf}specs/done"
    if not (target / done).is_dir() or not any((target / done).iterdir()):
        write(f"{done}/.gitkeep", "")

    if mode == "single":
        ignore = target / ".gitignore"
        lines = ignore.read_text(encoding="utf-8", errors="replace").splitlines() if ignore.exists() else []
        if ".worktrees" not in [l.strip().strip("/") for l in lines]:
            write(".gitignore", "\n".join(lines + [".worktrees/"]) + "\n", ".gitignore (added .worktrees/)")

    if hashes:  # a run that wrote nothing changes nothing, the manifest included
        record.update(version=VERSION, mode=mode, args={k: getattr(args, k) for k in OPTIONS})
        record["files"].update(hashes)
        write(MANIFEST, json.dumps(record, indent=2, sort_keys=True) + "\n")

    print(f"slop {mode} scaffold in {target}")
    if kept:
        print(f"  options not given were taken from {MANIFEST}, as this setup was made: {', '.join(kept)}")
    for dest in written:
        print(f"  wrote   {dest}")
    for dest, note in skipped:
        print(f"  EXISTS  {dest}  ({note})")
    for dest, reason in failed:
        print(f"  FAILED  {dest}  ({reason})")
    if failed:
        print("some files couldn't be written; the rest are in place. Fix the cause and run the scaffold again: it skips what exists.")
        sys.exit(1)
    if args.harness == "claude-code":
        print("the named agents load when the session starts: restart Claude Code before dispatching one by name")
    print(f"next: edit the placeholders in the project file(s) in place, then run: python3 {wf}tools/slop_check.py .")


if __name__ == "__main__":
    main()
