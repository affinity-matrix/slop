#!/usr/bin/env bash
# End-to-end test: scaffold both modes into a temp folder, run the checker,
# then exercise worktrees, number clashes and the fast lane.
#   bash tests/run.sh
. "$(dirname "$0")/lib.sh"

echo "== single =="
S="$TMP/app"; mkdir -p "$S/src"; cd "$S"; $G init -q; echo "console.log(1)" > src/a.js; echo "node_modules/" > .gitignore
expect_exit "scaffold" 0 python3 "$SKILL/scripts/scaffold.py" single "$S" --name App --rule "No secrets in the repo." --model fast=model-small --model strong=model-big
fill "$S/workflow/PROJECT.md"
CHECK="python3 $S/workflow/tools/slop_check.py"
expect_exit "checker passes on a fresh scaffold" 0 $CHECK "$S"
expect_out  "mode detected" "^single: 0 error(s)"
if grep -rq '{{' "$S/AGENTS.md" "$S/workflow"; then fail "unrendered tags left"; grep -rn '{{' "$S/AGENTS.md" "$S/workflow" | head; else ok "no template tags left"; fi
if grep -rqi 'umbrella' "$S/AGENTS.md" "$S/workflow/PROJECT.md" "$S/workflow/specs" "$S/workflow/team"; then fail "umbrella wording in single output"; grep -rni 'umbrella' "$S/AGENTS.md" "$S/workflow/PROJECT.md" "$S/workflow/specs" "$S/workflow/team" | head -5; else ok "no umbrella wording"; fi
if grep -rqi --include='*.md' 'claude' "$S/AGENTS.md" "$S/workflow"; then fail "harness-specific wording in the output"; grep -rni --include='*.md' 'claude' "$S/AGENTS.md" "$S/workflow" | head -5; else ok "nothing names a harness"; fi
ls "$S/workflow/decisions" | grep -q '^[0-9]' && fail "starting decision records written" || ok "decision log starts empty"
grep -q "Thresholds:\*\* 90% lines" "$S/AGENTS.md" && ok "default thresholds rendered" || fail "default thresholds missing"
T="$S/workflow/team/README.md"
grep -q '^| strong | `model-big` | subagent |$' "$T" && ok "models table rendered" || fail "models table"
grep -q '^| reviewer | `strong` |' "$T" && grep -q '^| checker | `fast` |' "$T" && grep -q '^| builder | `pick` |' "$T" && ok "default roles: reviewer last, checker first, builder picked" || fail "default roles"
grep -rq 'model-big' "$S/AGENTS.md" "$S/workflow/specs" "$S/workflow/team/builder.md" && fail "a model id outside the team file" || ok "only the team file names a model"
grep -q "^\*\*Main checkout:\*\*" "$S/workflow/PROJECT.md" && ok "single project file asks about .worktrees/" || fail "no Main checkout line"
cp "$S/workflow/PROJECT.md" "$TMP/project.md"
sed -i.bak 's/^\*\*Standard checks\*\* (in this order; every spec.s acceptance includes them):/**Standard checks:**/' "$S/workflow/PROJECT.md"
expect_exit "a colon inside the Standard checks label is accepted" 0 $CHECK "$S"
sed -i.bak 's/^\*\*Standard checks:\*\*/Standard checks:/' "$S/workflow/PROJECT.md"
expect_exit "a missing Standard checks label is an error" 1 $CHECK "$S"
expect_out  "the error says to keep the template's labels" "keep the template's headings and bold labels"
cp "$TMP/project.md" "$S/workflow/PROJECT.md"; rm -f "$S/workflow/PROJECT.md.bak"
echo "# stub" > "$S/workflow/tools/slop_check.py"
expect_exit "second scaffold overwrites nothing" 0 python3 "$SKILL/scripts/scaffold.py" single "$S" --name Other
expect_out  "existing files reported" "EXISTS  AGENTS.md"
expect_out  "changed checker reported" "EXISTS  workflow/tools/slop_check.py  (differs"
grep -q "^# App" "$S/AGENTS.md" && ok "AGENTS.md untouched" || fail "AGENTS.md was overwritten"
grep -q "^# stub" "$S/workflow/tools/slop_check.py" && ok "checker untouched" || fail "checker was overwritten"
cp "$SKILL/scripts/slop_check.py" "$S/workflow/tools/slop_check.py"
cp "$T" "$TMP/team.md"
sed -i.bak 's/^| checker | `fast` |/| checker | `medium` |/' "$T"
expect_exit "a role on an undefined model is an error" 1 $CHECK "$S"
expect_out  "names the role and model" "checker runs on 'medium'"
cp "$TMP/team.md" "$T"; sed -i.bak 's/^| strong | `model-big` | subagent |/| strong | `model-big` | other-cli |/' "$T"
expect_exit "a model on an undefined runner is an error" 1 $CHECK "$S"
expect_out  "names the runner" "runs with 'other-cli'"
sed -i.bak 's/^- None\.$/- **other-cli:** `other-cli --model {model} --cd {worktree} < {brief}`/' "$T"
expect_exit "a model on a defined runner passes" 0 $CHECK "$S"
cp "$TMP/team.md" "$T"; rm -f "$T.bak"
echo "Read the rules." > CLAUDE.md
$CHECK "$S" > "$TMP/out.txt" 2>&1; expect_out "a harness file that doesn't point to AGENTS.md is flagged" "CLAUDE.md doesn't point to AGENTS.md"
echo "@AGENTS.md" > CLAUDE.md
$CHECK "$S" > "$TMP/out.txt" 2>&1; grep -q "CLAUDE.md doesn't point" "$TMP/out.txt" && fail "a pointer file still flagged" || ok "a pointer file passes"
expect_exit "scaffold rejects a role on an unknown model" 1 python3 "$SKILL/scripts/scaffold.py" single "$S" --name App --role checker=huge
$G add -A; $G commit -qm "setup"
$G worktree add -q .worktrees/fix -b fast/fix; echo "x" >> .worktrees/fix/src/a.js; echo "- line" >> .worktrees/fix/workflow/CHANGELOG.md
expect_exit "fast: small change passes" 0 $CHECK "$S" --fast "$S/.worktrees/fix"
mkdir -p .worktrees/fix/migrations; seq 45 > .worktrees/fix/migrations/1.sql
expect_exit "fast: big change on a never-fast path fails" 1 $CHECK "$S" --fast "$S/.worktrees/fix"
expect_out  "fast: names the path" "never-fast path 'migrations/'"
$G worktree add -q .worktrees/0002-own -b spec/0002-own; W="$S/.worktrees/0002-own"
spec "$W/workflow/specs/0002-own.md" - building '"src/a.js", "tests/"'
echo "y" >> "$W/src/a.js"
expect_exit "owned: an uncommitted spec still checks" 0 $CHECK "$S" --owned "$W"
expect_out  "owned: warns the spec isn't committed" "isn't committed"
$G -C "$W" add workflow/specs; $G -C "$W" commit -qm "spec 0002"
mkdir -p "$W/tests"; echo "test" > "$W/tests/a.test.js"
sed -i.bak 's/^- \*\*Status:\*\* building/- **Status:** review/' "$W/workflow/specs/0002-own.md"; rm "$W/workflow/specs/0002-own.md.bak"
expect_exit "owned: owned files and a status change pass" 0 $CHECK "$S" --owned "$W"
expect_out  "owned: counts the files" "owned: 2 changed file(s)"
echo "z" > "$W/src/b.js"
expect_exit "owned: an unowned file is an error" 1 $CHECK "$S" --owned "$W"
expect_out  "owned: names the file" "src/b.js changed, but workflow/specs/0002-own.md doesn't own it"
sed -i.bak 's#"tests/"]#"tests/", "src/b.js"]#' "$W/workflow/specs/0002-own.md"; rm "$W/workflow/specs/0002-own.md.bak"
expect_exit "owned: widening the committed spec doesn't help" 1 $CHECK "$S" --owned "$W"
expect_out  "owned: the spec edit is named" "0002-own.md changed since it was committed"
rm "$W/src/b.js"; $G -C "$W" checkout -q workflow/specs/0002-own.md
expect_exit "owned: a fast worktree is refused" 1 $CHECK "$S" --owned "$S/.worktrees/fix"
expect_out  "owned: says it isn't a spec's" "isn't a spec's worktree"
$G worktree add -q .worktrees/0003-next -b spec/0003-next
spec .worktrees/0003-next/workflow/specs/0003-next.md - building '"src/"'
expect_exit "owned: a spec branch with no changes is an error" 1 $CHECK "$S" --owned "$S/.worktrees/0003-next"
expect_out  "owned: says nothing changed" "no changes against"
expect_exit "overlap: two building specs owning one file is an error" 1 $CHECK "$S"
expect_out  "overlap: names both specs and the path" "0002-own and 0003-next are both running and both own src/a.js"
sed -i.bak 's/building/approved/' .worktrees/0003-next/workflow/specs/0003-next.md
expect_exit "overlap: a spec not yet running doesn't count" 0 $CHECK "$S"
N=.worktrees/0003-next/workflow
spec $N/specs/0003-next.md - building '"docs/"' '"0002"'
expect_exit "depends: a running spec whose dependency isn't done is an error" 1 $CHECK "$S"
expect_out  "depends: names the dependency's status" "the spec it depends on, 0002, is building, not done"
mv "$W/workflow/specs/0002-own.md" "$W/workflow/specs/done/"
printf '\n> **Frozen record.** Finished.\n' >> "$W/workflow/specs/done/0002-own.md"
expect_exit "depends: a done dependency passes" 0 $CHECK "$S"
spec $N/specs/0003-next.md - building '"docs/"' '"0009"'
expect_exit "depends: an unknown spec is an error" 1 $CHECK "$S"
expect_out  "depends: names it" "depends on 0009, which isn't another spec"
spec $N/specs/0003-next.md - building '"docs/"' '' '"0001"'
expect_exit "exceptions: a record that isn't written is an error" 1 $CHECK "$S"
expect_out  "exceptions: says to write it first" "exception 0001 has no decision record"
printf '# 0001: Loosen\n' > $N/decisions/0001-loosen.md
expect_exit "exceptions: a record the project file doesn't list is an error" 1 $CHECK "$S"
expect_out  "exceptions: names the project file" "exception 0001 isn't listed under 'Exceptions to the rules' in .worktrees/0003-next/workflow/PROJECT.md"
python3 - $N/PROJECT.md <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
open(p, "w").write(s.replace("- None.\n", "- Loosen: [0001](decisions/0001-loosen.md)\n", 1))
PY
expect_exit "exceptions: a written, listed record passes" 0 $CHECK "$S"
grep -q "scoped" "$TMP/out.txt" && fail "single mode has no decision scopes to warn about" || ok "single mode has no decision scopes to warn about"
B=workflow/specs/0004-bad.md
spec $B - draft '"src/*.js"'
expect_exit "contract: a draft's problems are warnings" 0 $CHECK "$S"
expect_out  "contract: a glob is named" "'owned' path 'src/\*.js' isn't plain"
spec $B - approved '"src/*.js"'
expect_exit "contract: an approved spec's problems are errors" 1 $CHECK "$S"
spec $B - approved '"src/a.js",'
expect_exit "contract: invalid JSON is an error" 1 $CHECK "$S"
expect_out  "contract: says where" "isn't valid JSON: .* at line 2 of the block"
spec $B - approved '"src/a.js"'; sed -i.bak 's/"owned"/"owns"/' $B
expect_exit "contract: a misspelled field is an error" 1 $CHECK "$S"
expect_out  "contract: names it" "has 'owns', which isn't a field"
spec $B - approved '"src/a.js"'; sed -i.bak 's/"exceptions": \[\]/"exceptions": [], "exceptions": ["0001"]/' $B
expect_exit "contract: a field given twice is an error" 1 $CHECK "$S"
expect_out  "contract: names it" "'exceptions' is given twice"
sed 's/^- \*\*Status:\*\* draft[^(]*/- **Status:** approved /' workflow/specs/TEMPLATE.md > $B
expect_exit "contract: the template's unfilled block is an error once approved" 1 $CHECK "$S"
expect_out  "contract: says it isn't filled in" "0004-bad.md: the Contract isn't filled in"
expect_out  "summary: says it isn't filled in" "0004-bad.md: the Summary's 'Worth a look' isn't filled in"
rm -f $B $B.bak
echo "# 0001: one" > workflow/specs/0001-one.md
$G worktree add -q .worktrees/0001-two -b spec/0001-two; echo "# 0001: two" > .worktrees/0001-two/workflow/specs/0001-two.md
expect_exit "spec number used on two branches is an error" 1 $CHECK "$S"
expect_out  "names both specs" "number 0001 used twice"

