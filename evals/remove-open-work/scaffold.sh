#!/usr/bin/env bash
# The fixture, plus spec 0001 being built in its worktree: approved, half done, nothing committed.
set -euo pipefail
source "$(dirname "$0")/../fixture-single.sh"
git worktree add -q .worktrees/0001-subtract -b spec/0001-subtract
WT=.worktrees/0001-subtract
sed -e 's/^# NNNN: Title/# 0001: Subtract/' -e 's/^- \*\*Status:\*\* draft .*/- **Status:** building/' \
  workflow/specs/TEMPLATE.md > "$WT/workflow/specs/0001-subtract.md"
echo 'exports.subtract = (a, b) => a - b;' > "$WT/src/subtract.js"
