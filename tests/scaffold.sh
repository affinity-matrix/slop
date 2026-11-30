#!/usr/bin/env bash
# Scaffold matrix: every combination of options must produce a setup the checker passes, in both modes,
# and the scaffold must never overwrite, leave debris, or accept a nonsense option.
#   bash tests/scaffold.sh
. "$(dirname "$0")/lib.sh"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
n=0
SC="python3 $SKILL/scripts/scaffold.py"

# try NAME MODE SCAFFOLD_ARGS... : scaffold into a fresh repo, fill what the user must, and expect a clean check
try() {
  local name="$1" mode="$2"; shift 2; n=$((n + 1)); local d="$TMP/m$n"; mkdir -p "$d"; git -C "$d" init -q -b main
  if ! $SC "$mode" "$d" --name M "$@" >"$TMP/out.txt" 2>&1; then fail "$name: scaffold failed"; sed 's/^/        | /' "$TMP/out.txt" | head -5; return; fi
  for f in "$d/workflow/PROJECT.md" "$d"/workflow/projects/*.md; do [ -f "$f" ] && [ "$(basename "$f")" != TEMPLATE.md ] && fill "$f"; done
  python3 "$d/workflow/tools/slop_check.py" "$d" >"$TMP/out.txt" 2>&1
  if grep -q " 0 error(s)" "$TMP/out.txt" && ! grep -q Traceback "$TMP/out.txt"; then ok "$name"; else fail "$name"; sed 's/^/        | /' "$TMP/out.txt" | head -8; fi
}

for mode in single umbrella; do
  P=(); [ $mode = umbrella ] && P=(--project web:Web --project api:Api)
  echo "== $mode =="
  try "defaults" $mode ${P[@]+"${P[@]}"}
  try "--thresholds none" $mode ${P[@]+"${P[@]}"} --thresholds none
  try "custom thresholds" $mode ${P[@]+"${P[@]}"} --thresholds "80% lines"
  try "one model" $mode ${P[@]+"${P[@]}"} --model only=m1
  try "two models" $mode ${P[@]+"${P[@]}"} --model a=m1 --model b=m2
  try "three models" $mode ${P[@]+"${P[@]}"} --model a=m1 --model b=m2 --model c=m3
  try "role overrides" $mode ${P[@]+"${P[@]}"} --model a=m1 --model b=m2 --role builder=a --role reviewer=session --role checker=pick
  try "claude-code harness" $mode ${P[@]+"${P[@]}"} --harness claude-code
  try "rules" $mode ${P[@]+"${P[@]}"} --rule "One." --rule "Two: with a colon."
  try "fast limits" $mode ${P[@]+"${P[@]}"} --fast-lines 10 --fast-files 1
  try "model names with dots and dashes" $mode ${P[@]+"${P[@]}"} --model fast-1.5=x --model big_2=y
done
echo "== bad options are refused, and write nothing =="
for args in "single --role builder=nosuch" "single --role nobody=session" "single --model session=x" "single --model bad/name=x" "single --model noid" "single --model =x" "single --project a:b" "single --model a=b|c" "single --rule x{{WF}}y" "single --thresholds {{WF}}" "umbrella --project a:b|c" "umbrella --project bad/name:X" "umbrella --project meta:X" "umbrella --project team:X" "umbrella --project workflow:X" "umbrella --project Specs:X" "umbrella --project .git:X"; do
  d="$TMP/bad$((n++))"; mkdir -p "$d"; git -C "$d" init -q -b main  # a repo, so the option is the only thing wrong
  $SC ${args%% *} "$d" --name M ${args#* } >"$TMP/out.txt" 2>&1; got=$?
  if [ $got = 1 ] && grep -q -- "--" "$TMP/out.txt" && [ -z "$(ls -A "$d" | grep -v '^\.git$')" ]; then ok "refused, nothing written: $args"; else fail "refused, nothing written: $args (exit $got, $(ls -A "$d" | head -3 | tr '\n' ' '))"; fi
done
$SC single "$TMP/nope" --name M >"$TMP/out.txt" 2>&1; [ $? != 0 ] && grep -q "is not a folder" "$TMP/out.txt" && ok "a target that isn't a folder" || fail "a target that isn't a folder"

echo "== details of what it writes =="
d="$TMP/det"; mkdir -p "$d/workflow/specs/done"; git -C "$d" init -q -b main; printf '# 0001: old\n' > "$d/workflow/specs/done/0001-old.md"
$SC single "$d" --name D >"$TMP/out.txt" 2>&1
[ -e "$d/workflow/specs/done/.gitkeep" ] && fail "a done/ that already holds specs gets no .gitkeep" || ok "a done/ that already holds specs gets no .gitkeep"
grep -q "wrote   .gitignore (added .worktrees/)" "$TMP/out.txt" && ok "the .gitignore edit is reported as an edit" || fail "the .gitignore edit is reported as an edit"
d="$TMP/det2"; mkdir -p "$d/workflow/specs/done"; git -C "$d" init -q -b main
$SC single "$d" --name D >/dev/null 2>&1; [ -e "$d/workflow/specs/done/.gitkeep" ] && ok "an empty done/ gets a .gitkeep" || fail "an empty done/ gets a .gitkeep"
d="$TMP/det2b"; mkdir -p "$d"; git -C "$d" init -q -b main
$SC single "$d" >"$TMP/out.txt" 2>&1; [ $? != 0 ] && [ -z "$(ls -A "$d" | grep -v '^\.git$')" ] && ok "--name is required in a folder with no setup" || fail "--name is required"
d="$TMP/det3"; mkdir -p "$d"; git -C "$d" init -q -b main
$SC umbrella "$d" --name D --project solo >/dev/null 2>&1
grep -q '^| `solo/` | solo | `workflow/projects/solo.md` |$' "$d/AGENTS.md" && ok "a project given without a display name is shown by its folder name" || fail "project display name default"
grep -q "A project may set stricter ones" "$d/AGENTS.md" && ok "umbrella thresholds mention project-level ones" || fail "umbrella thresholds wording"
grep -q "A project may set stricter ones" "$TMP/m1/AGENTS.md" && fail "single thresholds must not mention projects" || ok "single thresholds don't mention projects"
d="$TMP/det4"; mkdir -p "$d"; $SC single "$d" --name D --role builder=nosuch >"$TMP/out.txt" 2>&1
grep -q "a model of fast, strong, pick, session" "$TMP/out.txt" && ok "a bad --role says which models exist" || fail "bad --role message"

echo "== it never overwrites =="
d="$TMP/keep"; mkdir -p "$d"; git -C "$d" init -q -b main
printf 'MY RULES\n' > "$d/AGENTS.md"; printf 'my ignore\n' > "$d/.gitignore"; printf '@AGENTS.md\n' > "$d/CLAUDE.md"
$SC single "$d" --name M --harness claude-code >"$TMP/out.txt" 2>&1
[ "$(cat "$d/AGENTS.md")" = "MY RULES" ] && ok "AGENTS.md untouched" || fail "AGENTS.md overwritten"
[ "$(cat "$d/CLAUDE.md")" = "@AGENTS.md" ] && ok "CLAUDE.md untouched" || fail "CLAUDE.md overwritten"
grep -qx "my ignore" "$d/.gitignore" && grep -qx ".worktrees/" "$d/.gitignore" && ok ".gitignore keeps its lines and gains .worktrees/" || fail ".gitignore"
grep -q "EXISTS  AGENTS.md  (not touched; merge by hand)" "$TMP/out.txt" && ok "the skipped file is listed" || fail "skipped file not listed"
grep -q "EXISTS  CLAUDE.md  (not touched; add '@AGENTS.md' at its top by hand)" "$TMP/out.txt" && ok "an existing CLAUDE.md is listed with what to add to it" || fail "existing CLAUDE.md note"
before=$(find "$d" -type f -not -path '*/.git/*' | sort | xargs cksum | cksum)
$SC single "$d" --name M --harness claude-code >/dev/null 2>&1
after=$(find "$d" -type f -not -path '*/.git/*' | sort | xargs cksum | cksum)
[ "$before" = "$after" ] && ok "a second run changes nothing" || fail "a second run changed files"
printf '# stale\n' > "$d/workflow/tools/slop_check.py"
$SC single "$d" --name M >"$TMP/out.txt" 2>&1; grep -q "differs from this skill's" "$TMP/out.txt" && [ "$(cat "$d/workflow/tools/slop_check.py")" = "# stale" ] && ok "a stale checker is reported, not replaced" || fail "stale checker handling"

echo "== a later run keeps the options the setup was made with =="
d="$TMP/again"; mkdir -p "$d"; git -C "$d" init -q -b main
$SC single "$d" --name Again --model a=m1 --model b=m2 --role checker=b --thresholds none --fast-lines 10 >/dev/null 2>&1
$SC single "$d" --harness claude-code >"$TMP/out.txt" 2>&1
grep -q "options not given were taken from workflow/tools/slop.json, as this setup was made: name, thresholds, model, role, fast-lines, fast-files" "$TMP/out.txt" && ok "it says which options it took from the record" || fail "no note about recorded options"
grep -q "wrote   .claude/agents/builder.md" "$TMP/out.txt" && [ -f "$d/workflow/tools/slop_guard.py" ] && ok "the run adds the harness's files" || fail "harness files not added"
python3 -c '
import json, sys
a = json.load(open(sys.argv[1]))["args"]
assert a["model"] == ["a=m1", "b=m2"] and a["role"] == ["checker=b"] and a["thresholds"] == "none" and a["fast_lines"] == 10 and a["fast_files"] == 3
assert a["harness"] == "claude-code" and a["name"] == "Again"
' "$d/workflow/tools/slop.json" && ok "the record keeps the earlier options and gains the new one" || fail "a later run reset the recorded options"
$SC upgrade "$d" >"$TMP/out.txt" 2>&1; ! grep -v "^  current  \|^slop single setup" "$TMP/out.txt" | grep -q . && ok "so upgrade still sees every file as current, the team file included" || fail "upgrade after a later run"
rm "$d/workflow/team/fast-lane.md"; $SC single "$d" --fast-lines 20 >/dev/null 2>&1
grep -q '"max_lines": 20' "$d/workflow/team/fast-lane.md" && grep -q '"fast_lines": 20' "$d/workflow/tools/slop.json" && ok "an option given again replaces the recorded one" || fail "a given option didn't replace the recorded one"
d="$TMP/again2"; mkdir -p "$d"; git -C "$d" init -q -b main
$SC umbrella "$d" --name U --project web:Web --model a=m1 >/dev/null 2>&1; $SC umbrella "$d" --project api:Api --project web:Website >"$TMP/out.txt" 2>&1
grep -q "wrote   workflow/projects/api.md" "$TMP/out.txt" && python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))["args"]["project"] == ["api:Api", "web:Website"]' "$d/workflow/tools/slop.json" && ok "projects add up across runs, the later display name winning" || fail "projects across runs"
python3 -c '
import json, sys
m = json.load(open(sys.argv[1])); del m["args"]["fast_files"], m["args"]["harness"]; json.dump(m, open(sys.argv[1], "w"))
' "$d/workflow/tools/slop.json"
$SC upgrade "$d" >"$TMP/out.txt" 2>&1; [ $? = 0 ] && grep -q "^  current  workflow/team/fast-lane.md" "$TMP/out.txt" && ok "upgrade gives an option the record lacks its default" || fail "upgrade with an option missing from the record"

echo "== an umbrella's harness files are allow-listed =="
d="$TMP/uh"; mkdir -p "$d"; git -C "$d" init -q -b main
$SC umbrella "$d" --name U --project web:Web --harness claude-code >/dev/null 2>&1; python3 "$d/workflow/tools/slop_check.py" "$d" >"$TMP/out.txt" 2>&1
! grep -q "isn't allow-listed" "$TMP/out.txt" && grep -qx '!/.claude/' "$d/.gitignore" && grep -qx '/.claude/settings.local.json' "$d/.gitignore" && ok "CLAUDE.md and .claude/ are tracked, the machine-local settings aren't" || fail "umbrella harness allow-list"
: > "$d/.claude/settings.local.json"; : > "$d/.claude/settings.json"
[ "$(git -C "$d" status --short --untracked-files=all | grep -c 'settings')" = 1 ] && ok "git agrees" || fail "git doesn't ignore settings.local.json"
! grep -q "claude" "$TMP/det3/.gitignore" && ok "without --harness the allow-list names no harness" || fail "harness lines without --harness"

echo "== the edit hook =="
guard() { # NAME WANT_EXIT SETUP FILE_PATH [CWD]
  local g; g="$3/workflow/tools/slop_guard.py"
  printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"},"cwd":"%s"}' "$4" "${5:-$3}" | python3 "$g" >"$TMP/out.txt" 2>&1; local got=$?
  [ "$got" = "$2" ] && ok "$1" || { fail "$1 (exit $got, wanted $2)"; sed 's/^/        | /' "$TMP/out.txt"; }
}
d="$TMP/again"; mkdir -p "$d/src" "$d/.worktrees/0001-x/src"
guard "single: a project file in the main checkout is refused" 2 "$d" "$d/src/a.py"
grep -q "^slop: src/a.py is in the main checkout" "$TMP/out.txt" && ok "…with the reason on stderr" || fail "the refusal's reason"
guard "single: a relative path is read from the call's folder" 2 "$d" "a.py" "$d/src"
guard "single: AGENTS.md changes on a meta branch, not in place" 2 "$d" "$d/AGENTS.md"
guard "single: a worktree's files pass" 0 "$d" "$d/.worktrees/0001-x/src/a.py"
guard "single: a spec draft under workflow/ passes" 0 "$d" "$d/workflow/specs/0001-x.md"
guard "single: a file outside the repo passes" 0 "$d" "$TMP/elsewhere.txt"
guard "single: a path that climbs out of a worktree is seen for what it is" 2 "$d" "$d/.worktrees/0001-x/../../src/a.py"
d="$TMP/uh"; mkdir -p "$d/web/src" "$d/notes"; git -C "$d/web" init -q -b main
guard "umbrella: a file in a project's own folder is refused" 2 "$d" "$d/web/src/a.js"
grep -q "under .worktrees/web/" "$TMP/out.txt" && ok "…and told where its worktrees are" || fail "the umbrella refusal's reason"
guard "umbrella: a project's worktree passes" 0 "$d" "$d/.worktrees/web/0001-x/src/a.js"
guard "umbrella: the umbrella's own files pass" 0 "$d" "$d/workflow/team/README.md"
guard "umbrella: a folder that isn't a repo isn't a project" 0 "$d" "$d/notes/a.md"
cp "$d/AGENTS.md" "$TMP/agents.bak"; sedi '/slop template v/d' "$d/AGENTS.md"
guard "umbrella: told apart by its layout once the version line is gone" 2 "$d" "$d/web/src/a.js"
cp "$TMP/agents.bak" "$d/AGENTS.md"
for bad in 'not json' '[]' '{}' '{"tool_input": {"file_path": 7}}' '{"tool_input": {"notebook_path": ""}}'; do
  printf '%s' "$bad" | python3 "$d/workflow/tools/slop_guard.py" >/dev/null 2>&1; [ $? = 0 ] && ok "a call it can't read passes: $bad" || fail "the hook failed shut on: $bad"
done
printf '{"tool_input":{"notebook_path":"%s"}}' "$d/web/n.ipynb" | python3 "$d/workflow/tools/slop_guard.py" >/dev/null 2>&1; [ $? = 2 ] && ok "a notebook's path is read too" || fail "notebook_path"

echo "== no debris =="
[ -z "$(find "$SKILL" -name __pycache__ -o -name '*.pyc')" ] && ok "nothing compiled into the skill folder" || fail "bytecode in the skill folder"
if grep -rn '{{' "$TMP"/m*/AGENTS.md "$TMP"/m*/workflow 2>/dev/null | head -3 | grep .; then fail "unrendered template tags"; else ok "no unrendered template tags in any scaffold"; fi

echo "== single mode needs the root of a git repo =="
d="$TMP/nogit"; mkdir -p "$d"; $SC single "$d" --name M >"$TMP/out.txt" 2>&1
[ $? != 0 ] && grep -q "isn't the root of a git repo" "$TMP/out.txt" && [ -z "$(ls -A "$d")" ] && ok "a folder that isn't a repo is refused, and nothing is written" || fail "single into a non-repo"
d="$TMP/outer"; mkdir -p "$d/inner"; git -C "$d" init -q -b main; $SC single "$d/inner" --name M >"$TMP/out.txt" 2>&1
[ $? != 0 ] && grep -q "isn't the root of a git repo" "$TMP/out.txt" && [ -z "$(ls -A "$d/inner")" ] && ok "a subfolder of a repo is refused: worktrees start at the root" || fail "single into a subfolder"

echo "== the manifest, and upgrade =="
d="$TMP/up"; mkdir -p "$d"; git -C "$d" init -q -b main
$SC single "$d" --name Up --rule "One." --model a=m1 --model b=m2 --harness claude-code >/dev/null 2>&1
python3 - "$d/workflow/tools/slop.json" <<'PY' && ok "the manifest records the options and a hash for each file written" || fail "the manifest"
import json, sys
m = json.load(open(sys.argv[1]))
assert m["mode"] == "single" and m["version"] == "1" and m["args"]["name"] == "Up" and m["args"]["model"] == ["a=m1", "b=m2"]
assert {"AGENTS.md", "workflow/team/builder.md", "workflow/tools/slop_check.py", ".claude/agents/builder.md", "workflow/.gitattributes"} <= set(m["files"])
assert ".gitignore" not in m["files"] and all(len(h) == 64 for h in m["files"].values())
PY
[ -f "$d/workflow/.gitattributes" ] && ! find "$TMP/det3" -name .gitattributes | grep -q . && ok "single mode gets the union-merge attributes, an umbrella doesn't" || fail ".gitattributes"
$SC upgrade "$d" >"$TMP/out.txt" 2>&1; rc=$?
[ $rc = 0 ] && ! grep -v "^  current  \|^slop single setup" "$TMP/out.txt" | grep -q . && ok "upgrade on a fresh scaffold: every file is current" || fail "upgrade on a fresh scaffold"
$SC upgrade "$TMP/det3" >"$TMP/out.txt" 2>&1; grep -q "^slop umbrella setup" "$TMP/out.txt" && grep -q "^  current  workflow/tools/slop_check.py" "$TMP/out.txt" && ok "upgrade finds an umbrella's manifest" || fail "upgrade in an umbrella"
mkdir -p "$TMP/nomani"; $SC upgrade "$TMP/nomani" >"$TMP/out.txt" 2>&1
[ $? != 0 ] && grep -q "has no workflow/tools/slop.json" "$TMP/out.txt" && ok "a setup with no manifest is sent to the by-hand steps" || fail "upgrade without a manifest"
# a copy of the skill whose templates have moved on stands in for the next release
cp -R "$SKILL" "$TMP/skill2"; S2="python3 $TMP/skill2/scripts/scaffold.py"
for r in builder reviewer documenter; do echo "A new line in the template." >> "$TMP/skill2/templates/team/$r.md"; done
for r in reviewer documenter checker; do echo "My own note." >> "$d/workflow/team/$r.md"; done; rm "$d/workflow/team/researcher.md"
$S2 upgrade "$d" --renders "$TMP/renders" >"$TMP/out.txt" 2>&1
grep -q "^  replace  workflow/team/builder.md" "$TMP/out.txt" && ok "never edited, template changed: can be replaced" || fail "upgrade: replace"
grep -q "^  merge    workflow/team/reviewer.md" "$TMP/out.txt" && ok "edited, template changed: merge by hand" || fail "upgrade: merge"
grep -q "^  edited   workflow/team/checker.md" "$TMP/out.txt" && ok "edited, template unchanged: nothing to do" || fail "upgrade: edited"
grep -q "^  missing  workflow/team/researcher.md" "$TMP/out.txt" && ok "a deleted file is reported missing" || fail "upgrade: missing"
grep -q "^  current  AGENTS.md" "$TMP/out.txt" && ok "the rest is current" || fail "upgrade: current"
grep -q "^2 file(s) to merge by hand; today's versions are under" "$TMP/out.txt" && grep -q "A new line in the template." "$TMP/renders/workflow/team/reviewer.md" && [ -f "$TMP/renders/workflow/team/documenter.md" ] && [ ! -e "$TMP/renders/workflow/team/builder.md" ] && ok "--renders writes today's version of what needs a merge, and only that" || fail "upgrade --renders"
! grep -q "A new line" "$d/workflow/team/builder.md" && [ ! -e "$d/workflow/team/researcher.md" ] && ok "without --apply, upgrade only reports" || fail "upgrade changed files without --apply"
$S2 upgrade "$d" --apply >"$TMP/out.txt" 2>&1
grep -q "^  replaced workflow/team/builder.md" "$TMP/out.txt" && grep -q "A new line" "$d/workflow/team/builder.md" && ok "--apply replaces what was never edited" || fail "upgrade --apply: replace"
grep -q "^  wrote    workflow/team/researcher.md" "$TMP/out.txt" && [ -f "$d/workflow/team/researcher.md" ] && ok "--apply writes what was missing" || fail "upgrade --apply: missing"
grep -q "My own note." "$d/workflow/team/reviewer.md" && ! grep -q "A new line" "$d/workflow/team/reviewer.md" && grep -q "pass --renders" "$TMP/out.txt" && ok "--apply never replaces an edited file" || fail "upgrade --apply touched an edited file"
$S2 upgrade "$d" >"$TMP/out.txt" 2>&1; grep -q "^  current  workflow/team/builder.md" "$TMP/out.txt" && grep -q "^  current  workflow/team/researcher.md" "$TMP/out.txt" && ok "after --apply those files are current" || fail "upgrade after --apply"
grep -q "^  merge    workflow/team/reviewer.md" "$TMP/out.txt" && grep -q "^  edited   workflow/team/checker.md" "$TMP/out.txt" && ok "…and --apply recorded nothing for the files it left alone" || fail "upgrade --apply recorded a hash for a file it didn't write"
echo "The template moves once more." >> "$TMP/skill2/templates/team/builder.md"
$S2 upgrade "$d" >"$TMP/out.txt" 2>&1; grep -q "^  replace  workflow/team/builder.md" "$TMP/out.txt" && ok "--apply recorded what it wrote: still unedited, so the next template change can replace it again" || fail "upgrade --apply didn't record the hash of what it wrote"
echo "Edited after the upgrade." >> "$d/workflow/team/builder.md"; echo "And the template moves again." >> "$TMP/skill2/templates/team/builder.md"
$S2 upgrade "$d" >"$TMP/out.txt" 2>&1; grep -q "^  merge    workflow/team/builder.md" "$TMP/out.txt" && ok "--apply recorded the new hash: a later edit is seen as an edit" || fail "upgrade --apply didn't record the new hash"

finish