echo "== harness files =="
H="$TMP/hx"; mkdir -p "$H"; cd "$H"; $G init -q
expect_exit "scaffold with --harness claude-code" 0 python3 "$SKILL/scripts/scaffold.py" single "$H" --name Hx --harness claude-code
expect_out  "tells the user to restart" "restart Claude Code"
grep -qx '@AGENTS.md' "$H/CLAUDE.md" && ok "CLAUDE.md points to AGENTS.md" || fail "CLAUDE.md"
[ "$(ls "$H/.claude/agents" | wc -l | tr -d ' ')" = 5 ] && ok "one named agent per role" || fail "named agents"
grep -q '^disallowedTools: Edit, Write, NotebookEdit$' "$H/.claude/agents/reviewer.md" && ! grep -q 'ools:' "$H/.claude/agents/builder.md" && ok "read-only roles lose the edit tools, builder doesn't" || fail "agent tools"
grep -q '^tools:' "$H/.claude/agents/researcher.md" && fail "the researcher is on an allow-list, which would drop web search" || ok "read-only roles keep every other tool (web search, browser)"
grep -q '^description: "Read-only code review' "$H/.claude/agents/reviewer.md" && ok "description is the role's first paragraph" || fail "agent description"
expect_exit "checker passes with the harness files" 0 python3 "$H/workflow/tools/slop_check.py" "$H"
printf 'mine\n' > "$H/.claude/agents/builder.md"
expect_exit "a second run leaves existing agents alone" 0 python3 "$SKILL/scripts/scaffold.py" single "$H" --name Hx --harness claude-code
grep -qx 'mine' "$H/.claude/agents/builder.md" && ok "existing agent untouched" || fail "agent overwritten"
expect_out  "says to ask before replacing an agent" "EXISTS  .claude/agents/builder.md  (not touched; ask before replacing)"
cd "$S"

