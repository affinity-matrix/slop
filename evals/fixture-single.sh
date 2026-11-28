#!/usr/bin/env bash
# Shared by the eval cases' scaffold scripts: a committed single-mode slop setup
# over a tiny Node project, in the current folder. A case's own script sources
# this, then adds what it needs on top.
set -euo pipefail
SLOP_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GIT=(git -c user.name=eval -c user.email=eval@example.com)

git init -q -b main
mkdir -p src test
cat > package.json <<'EOF'
{ "name": "adder", "version": "1.0.0", "scripts": { "test": "node --test 'test/*.test.js'" } }
EOF
cat > src/add.js <<'EOF'
exports.add = (a, b) => a + b;
EOF
cat > test/add.test.js <<'EOF'
const test = require('node:test');
const assert = require('node:assert');
const { add } = require('../src/add');
test('adds two numbers', () => assert.strictEqual(add(2, 3), 5));
EOF
"${GIT[@]}" add -A
"${GIT[@]}" commit -qm "Adder"

python3 "$SLOP_ROOT/skills/slop/scripts/scaffold.py" single . --name Adder \
  --model fast=claude-haiku-5-5 --model strong=claude-opus-5-5 \
  --rule "No secrets in the repo." --thresholds none >/dev/null
printf '@AGENTS.md\n\nUse npm, not pnpm.\n' > CLAUDE.md
python3 - <<'EOF'
# Fill the project file's placeholders enough for the checker, as step 5 would.
import re, pathlib
p = pathlib.Path("workflow/PROJECT.md")
t = p.read_text()
t = t.replace("| `…` | … |", "| `npm test` | runs the tests in `test/` with `node --test` |")
t = re.sub(r"(\*\*Worktree setup\*\* \(.*?\)): …", r"\1: nothing; there are no dependencies.", t)
t = re.sub(r"(\*\*Main checkout:\*\* .*?): …", r"\1: the test script passes `node --test` a glob under `test/`, so it never searches `.worktrees/`.", t)
t = re.sub(r"(\*\*Standard checks\*\* \(.*?\)): …", r"\1: `npm test`.", t)
t = t.replace('"never_fast": []', '"never_fast": ["package.json", "package-lock.json"]')
p.write_text(t)
EOF
"${GIT[@]}" add -A
"${GIT[@]}" commit -qm "Set up slop"
