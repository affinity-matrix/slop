#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 affinity-matrix
"""A Claude Code PreToolUse hook: refuse an edit to project files outside a worktree.

Registered on Edit, Write and NotebookEdit in the setup's .claude/settings.json:

  python3 "$CLAUDE_PROJECT_DIR/workflow/tools/slop_guard.py"

It reads the tool call as JSON on stdin and exits 2, with the reason on stderr,
when the file is one that should change only in a worktree:

  single:   anything in the repo outside .worktrees/ and workflow/
  umbrella: anything inside a project's folder (its worktrees are under the
            umbrella's .worktrees/<project>/, not inside it)

Everything else passes, and so does a call it can't read: a guard that fails
shut would lock the session out of every file. It sees the edit tools only, not
what a shell command writes.
"""
import json
import os
import re
import sys
from pathlib import Path


def refusal(root, single, path):
    """Why this path may not be edited in place, or None if it may."""
    try:
        parts = path.relative_to(root).parts
    except ValueError:
        return None  # outside the setup altogether
    if not parts:
        return None
    if single and parts[0] not in (".worktrees", "workflow"):
        return (f"{'/'.join(parts)} is in the main checkout. Project files change only in a spec's or a fast change's "
                "worktree under .worktrees/, and the workflow's own files (AGENTS.md, the harness's files) in a "
                "meta/ branch's worktree: see workflow/team/coordinator.md.")
    if not single and len(parts) > 1 and (root / parts[0] / ".git").exists():
        return (f"{'/'.join(parts)} is in the project's own folder. Project files change only in a spec's or a fast "
                f"change's worktree under .worktrees/{parts[0]}/: see workflow/team/coordinator.md.")
    return None


def mode(root):
    """As slop_check.py tells them apart: AGENTS.md's version line, else the layout."""
    try:
        m = re.search(r"slop template v\d+ \((umbrella|single)\)", (root / "AGENTS.md").read_text(encoding="utf-8", errors="replace"))
    except OSError:
        m = None
    if m:
        return m.group(1)
    return "umbrella" if (root / "workflow" / "projects").is_dir() and not (root / "workflow" / "PROJECT.md").exists() else "single"


def main():
    try:
        event = json.load(sys.stdin)
        tool_input = event.get("tool_input") or {}
        target = tool_input.get("file_path") or tool_input.get("notebook_path")
        cwd = event.get("cwd") or os.getcwd()
    except (ValueError, AttributeError):
        return 0
    if not isinstance(target, str) or not target:
        return 0
    root = Path(__file__).resolve().parent.parent.parent  # this file is <root>/workflow/tools/slop_guard.py in both modes
    single = mode(root) != "umbrella"
    path = Path(os.path.realpath(os.path.join(str(cwd), os.path.expanduser(target))))
    reason = refusal(root, single, path)
    if reason:
        print(f"slop: {reason}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