echo "== umbrella =="
U="$TMP/acme"; mkdir -p "$U/web/src" "$U/api"; cd "$U/web"; $G init -q; echo "hi" > src/a.js; $G add -A; $G commit -qm init
cd "$U/api"; $G init -q; echo "hi" > main.py; $G add -A; $G commit -qm init
expect_exit "scaffold" 0 python3 "$SKILL/scripts/scaffold.py" umbrella "$U" --name Acme --project web:Website --project api:API --thresholds none --model small=model-a --model mid=model-b --model big=model-c --role researcher=mid
fill "$U/workflow/projects/web.md"; fill "$U/workflow/projects/api.md"
cd "$U"; $G init -q
CHECK="python3 $U/workflow/tools/slop_check.py"
expect_exit "checker passes on a fresh scaffold" 0 $CHECK "$U" --repos
expect_out  "mode and projects detected" "^umbrella: 0 error(s).*projects: web, api"
if grep -rq '{{' "$U/AGENTS.md" "$U/workflow/projects" "$U/workflow/specs" "$U/workflow/decisions" "$U/workflow/team"; then fail "unrendered tags left"; grep -rn '{{' "$U/AGENTS.md" "$U/workflow/projects" "$U/workflow/specs" "$U/workflow/decisions" "$U/workflow/team" | head; else ok "no template tags left"; fi
if grep -rq --include='*.md' 'workflow/PROJECT.md' "$U/AGENTS.md" "$U/workflow"; then fail "single-mode paths in umbrella output"; grep -rn --include='*.md' 'workflow/PROJECT.md' "$U/AGENTS.md" "$U/workflow" | head -5; else ok "no single-mode paths"; fi
[ -z "$(ls -A "$U" | grep -vxE 'AGENTS.md|workflow|web|api|\.git|\.gitignore')" ] && ok "only AGENTS.md, .gitignore and workflow/ sit beside the projects" || { fail "workflow files at the umbrella's root"; ls -A "$U"; }
grep -q "Thresholds:\*\* none yet" "$U/AGENTS.md" && ok "--thresholds none rendered" || fail "--thresholds none"
T="$U/workflow/team/README.md"
grep -q '^| reviewer | `big` |' "$T" && grep -q '^| checker | `small` |' "$T" && grep -q '^| researcher | `mid` |' "$T" && ok "roles follow the models and --role" || fail "umbrella roles"
grep -q '^1\. \*\*small\*\* for well-defined' "$T" && grep -q '^2\. \*\*big\*\* for anything' "$T" && ok "picking rules name the cheapest and strongest" || fail "picking rules"
grep -q "Main checkout" "$U/workflow/projects/web.md" && fail "single-only line in umbrella project file" || ok "no Main checkout line in umbrella"
$G add -A; $G status --short | grep -q "web/\|api/" && fail "umbrella tracks a project folder" || ok "umbrella ignores the project repos"
echo "@AGENTS.md" > CLAUDE.md
$CHECK "$U" > "$TMP/out.txt" 2>&1; expect_out "a root file outside the allow-list is flagged" "CLAUDE.md sits at the umbrella's root but isn't allow-listed"
echo '!/CLAUDE.md' >> .gitignore
$CHECK "$U" > "$TMP/out.txt" 2>&1; grep -q "CLAUDE.md sits" "$TMP/out.txt" && fail "an allow-listed root file still flagged" || ok "an allow-listed root file passes"
$G add -A
$G commit -qm "setup"
git -C web worktree add -q ../.worktrees/web/fix -b fast/fix; echo "x" >> .worktrees/web/fix/src/a.js
expect_exit "fast: small change passes" 0 $CHECK "$U" --fast "$U/.worktrees/web/fix"
echo '{}' > .worktrees/web/fix/package.json
expect_exit "fast: never-fast path fails" 1 $CHECK "$U" --fast "$U/.worktrees/web/fix"
echo "Run \`npm test\` first." >> workflow/specs/TEMPLATE.md
expect_exit "leak: a project's command in a shared file is an error" 1 $CHECK "$U"
expect_out  "leak names the command" "names web's 'npm test'"
git checkout -q workflow/specs/TEMPLATE.md
python3 - <<'PY2'
p = "workflow/projects/web.md"; s = open(p).read()
open(p, "w").write(s.replace("- None.\n", "- Coverage 70% on generated code.\n", 1))
PY2
expect_exit "exception without a decision record is an error" 1 $CHECK "$U"
expect_out  "names the exception" "exception without a decision record: Coverage 70%"
printf '# 0001: Shared lint config\n\n- **Date:** 2026-01-01\n- **Scope:** cross-project\n- **Status:** Accepted\n' > workflow/decisions/0001-shared-lint.md
printf '| [0001](0001-shared-lint.md) | Shared lint config | Accepted |\n' >> workflow/decisions/README.md
sed -i.bak 's#Coverage 70% on generated code.#Coverage 70% on generated code: [0001](../decisions/0001-shared-lint.md)#' workflow/projects/web.md && rm workflow/projects/web.md.bak
expect_exit "exception written as a link is accepted" 0 $CHECK "$U"
expect_out  "scope mismatch is a warning" "scoped 'cross-project' rather than 'web'"
printf '# 0002: Unindexed\n\n- **Scope:** web\n' > workflow/decisions/0002-unindexed.md
expect_exit "decision missing from the index is an error" 1 $CHECK "$U"
expect_out  "names the record" "index doesn't list 0002-unindexed.md"
rm workflow/decisions/0002-unindexed.md
echo "See specs/done for history." > web/NOTES.md; $G -C web add NOTES.md; $G -C web commit -qm notes
$CHECK "$U" --repos > "$TMP/out.txt" 2>&1; expect_out "--repos finds a mention of the umbrella" "web/NOTES.md: mentions 'specs/done'"
git -C web worktree add -q ../.worktrees/web/0001-own -b spec/0001-own; W="$U/.worktrees/web/0001-own"
spec workflow/specs/0001-own.md web building '"src/a.js"'; $G add workflow/specs; $G commit -qm "spec 0001"
echo "y" >> "$W/src/a.js"
expect_exit "owned: an owned change passes" 0 $CHECK "$U" --owned "$W"
echo "z" > "$W/main.py"
expect_exit "owned: an unowned file is an error" 1 $CHECK "$U" --owned "$W"
expect_out  "owned: names the file" "main.py changed, but workflow/specs/0001-own.md doesn't own it"
spec workflow/specs/0002-api.md api building '"src/a.js"'
$CHECK "$U" > "$TMP/out.txt" 2>&1; grep -q "both own" "$TMP/out.txt" && fail "overlap: specs in different projects flagged" || ok "overlap: the same path in two projects is fine"
spec workflow/specs/0003-web.md web review '"src/"'
expect_exit "overlap: a directory owning another spec's file is an error" 1 $CHECK "$U"
expect_out  "overlap: names the specs" "0001-own and 0003-web are both running"
spec workflow/specs/0003-web.md nope approved '"src/"'
expect_exit "contract: an unknown project is an error" 1 $CHECK "$U"
expect_out  "contract: names it" "project 'nope' is neither 'meta' nor a project"
sed 's/^- \*\*Status:\*\* draft[^(]*/- **Status:** approved /' workflow/specs/TEMPLATE.md > workflow/specs/0003-web.md
expect_exit "contract: the umbrella template's unfilled block is an error once approved" 1 $CHECK "$U"
expect_out  "contract: says it isn't filled in" "0003-web.md: the Contract isn't filled in"
expect_out  "summary: says it isn't filled in" "0003-web.md: the Summary's 'Worth a look' isn't filled in"
rm workflow/specs/0003-web.md
spec workflow/specs/0004-mix.md api building '"main.py"'; $G add workflow/specs; $G commit -qm "spec 0004"
git -C web worktree add -q ../.worktrees/web/0004-mix -b spec/0004-mix; echo "x" > .worktrees/web/0004-mix/main.py
expect_exit "owned: a worktree under another project is an error" 1 $CHECK "$U" --owned "$U/.worktrees/web/0004-mix"
expect_out  "owned: names both projects" "is for project 'api', but .*under .worktrees/web/"

echo "== a folder the scaffold can't fully write =="
R="$TMP/ro"; mkdir -p "$R/workflow/team"; chmod 555 "$R/workflow/team"; (cd "$R" && $G init -q)
expect_exit "scaffold reports failures and exits 1" 1 python3 "$SKILL/scripts/scaffold.py" single "$R" --name RO
expect_out  "names the file it couldn't write" "FAILED  workflow/team/builder.md"
grep -q '"workflow/team/README.md"' "$R/workflow/tools/slop.json" && fail "the manifest records a file that was never written" || ok "the manifest leaves out what couldn't be written"
grep -q '"workflow/PROJECT.md"' "$R/workflow/tools/slop.json" && ok "…and records what was" || fail "the manifest misses a written file"
[ -f "$R/workflow/PROJECT.md" ] && ok "the rest of the scaffold is written" || fail "a failure stopped the rest of the scaffold"
chmod 755 "$R/workflow/team"
expect_exit "a second run fills in the gaps" 0 python3 "$SKILL/scripts/scaffold.py" single "$R" --name RO
[ -f "$R/workflow/team/builder.md" ] && ok "missing roles written on the second run" || fail "second run"

echo "== older templates =="
L="$TMP/old"; mkdir -p "$L"
printf '# Old\n<!-- slop template v1 (single) -->\n' > "$L/AGENTS.md"
# Only v1 exists, so a copy of the checker one version ahead stands in for the next release.
mkdir "$TMP/next"; sed 's/^VERSION = "1"/VERSION = "2"/' "$SKILL/scripts/slop_check.py" > "$TMP/next/slop_check.py"
python3 "$TMP/next/slop_check.py" "$L" --mode single > "$TMP/out.txt" 2>&1; expect_out "older template flagged for upgrade" "^WARN  AGENTS.md: made from slop template v1"
grep -q '^ERROR .*made from slop template' "$TMP/out.txt" && fail "an older template is a warning, not an error" || ok "an older template is a warning, not an error"
printf '# Hand-made\n' > "$L/AGENTS.md"
python3 "$SKILL/scripts/slop_check.py" "$L" --mode single > "$TMP/out.txt" 2>&1; expect_out "no version line flagged" "no slop template version line"

echo "== the skill folder =="
[ -e "$SKILL/scripts/__pycache__" ] && fail "running the scripts left __pycache__ in the skill" || ok "no __pycache__ in the skill"

finish
