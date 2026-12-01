#!/usr/bin/env bash
# Guardrail tests: drive slop through fresh, empty git repos, the way a real project would,
# then attack the checker. Each case states what the documented contract says should happen.
#   bash tests/guardrails.sh
. "$(dirname "$0")/lib.sh"
W="$TMP/work"; mkdir -p "$W"; OUT="$TMP/out.txt"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
# expect NAME WANT_EXIT PATTERN -- command...   (an empty PATTERN skips the output check)
expect() { local n="$1" want="$2" pat="$3"; shift 4; "$@" >"$OUT" 2>&1; local got=$?
  if [ "$got" != "$want" ]; then fail "$n (exit $got, wanted $want)"; sed 's/^/        | /' "$OUT" | head -8; return; fi
  if [ -n "$pat" ] && ! grep -Eq -- "$([ "$want" = 1 ] && echo "^ERROR .*")($pat)" "$OUT"; then fail "$n (no /$pat/ in output)"; sed 's/^/        | /' "$OUT" | head -8; return; fi
  ok "$n"; }
gitc() { git -C "$R" "$@"; }

fresh() { # fresh NAME [scaffold args...]: new empty repo, scaffolded, project file filled, committed
  R="$W/$1"; shift; mkdir -p "$R"; git -C "$R" init -q -b main; git -C "$R" commit -q --allow-empty -m init
  python3 "$SKILL/scripts/scaffold.py" single "$R" --name Demo --model fast=m-s --model strong=m-b --rule "No secrets." "$@" >/dev/null
  python3 - "$R/workflow/PROJECT.md" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read()
s=s.replace("every spec's acceptance includes them): …","every spec's acceptance includes them):\n1. `npm test`")
s=s.replace("| `…` | … |","| `npm test` | tests |")
s=s.replace('"never_fast": []','"never_fast": ["package.json", ".github/", "migrations/"]')
open(p,"w").write(s)
PY
  gitc add -A; gitc commit -qm scaffold; C="python3 $R/workflow/tools/slop_check.py"; }
chk() { $C "$R" "$@"; }

spec_text() { # NUM STATUS OWNED_JSON_LIST [DEPS] [EXCS]
  printf '# %s: T\n\n- **Status:** %s\n- **Branch:** spec/%s\n- **Checker:** none\n\n## Summary\n\n- **What:** w\n- **Why:** y\n- **Touches:** t\n- **Not doing:** nothing\n- **Worth a look:** nothing unusual %s\n\n## Contract\n\n```json\n{\n  "owned": [%s],\n  "depends_on": [%s],\n  "exceptions": [%s]\n}\n```\n\n## Goal\n\nT.\n' "$1" "$2" "$1" "${5:-}" "$3" "${4:-}" "${5:-}"; }
start_spec() { # NUM-slug OWNED_JSON_LIST : worktree + spec committed as first commit of its branch
  local id="$1"; gitc worktree add -q ".worktrees/$id" -b "spec/$id" 2>/dev/null
  mkdir -p "$R/.worktrees/$id/workflow/specs"; spec_text "${id:0:4}" building "$2" > "$R/.worktrees/$id/workflow/specs/$id.md"
  git -C "$R/.worktrees/$id" add -A; git -C "$R/.worktrees/$id" commit -qm "spec $id"; }
wt() { echo "$R/.worktrees/$1"; }
lines() { python3 -c "print('\n'.join('x%d'%i for i in range($1)))"; }

echo "== 1. the real flow, start to finish =="
fresh flow
expect "fresh scaffold + filled project file is clean (0 errors, 0 warnings)" 0 "0 error\(s\), 0 warning" -- chk
start_spec 0001-greet '"src/greet.py", "tests/test_greet.py"'
mkdir -p "$(wt 0001-greet)/src" "$(wt 0001-greet)/tests"; echo "def hi(): return 'hi'" > "$(wt 0001-greet)/src/greet.py"; echo "def test_hi(): pass" > "$(wt 0001-greet)/tests/test_greet.py"
expect "owned: building only owned files passes" 0 "owned: 2 changed" -- chk --owned "$(wt 0001-greet)"
expect "structure: root check with a live worktree passes" 0 "0 error" -- chk
git -C "$(wt 0001-greet)" add -A; git -C "$(wt 0001-greet)" commit -qm build
expect "owned: after the builder COMMITS, the default base still sees the build" 0 "owned: 2 changed" -- chk --owned "$(wt 0001-greet)"
expect "owned: committed build verified with --base main" 0 "owned: 2 changed" -- chk --owned "$(wt 0001-greet)" --base main
expect "base-of: prints the commit the branch left main at, and nothing else" 0 "^$(git -C "$R" rev-parse main)$" -- chk --base-of "$(wt 0001-greet)"
expect "base-of: a path that isn't a worktree is refused" 1 "isn't a worktree" -- chk --base-of "$R"
# close: move to done with banner + changelog line
WT="$(wt 0001-greet)"; git -C "$WT" mv workflow/specs/0001-greet.md workflow/specs/done/0001-greet.md
printf '\n> **Frozen record.** Finished 2026-11-24.\n' >> "$WT/workflow/specs/done/0001-greet.md"
sedi 's/- \*\*Status:\*\* building/- **Status:** done/' "$WT/workflow/specs/done/0001-greet.md"
git -C "$WT" add -A; git -C "$WT" commit -qm close
expect "closed spec in the worktree: root check still clean" 0 "0 error" -- chk
# a pull request's review round comes after the close: the docs are committed, and the spec sits in done/
echo "- 0001 greet" >> "$WT/workflow/CHANGELOG.md"; git -C "$WT" add -A; git -C "$WT" commit -qm docs
expect "owned: after the close, the default base would count the docs, so it asks for --base HEAD" 1 "pass --base HEAD" -- chk --owned "$WT"
echo "def hi(): return 'hello'" > "$WT/src/greet.py"
expect "owned: a review round after the close is measured from the last commit" 0 "owned: 1 changed file\(s\); workflow/specs/done/0001-greet.md" -- chk --owned "$WT" --base HEAD
echo evil > "$WT/package.json"
expect "owned: …and still holds the builder to the spec" 1 "package.json changed, but" -- chk --owned "$WT" --base HEAD
rm "$WT/package.json"; sedi 's|"src/greet.py"|"src/"|' "$WT/workflow/specs/done/0001-greet.md"
expect "owned: a closed spec's Contract is still the one first committed" 1 "changed since it was committed" -- chk --owned "$WT" --base HEAD
git -C "$WT" checkout -q -- .
gitc merge -q --ff-only spec/0001-greet; gitc worktree remove --force ".worktrees/0001-greet"; gitc branch -q -d spec/0001-greet
expect "after merge + worktree removal: clean, 0 warnings" 0 "0 error\(s\), 0 warning" -- chk

echo "== 2. --owned attacks =="
fresh own
start_spec 0001-a '"src/a.py"'
WT="$(wt 0001-a)"; mkdir -p "$WT/src"; echo a > "$WT/src/a.py"
echo evil > "$WT/package.json"
expect "unowned new file is an error" 1 "package.json changed, but" -- chk --owned "$WT"
rm "$WT/package.json"
git -C "$WT" rm -q --cached workflow/specs/0001-a.md >/dev/null 2>&1; git -C "$WT" reset -q --hard; mkdir -p "$WT/src"; echo a > "$WT/src/a.py"
echo x > "$WT/AGENTS.md"
expect "editing AGENTS.md from a build is an error (unowned)" 1 "AGENTS.md changed" -- chk --owned "$WT"
git -C "$WT" checkout -q -- AGENTS.md
rm "$WT/workflow/PROJECT.md"
expect "DELETING an unowned file is caught" 1 "PROJECT.md changed" -- chk --owned "$WT"
git -C "$WT" checkout -q -- workflow/PROJECT.md
# the committed-widening attack: builder edits the Contract and COMMITS, then touches an unowned file
sedi 's|"src/a.py"|"src/a.py", "package.json"|' "$WT/workflow/specs/0001-a.md"; echo evil > "$WT/package.json"
git -C "$WT" add -A; git -C "$WT" commit -qm "builder widens its own contract"
expect "widening the Contract in a builder COMMIT is caught (spec 'as committed' = first commit)" 1 "" -- chk --owned "$WT" --base main
git -C "$WT" reset -q --hard main >/dev/null 2>&1
echo "-- filenames git would quote --"
start_spec 0002-b '"docs/café.md", "docs/a b.md"'
WT="$(wt 0002-b)"; mkdir -p "$WT/docs"; echo 1 > "$WT/docs/café.md"; echo 1 > "$WT/docs/a b.md"
expect "owned unicode + space filenames are matched" 0 "owned: 2 changed" -- chk --owned "$WT"
expect "fast: untracked unicode filename doesn't crash (a spec branch is refused as workflow)" 1 "workflow itself" -- chk --fast "$WT"
git -C "$WT" add -A; git -C "$WT" commit -qm "add"; echo 2 >> "$WT/docs/café.md"
expect "owned: a TRACKED non-ASCII file modified later is matched, not reported unowned" 0 "owned: 2 changed" -- chk --owned "$WT"
start_spec 0004-q '"docs/say \"hi\".md"'; mkdir -p "$(wt 0004-q)/docs"; echo 1 > "$(wt 0004-q)/docs/say \"hi\".md"
expect "owned: a filename containing a double quote" 0 "owned: 1 changed" -- chk --owned "$(wt 0004-q)"
start_spec 0006-t '"tab\there.txt"'; printf 1 > "$(printf '%s/tab\there.txt' "$(wt 0006-t)")"
expect "owned: a filename containing a TAB" 0 "owned: 1 changed" -- chk --owned "$(wt 0006-t)"
git -C "$(wt 0006-t)" add -A; git -C "$(wt 0006-t)" commit -qm tab; printf 2 >> "$(wt 0006-t)/tab	here.txt"
expect "owned: a TRACKED file with a TAB in its name, modified" 0 "owned: 1 changed" -- chk --owned "$(wt 0006-t)"
start_spec 0005-s '"s.txt"'; echo 1 > "$(wt 0005-s)/s.txt"; sedi 's/Status:\*\* building/Status:** review/' "$(wt 0005-s)/workflow/specs/0005-s.md"
git -C "$(wt 0005-s)" add -A; git -C "$(wt 0005-s)" commit -qm "status moves on"
expect "owned: a later commit that only moves Status still passes" 0 "owned: 1 changed" -- chk --owned "$(wt 0005-s)" --base main
echo "-- misc --"
expect "owned: a path that isn't a worktree is refused" 1 "isn't a worktree" -- chk --owned "$R"
expect "owned: worktree of a non-spec name is refused" 1 "isn't a spec's worktree" -- bash -c "git -C $R worktree add -q .worktrees/fixit -b fast/fixit; python3 $R/workflow/tools/slop_check.py $R --owned $R/.worktrees/fixit"
expect "owned: no spec file for the number" 1 "no spec 0009 in" -- bash -c "git -C $R worktree add -q .worktrees/0009-x -b spec/0009-x; python3 $R/workflow/tools/slop_check.py $R --owned $R/.worktrees/0009-x"
start_spec 0003-c '"c.txt"'; echo 1 > "$(wt 0003-c)/c.txt"; WT="$(wt 0003-c)"
expect "owned: relative worktree path works" 0 "owned" -- bash -c "cd $R && python3 workflow/tools/slop_check.py . --owned .worktrees/0003-c"
expect "owned: trailing slash on the worktree path works" 0 "owned" -- chk --owned "$WT/"

echo "== 3. fast lane =="
fresh fast
mk() { git -C "$R" worktree add -q ".worktrees/$1" -b "fast/$1"; echo "$R/.worktrees/$1"; }
L=$(mk l1); lines 40 > "$L/a.txt"
expect "exactly 40 lines, 1 file: passes (boundary)" 0 "fast: 40 changed" -- chk --fast "$L"
lines 41 > "$L/a.txt"
expect "41 lines: over the limit" 1 "41 changed lines, over" -- chk --fast "$L"
L=$(mk l2); for i in 1 2 3; do echo x > "$L/f$i.txt"; done
expect "3 files: passes (boundary)" 0 "3 file" -- chk --fast "$L"
echo x > "$L/f4.txt"
expect "4 files: over the limit" 1 "4 files changed, over" -- chk --fast "$L"
L=$(mk l3); mkdir -p "$L/sub"; echo '{}' > "$L/sub/package.json"
expect "never-fast matches a nested basename (sub/package.json)" 1 "never-fast path 'package.json'" -- chk --fast "$L"
L=$(mk l4); mkdir -p "$L/.github/workflows"; echo y > "$L/.github/workflows/ci.yml"
expect "never-fast folder glob (.github/)" 1 "never-fast path '.github/'" -- chk --fast "$L"
L=$(mk l5); mkdir -p "$L/app/migrations"; echo y > "$L/app/migrations/1.sql"
expect "never-fast folder glob matches deep (app/migrations/)" 1 "never-fast" -- chk --fast "$L"
L=$(mk l6); mkdir -p "$L/not_migrations"; echo y > "$L/not_migrations/1.sql"
expect "…but not a lookalike folder (not_migrations/)" 0 "fast:" -- chk --fast "$L"
L=$(mk l7); printf "GIF89a\0\1\2\0" > "$L/blob.bin"
expect "binary file takes a spec (an ERROR on its own)" 1 "blob.bin is a binary file" -- chk --fast "$L"
L=$(mk l8)
expect "no changes at all is an error, not a pass" 1 "no changes against" -- chk --fast "$L"
expect "never-fast: '**/migrations/**' matches a root-level migrations/ file" 0 "" -- env PYTHONDONTWRITEBYTECODE=1 python3 -c "import sys; sys.path.insert(0,'$SKILL/scripts'); import slop_check as y; assert y.matches('migrations/001.sql','**/migrations/**') and y.matches('src/secrets/k','src/**/secrets/*') and y.matches('a/b/migrations/x','**/migrations/') and not y.matches('not_migrations/x','**/migrations/**')"
L=$(mk l9); echo "a" > "$L/z.txt"; git -C "$L" add -A; git -C "$L" commit -qm c
expect "committed fast change: the default base measures it, and warns about the commit" 0 "WARN .*1 commit" -- chk --fast "$L"
expect "committed fast change: --base main measures it" 0 "fast: 1 changed" -- chk --fast "$L" --base main
# deletions count
L=$(mk l10); git -C "$L" rm -q AGENTS.md
expect "deleting AGENTS.md: is the fast lane willing to touch the rules file?" 1 "" -- chk --fast "$L"
git -C "$L" checkout -q HEAD -- AGENTS.md
L=$(mk l11); echo "- loosened" >> "$L/workflow/PROJECT.md"
expect "fast edit of workflow/PROJECT.md (the never-fast list itself) is refused" 1 "" -- chk --fast "$L"
L=$(mk l12); sedi 's/"max_lines": 40/"max_lines": 4000/' "$L/workflow/team/fast-lane.md"
expect "fast edit that raises its own limit in team/fast-lane.md is refused" 1 "" -- chk --fast "$L"
expect "fast worktree outside .worktrees/ is refused" 1 "isn't a worktree" -- chk --fast "$R"
echo "-- tampering with the lane's config from inside the worktree can't help --"
L=$(mk l13); sedi 's/"package.json", //' "$L/workflow/PROJECT.md"; echo '{}' > "$L/package.json"
expect "removing package.json from never_fast inside the worktree still blocks it" 1 "never-fast path 'package.json'" -- chk --fast "$L"
L=$(mk l14); printf -- '- 2026-11-24 · fast · x\n' >> "$L/workflow/CHANGELOG.md"; echo y > "$L/y.txt"
expect "fast: the changelog line is allowed and not counted" 0 "fast: 1 changed" -- chk --fast "$L"
L=$(mk l15); mkdir -p "$L/docs"; echo y > "$L/docs/AGENTS.md"
expect "fast: a nested docs/AGENTS.md is not the rules file" 0 "fast: 1 changed" -- chk --fast "$L"
L=$(mk l16); echo y >> "$L/workflow/tools/slop_check.py"
expect "fast: editing the checker itself takes a spec" 1 "part of the workflow" -- chk --fast "$L"
echo "-- fast streak --"
for i in 1 2 3 4; do printf -- '- 2026-11-24 · fast · change %s\n' $i >> "$R/workflow/CHANGELOG.md"; done
expect "4 fast changes in a day warns" 0 "4 fast changes on 2026-11-24" -- chk
for i in 1 2 3; do printf -- '- 2026-11-22 · [web] · fast · y%s\n' $i >> "$R/workflow/CHANGELOG.md"; done
expect "exactly 3 fast changes on a date does not warn" 0 "" -- bash -c "! $C $R | grep -q '3 fast changes'"
expect "…and the 4-change date still does, tagged by project when it has one" 0 "4 fast changes on 2026-11-24" -- chk
printf -- '- 2026-11-21 · [web] · fast · a\n- 2026-11-21 · [web] · fast · b\n- 2026-11-21 · [web] · fast · c\n- 2026-11-21 · [web] · fast · d\n' >> "$R/workflow/CHANGELOG.md"
expect "a tagged streak names the project" 0 "4 fast changes to web on 2026-11-21" -- chk

echo "== 4. structure & status =="
fresh st
echo "Status values the template lists: draft | approved | building | review | docs | done"
spec_text 0001 Building '"src/x"' > "$R/workflow/specs/0001-x.md"
spec_text 0002 bulding  '"src/x"' > "$R/workflow/specs/0002-y.md"
expect "a spec whose Status is not one of the six words is flagged" 1 "Status" -- chk
spec_text 0001 building '"src/x.py"' > "$R/workflow/specs/0001-x.md"; spec_text 0002 Building '"src/x.py"' > "$R/workflow/specs/0002-y.md"
expect "a mistyped Status ('Building') must not hide two specs owning one file" 1 "both running|Status" -- chk
rm "$R/workflow/specs/0001-x.md" "$R/workflow/specs/0002-y.md"
echo "# no status" > "$R/workflow/specs/0003-nostatus.md"
expect "a spec with no Status line at all is flagged" 1 "Status is 'missing'" -- chk
rm "$R/workflow/specs/0003-nostatus.md"
spec_text 0001 building '"src/x/sub.py"' > "$R/workflow/specs/0001-x.md"; spec_text 0002 review '"src/x/"' > "$R/workflow/specs/0002-y.md"
expect "overlap needs only the running states: 'review' + 'building' sharing a prefix" 1 "both running" -- chk
rm "$R/workflow/specs/0002-y.md"; spec_text 0002 docs '"src/x/"' > "$R/workflow/specs/0002-y.md"
expect "'docs' state counts as running" 1 "both running" -- chk
rm "$R/workflow/specs/0002-y.md"; spec_text 0002 approved '"src/x/"' > "$R/workflow/specs/0002-y.md"
expect "'approved' doesn't count as running" 0 "0 error" -- chk
rm "$R/workflow/specs/0002-y.md"
spec_text 0007 done '"src/x.py"' > "$R/workflow/specs/0007-z.md"
expect "Status done outside specs/done/ is an error" 1 "move it to" -- chk
rm "$R/workflow/specs/0007-z.md"
spec_text 0002 building '"docs/", "src/x/sub.py"' > "$R/workflow/specs/0002-y.md"
expect "overlap on just one of a spec's several owned paths is still caught" 1 "0001-x and 0002-y are both running and both own src/x/sub.py" -- chk
rm "$R/workflow/specs/0002-y.md"
echo "-- a stale copy of a finished spec in an old worktree must not make it unfinished --"
printf '# 0008: a\n\n> **Frozen record.**\n' > "$R/workflow/specs/done/0008-a.md"
git -C "$R" worktree add -q .worktrees/0008-a -b spec/0008-a; mkdir -p "$R/.worktrees/0008-a/workflow/specs"
spec_text 0008 building '"x.txt"' > "$R/.worktrees/0008-a/workflow/specs/0008-a.md"
spec_text 0009 building '"y.txt"' '"0008"' > "$R/workflow/specs/0009-b.md"
expect "a dependency that is done on main stays done despite an old branch's copy" 0 "0 error" -- chk
rm -rf "$R/workflow/specs/done/0008-a.md" "$R/workflow/specs/0009-b.md"; git -C "$R" worktree remove --force .worktrees/0008-a; git -C "$R" branch -q -D spec/0008-a
echo "-- spec number clash between specs/ and specs/done/ --"
spec_text 0001 done '"src/x"' > "$R/workflow/specs/done/0001-old.md"
expect "same number in specs/ and specs/done/ is an error" 1 "number 0001 used twice" -- chk
rm "$R/workflow/specs/done/0001-old.md" "$R/workflow/specs/0001-x.md"
printf '# 0005: old\n- **Status:** done\n' > "$R/workflow/specs/done/0005-old.md"
expect "done spec without the frozen-record banner warns" 0 "no frozen-record banner" -- chk
rm "$R/workflow/specs/done/0005-old.md"
echo "-- decisions --"
printf '# 0001: a\n' > "$R/workflow/decisions/0001-a.md"; printf '# 0001: b\n' > "$R/workflow/decisions/0001-b.md"
printf '\n- [0001](0001-a.md)\n- [0001](0001-b.md)\n' >> "$R/workflow/decisions/README.md"
expect "two records with one number (both indexed, so only the clash is wrong)" 1 "decisions: 0001 used twice" -- chk
sedi '/0001-b.md/d' "$R/workflow/decisions/README.md"
rm "$R/workflow/decisions/0001-b.md"; sedi '/0001-a.md/d' "$R/workflow/decisions/README.md"
expect "record not in the index: error" 1 "index doesn't list 0001-a.md" -- chk
printf '\n- [0001](0001-a.md)\n- [0002](0002-gone.md)\n' >> "$R/workflow/decisions/README.md"
expect "index link to a missing file: error" 1 "index links 0002-gone.md" -- chk
rm "$R/workflow/decisions/0001-a.md"; sedi '/0001-a.md/d;/0002-gone/d' "$R/workflow/decisions/README.md"
echo "-- required pieces: remove each, expect an error naming it --"
for f in AGENTS.md workflow/CHANGELOG.md workflow/decisions/README.md workflow/specs/TEMPLATE.md workflow/specs/BACKLOG.md workflow/team/README.md workflow/team/coordinator.md workflow/team/fast-lane.md workflow/team/builder.md workflow/team/reviewer.md workflow/team/checker.md workflow/team/researcher.md workflow/team/documenter.md workflow/PROJECT.md .gitignore; do
  mv "$R/$f" "$R/$f.bak"; expect "missing $f" 1 "missing $f|$f: no" -- chk; mv "$R/$f.bak" "$R/$f"; done
mv "$R/workflow/specs/done" "$R/done.bak"; expect "missing specs/done" 1 "missing workflow/specs/done" -- chk; mv "$R/done.bak" "$R/workflow/specs/done"
echo "-- rules file --"
cp "$R/AGENTS.md" "$R/AGENTS.bak"
sedi 's/^## Rules/## Notes/' "$R/AGENTS.md"; expect "no '## Rules' heading" 1 "no '## Rules'" -- chk; cp "$R/AGENTS.bak" "$R/AGENTS.md"
sedi 's/^## How the rules hold/## Whatever/' "$R/AGENTS.md"; expect "no 'How the rules hold' heading" 1 "How the rules hold" -- chk; cp "$R/AGENTS.bak" "$R/AGENTS.md"
sedi 's/slop template v1 (single)/slop template v9 (single)/' "$R/AGENTS.md"; expect "newer-than-checker template: not an error" 0 "" -- chk; cp "$R/AGENTS.bak" "$R/AGENTS.md"
: > "$R/AGENTS.md"; expect "empty AGENTS.md: errors, no crash" 1 "no '## Rules'" -- chk; cp "$R/AGENTS.bak" "$R/AGENTS.md"
echo "-- gitignore --"
printf '' > "$R/.gitignore"; expect "single: .gitignore without .worktrees is an error" 1 "no '.worktrees/' line" -- chk
printf '.worktrees\n' > "$R/.gitignore"; expect "single: '.worktrees' (no slash) accepted" 0 "" -- chk
printf '/.worktrees/\n' > "$R/.gitignore"; expect "single: '/.worktrees/' accepted" 0 "" -- chk
echo "-- team file --"
cp "$R/workflow/team/README.md" "$R/team.bak"
sedi 's/^| fast | /| session | /' "$R/workflow/team/README.md"; expect "model named 'session' is refused" 1 "can't be called 'session'" -- chk; cp "$R/team.bak" "$R/workflow/team/README.md"
sedi 's/^| researcher .*/| researcher |/' "$R/workflow/team/README.md"; expect "a role row with no model cell" 1 "researcher runs on ''" -- chk; cp "$R/team.bak" "$R/workflow/team/README.md"
sedi '/^| researcher /d' "$R/workflow/team/README.md"; expect "role row missing" 1 "no row for researcher" -- chk; cp "$R/team.bak" "$R/workflow/team/README.md"
sedi 's/^## Picking a model/## Something else/' "$R/workflow/team/README.md"; expect "'pick' with no 'Picking a model' section" 1 "Picking a model" -- chk; cp "$R/team.bak" "$R/workflow/team/README.md"
sedi 's/^| fast | `m-s` | subagent |$/| fast | `m-s` |/' "$R/workflow/team/README.md"; expect "a models row with no runner cell" 1 "model fast runs with ''" -- chk; cp "$R/team.bak" "$R/workflow/team/README.md"
echo "-- harness pointer files --"
echo "my own notes" > "$R/CLAUDE.md"; expect "CLAUDE.md that doesn't point to AGENTS.md is a warning, not an error" 0 "^WARN  CLAUDE.md doesn't point to AGENTS.md" -- chk
echo "@AGENTS.md" > "$R/CLAUDE.md"; expect "CLAUDE.md that points to AGENTS.md is clean" 0 "0 error\(s\), 0 warning" -- chk
echo "see AGENTS.md" > "$R/GEMINI.md"; expect "GEMINI.md is checked the same way" 0 "0 error\(s\), 0 warning" -- chk
rm "$R/CLAUDE.md" "$R/GEMINI.md"
echo "-- placeholders --"
echo '{{NAME}}' >> "$R/workflow/team/builder.md"; expect "unrendered {{PLACEHOLDER}} is an error" 1 "unrendered template placeholder" -- chk
sedi '/{{NAME}}/d' "$R/workflow/team/builder.md"
echo 'TODO(slop): fill' >> "$R/workflow/team/builder.md"; expect "TODO(slop) is only a warning" 0 "TODO left" -- chk
sedi '/TODO(slop)/d' "$R/workflow/team/builder.md"
echo "-- project file --"
cp "$R/workflow/PROJECT.md" "$R/proj.bak"
sedi 's/"never_fast": .*/"never_fast": []/' "$R/workflow/PROJECT.md"; expect "no never-fast paths: warns that the lane is off" 0 "fast lane is off" -- chk
expect "…and --fast then refuses everything" 1 "lists no never-fast paths" -- bash -c "git -C $R worktree add -q .worktrees/zz -b fast/zz; echo x > $R/.worktrees/zz/f; python3 $R/workflow/tools/slop_check.py $R --fast $R/.worktrees/zz"
git -C "$R" worktree remove --force .worktrees/zz; git -C "$R" branch -q -D fast/zz
cp "$R/proj.bak" "$R/workflow/PROJECT.md"
sedi 's/^## Exceptions to the rules/## Exceptions/' "$R/workflow/PROJECT.md"; expect "renamed Exceptions heading is an error (can't hide exceptions)" 1 "Exceptions to the rules" -- chk; cp "$R/proj.bak" "$R/workflow/PROJECT.md"
printf '\n- Dropped the coverage rule.\n' >> "$R/workflow/PROJECT.md"
python3 - "$R/workflow/PROJECT.md" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); s=s.replace("- None.\n","- Dropped the coverage rule.\n",1); open(p,"w").write(s)
PY
expect "an exception bullet with no decision citation is an error" 1 "exception without a decision record" -- chk; cp "$R/proj.bak" "$R/workflow/PROJECT.md"
python3 - "$R/workflow/PROJECT.md" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read(); s=s.replace("- None.\n","- Looser thing, decision 0042.\n",1); open(p,"w").write(s)
PY
printf '# 0042: Looser\n' > "$R/workflow/decisions/0042-looser.md"; printf '\n- [0042](0042-looser.md)\n' >> "$R/workflow/decisions/README.md"
expect "single mode: an exception citing a real decision is clean (no scope to warn about)" 0 "0 error\(s\), 0 warning" -- chk
rm "$R/workflow/decisions/0042-looser.md"; sedi '/0042-looser/d' "$R/workflow/decisions/README.md"
expect "an exception citing a decision that doesn't exist is an error" 1 "decision 0042, which doesn't exist" -- chk; cp "$R/proj.bak" "$R/workflow/PROJECT.md"

echo "== 4b. Contract shapes (an approved spec's problems are errors) =="
fresh cs
SP="$R/workflow/specs/0001-c.md"
contract_err() { # NAME PATTERN BODY : an approved spec whose Contract section is BODY
  printf '# 0001: C\n\n- **Status:** approved\n\n## Summary\n\n- **What:** w\n- **Why:** y\n- **Touches:** t\n- **Not doing:** nothing\n- **Worth a look:** nothing unusual\n\n## Contract\n\n%s\n\n## Goal\n\nT.\n' "$3" > "$SP"
  expect "$1" 1 "$2" -- chk; }
contract_err "no json block" "needs exactly one \`\`\`json block, not 0" "just words"
contract_err "two json blocks" "needs exactly one \`\`\`json block, not 2" "$(printf '```json\n{}\n```\n```json\n{}\n```')"
contract_err "a JSON array" "must be a JSON object" '```json
[]
```'
contract_err "an empty 'owned'" "'owned' lists no paths" '```json
{"owned": [], "depends_on": [], "exceptions": []}
```'
contract_err "a missing field" "has no 'exceptions'" '```json
{"owned": ["a"], "depends_on": []}
```'
contract_err "an owned path with ./" "isn't plain" '```json
{"owned": ["./a"], "depends_on": [], "exceptions": []}
```'
contract_err "an owned path with .." "isn't plain" '```json
{"owned": ["a/../b"], "depends_on": [], "exceptions": []}
```'
contract_err "an absolute owned path" "isn't plain" '```json
{"owned": ["/a"], "depends_on": [], "exceptions": []}
```'
contract_err "a glob in owned" "isn't plain" '```json
{"owned": ["src/*.py"], "depends_on": [], "exceptions": []}
```'
contract_err "an owned path listed twice" "lists 'a' twice" '```json
{"owned": ["a", "a"], "depends_on": [], "exceptions": []}
```'
contract_err "a depends_on that isn't four digits" "isn't a four-digit number" '```json
{"owned": ["a"], "depends_on": ["12"], "exceptions": []}
```'
contract_err "an exceptions entry that isn't four digits" "isn't a four-digit number" '```json
{"owned": ["a"], "depends_on": [], "exceptions": ["12"]}
```'
contract_err "owned that isn't a list of strings" "must be a list of strings" '```json
{"owned": "a", "depends_on": [], "exceptions": []}
```'
contract_err "a spec that depends on itself" "depends on 0001, which isn't another spec" '```json
{"owned": ["a"], "depends_on": ["0001"], "exceptions": []}
```'
printf '# 0001: C\n\n- **Status:** draft\n\n## Contract\n\njust words\n' > "$SP"
expect "the same Contract problem in a draft is only a warning" 0 "WARN .*needs exactly one" -- chk
rm "$SP"

echo "== 4c. the Summary (what the user approves from) =="
FULL='## Summary

- **What:** w
- **Why:** y
- **Touches:** t
- **Not doing:** nothing
- **Worth a look:** nothing unusual

'
summary_err() { # NAME PATTERN SUMMARY_SECTION : an approved spec, sound but for its Summary section
  spec_text 0001 approved '"a"' > "$SP"
  python3 -c 'import re, sys
p, new = sys.argv[1], sys.argv[2]; s = open(p).read()
open(p, "w").write(re.sub(r"## Summary\n.*?(?=## Contract)", lambda m: new, s, flags=re.S))' "$SP" "$3"
  expect "$1" 1 "$2" -- chk; }
spec_text 0001 approved '"a"' > "$SP"
expect "an approved spec with a filled-in Summary is clean" 0 "0 error\(s\), 0 warning" -- chk
summary_err "no Summary section" "0001-c.md: no '## Summary' section" ""
for label in "What" "Why" "Touches" "Not doing" "Worth a look"; do
  summary_err "a Summary without its '$label' line" "the Summary has no '\*\*$label:\*\*' line" "$(printf '%s' "$FULL" | grep -v "^- \*\*$label:")"$'\n\n'
  summary_err "a Summary whose '$label' is still the template's" "the Summary's '$label' isn't filled in" "$(printf '%s' "$FULL" | sed "s/^- \*\*$label:\*\* .*/- **$label:** … (what to write)/")"$'\n\n'
done
summary_err "a Summary line left empty" "the Summary's 'Why' isn't filled in" "$(printf '%s' "$FULL" | sed 's/^- \*\*Why:\*\* .*/- **Why:**/')"$'\n\n'
summary_err "a label outside the Summary doesn't count" "the Summary has no '\*\*What:\*\*' line" "$(printf '%s' "$FULL" | grep -v '^- \*\*What:')"$'\n\n## Goal\n\n- **What:** w\n\n'
sedi 's/Status:\*\* approved/Status:** draft/' "$SP"
expect "the same Summary problem in a draft is only a warning" 0 "WARN .*the Summary has no '\*\*What:\*\*' line" -- chk
sed -e 's/^# NNNN: Title/# 0001: C/' -e 's/^- \*\*Status:\*\* draft[^(]*/- **Status:** approved /' "$R/workflow/specs/TEMPLATE.md" > "$SP"
for label in "What" "Why" "Touches" "Not doing" "Worth a look"; do
  expect "the template's own '$label' line counts as unfilled" 1 "the Summary's '$label' isn't filled in" -- chk
done
echo "-- an exception the Contract lists is named on the Summary's 'Worth a look' line --"
cp "$R/workflow/PROJECT.md" "$R/proj.bak"; cp "$R/workflow/decisions/README.md" "$R/dec.bak"
python3 -c 'import sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(s.replace("- None.\n","- Looser thing, decision 0042.\n",1))' "$R/workflow/PROJECT.md"
printf '# 0042: Looser\n' > "$R/workflow/decisions/0042-looser.md"; printf '\n- [0042](0042-looser.md)\n' >> "$R/workflow/decisions/README.md"
worth() { # NAME WANT_EXIT PATTERN LINE [WHY] : an approved spec with exception 0042, its 'Worth a look' line set to LINE
  spec_text 0001 approved '"a"' '' '"0042"' > "$SP"
  sedi "s/^- \*\*Worth a look:\*\* .*/- **Worth a look:** $4/" "$SP"; [ -z "${5:-}" ] || sedi "s/^- \*\*Why:\*\* .*/- **Why:** $5/" "$SP"
  expect "$1" "$2" "$3" -- chk; }
worth "an exception named on 'Worth a look' is clean" 0 "0 error\(s\), 0 warning" "loosens the coverage rule (decision 0042)"
worth "an exception 'Worth a look' doesn't name is an error" 1 "0001-c.md: exception 0042 isn't named on the Summary's 'Worth a look' line" "nothing unusual"
worth "an exception named elsewhere in the Summary doesn't count" 1 "exception 0042 isn't named on the Summary's 'Worth a look' line" "nothing unusual" "decision 0042 allows it"
worth "a longer number that contains the exception's doesn't count" 1 "exception 0042 isn't named on the Summary's 'Worth a look' line" "see ticket 100425"
spec_text 0001 approved '"a"' '' '"0042"' > "$SP"; sedi '/^- \*\*Worth a look:/d' "$SP"
expect "an exception with no 'Worth a look' line to name it is an error" 1 "exception 0042 isn't named on the Summary's 'Worth a look' line" -- chk
spec_text 0001 draft '"a"' '' '"0042"' > "$SP"; sedi "s/^- \*\*Worth a look:\*\* .*/- **Worth a look:** nothing unusual/" "$SP"
expect "a draft isn't held to it yet" 0 "0 error\(s\), 0 warning" -- chk
rm "$SP" "$R/workflow/decisions/0042-looser.md"; cp "$R/proj.bak" "$R/workflow/PROJECT.md"; cp "$R/dec.bak" "$R/workflow/decisions/README.md"; rm "$R/proj.bak" "$R/dec.bak"
echo "-- --owned refuses a spec whose committed Contract is broken --"
start_spec 0001-b '"src/*.py"'; echo x > "$(wt 0001-b)/f.txt"
expect "--owned names the Contract problem and stops" 1 "--owned: workflow/specs/0001-b.md: .*isn't plain" -- chk --owned "$(wt 0001-b)"

echo "== 5. robustness =="
fresh rb
expect "root that doesn't exist: clean error, no traceback" 1 "can't tell which mode" -- python3 "$R/workflow/tools/slop_check.py" /no/such/dir
EMPTY="$W/empty"; mkdir -p "$EMPTY"
expect "empty folder: says it can't tell the mode" 1 "can't tell which mode" -- python3 "$R/workflow/tools/slop_check.py" "$EMPTY"
expect "empty folder with --mode single reports missing files, no crash" 1 "missing AGENTS.md" -- python3 "$R/workflow/tools/slop_check.py" "$EMPTY" --mode single
expect "mode guessed from layout when the version line is gone" 0 "^single:" -- bash -c "grep -v 'slop template v' $R/AGENTS.md > $R/A.tmp; mv $R/A.tmp $R/AGENTS.md; python3 $R/workflow/tools/slop_check.py $R"
git -C "$R" checkout -q AGENTS.md
printf '\xff\xfe\x00bad' > "$R/workflow/specs/0001-bin.md"
expect "a non-UTF-8 spec file doesn't crash the checker" 0 "" -- bash -c "python3 $R/workflow/tools/slop_check.py $R; [ \$? -le 1 ]"
rm "$R/workflow/specs/0001-bin.md"
mkdir "$R/workflow/specs/0002-dir.md"
expect "a DIRECTORY named like a spec doesn't crash" 0 "" -- bash -c "python3 $R/workflow/tools/slop_check.py $R 2>&1 | grep -q Traceback && exit 1; exit 0"
rmdir "$R/workflow/specs/0002-dir.md"
before=$(git -C "$R" status --porcelain | cksum); chk >/dev/null 2>&1; chk --fast "$R" >/dev/null 2>&1
expect "checker is read-only: working tree unchanged after runs" 0 "" -- bash -c "[ \"$before\" = \"\$(git -C $R status --porcelain | cksum)\" ]"
expect "no __pycache__ left by the checker" 0 "" -- bash -c "[ -z \"\$(find $R -name __pycache__)\" ]"
a=$(chk 2>&1); b=$(chk 2>&1)
expect "output is deterministic" 0 "" -- bash -c "[ \"$(echo "$a" | cksum)\" = \"$(echo "$b" | cksum)\" ]"
expect "installed checker is byte-identical to the skill's" 0 "" -- cmp "$SKILL/scripts/slop_check.py" "$R/workflow/tools/slop_check.py"

echo "== 6. where a worktree's own work starts =="
fresh base
start_spec 0001-a '"src/a.py"'; A="$(wt 0001-a)"; mkdir -p "$A/src"; echo a > "$A/src/a.py"
expect "a --base git can't read stops --owned instead of emptying the diff" 1 "--base nosuch isn't a commit" -- chk --owned "$A" --base nosuch
git -C "$A" add -A; git -C "$A" commit -qm build
git -C "$A" mv workflow/specs/0001-a.md workflow/specs/done/0001-a.md; sedi 's/Status:\*\* building/Status:** done/' "$A/workflow/specs/done/0001-a.md"
printf '\n> **Frozen record.** Finished.\n' >> "$A/workflow/specs/done/0001-a.md"; git -C "$A" add -A; git -C "$A" commit -qm close
gitc worktree add -q .worktrees/0002-b -b spec/0002-b spec/0001-a; B="$(wt 0002-b)"
spec_text 0002 building '"src/b.py"' '"0001"' > "$B/workflow/specs/0002-b.md"; git -C "$B" add -A; git -C "$B" commit -qm "spec 0002"
echo b > "$B/src/b.py"; T1="$(gitc rev-parse spec/0001-a)"
expect "a spec cut from another spec's unmerged branch is measured from its own start" 0 "owned: 1 changed" -- chk --owned "$B"
expect "…and --base-of says so: the earlier branch's tip, not main" 0 "^$T1$" -- chk --base-of "$B"
expect "…and the structure check accepts a dependency finished on its own branch" 0 "0 error" -- chk
expect "--base-of run from inside the worktree finds the repo around it" 0 "^$T1$" -- bash -c "cd $B && python3 workflow/tools/slop_check.py . --base-of ."
expect "…and takes a worktree path written from the repo's root" 0 "^$T1$" -- bash -c "cd $B && python3 workflow/tools/slop_check.py . --base-of .worktrees/0002-b"
expect "--owned run from inside the worktree works too" 0 "owned: 1 changed" -- bash -c "cd $B && python3 workflow/tools/slop_check.py . --owned ."
gitc reflog expire --expire=now --all
expect "without a reflog (another machine), the commit that added the spec still dates the start" 0 "^$T1$" -- chk --base-of "$B"
expect "a failed --base-of prints nothing to stdout, so \$(…) stays empty" 0 "" -- bash -c "[ -z \"\$(python3 $R/workflow/tools/slop_check.py $R --base-of $R 2>/dev/null)\" ]"
ln -s /no/such/target "$B/src/link"
expect "an untracked broken symlink is a changed file, not a crash" 1 "src/link changed, but" -- chk --owned "$B"
rm "$B/src/link"
L=$(mk r1); echo x > "$L/x.txt"; git -C "$L" add -A; git -C "$L" commit -qm c; gitc commit -q --allow-empty -m "main moves on"; git -C "$L" rebase -q main
expect "after a rebase the base is the new fork point, not where the branch was first cut" 0 "^$(gitc rev-parse main)$" -- chk --base-of "$L"
L=$(mk r2); ln -s /no/such/target "$L/link"
expect "fast: a symlink counts as one line" 0 "fast: 1 changed line" -- chk --fast "$L"
L=$(mk r3); mkdir "$L/inner"; git -C "$L/inner" init -q; git -C "$L/inner" commit -q --allow-empty -m i
expect "fast: a folder git lists whole (a nested repo) takes a spec" 1 "inner/ is a binary file or can't be read" -- chk --fast "$L"
L=$(mk r4); git -C "$L" checkout -q --orphan lone; git -C "$L" commit -q --allow-empty -m lone; echo x > "$L/x.txt"
expect "a worktree with no history in common has no start to guess: the check stops" 1 "can't tell where" -- chk --fast "$L"
L=$(mk r5); echo x > "$L/x.txt"; echo '{}' > "$L/package.json"; git -C "$L" add package.json
expect "a --base git can't read stops --fast too (it used to pass on the untracked files alone)" 1 "--base nosuch isn't a commit" -- chk --fast "$L" --base nosuch
L=$(mk r6); echo '{}' > "$L/Package.JSON"
expect "never-fast paths match whatever the case" 1 "never-fast path 'package.json'" -- chk --fast "$L"
expect "never-fast: '?' is one character and '[…]' a set, negated by '!'" 0 "" -- env PYTHONDONTWRITEBYTECODE=1 python3 -c "import sys; sys.path.insert(0,'$SKILL/scripts'); import slop_check as y; assert y.matches('v1.sql','v?.sql') and not y.matches('v12.sql','v?.sql') and y.matches('a1.lock','a[12].lock') and not y.matches('a3.lock','a[12].lock') and y.matches('a3.lock','a[!12].lock') and y.matches('a[.txt','a[.txt')"
L=$(mk r7); echo x > "$L/x.txt"; echo junk > "$(git -C "$L" rev-parse --absolute-git-dir)/index"
expect "fast: a diff git can't make stops the check; it isn't read as 'no changes'" 1 "git can't diff" -- chk --fast "$L"
echo junk > "$(git -C "$B" rev-parse --absolute-git-dir)/index"
expect "owned: the same" 1 "git can't diff" -- chk --owned "$B"

echo "== 7. the documenter's pass =="
fresh docs
start_spec 0001-d '"src/d.py"'; D="$(wt 0001-d)"; mkdir -p "$D/src"; echo "x = 1" > "$D/src/d.py"
expect "--docs before the build is committed is refused" 1 "the build isn't committed" -- chk --docs "$D"
git -C "$D" add -A; git -C "$D" commit -qm build
expect "--docs with nothing changed since the build passes" 0 "docs: 0 changed file\(s\), 0 outside the docs" -- chk --docs "$D"
echo "# Demo" > "$D/README.md"; echo "- now" >> "$D/workflow/PROJECT.md"; echo "- line" >> "$D/workflow/CHANGELOG.md"; printf '# 0001: d\n' > "$D/workflow/decisions/0001-d.md"
sedi 's/Status:\*\* building/Status:** docs/' "$D/workflow/specs/0001-d.md"
expect "docs, the project file, a decision record and the changelog are the documenter's" 0 "docs: 4 changed file\(s\), 0 outside the docs" -- chk --docs "$D"
grep -q "WARN" "$OUT" && fail "a docs-only pass asks for no re-check" || ok "a docs-only pass asks for no re-check"
echo "# why" >> "$D/src/d.py"
expect "a comment in a source file sends the build through its checks again" 0 "WARN  --docs: 1 file\(s\) outside the docs changed \(src/d.py\)" -- chk --docs "$D"
git -C "$D" checkout -q src/d.py
echo x >> "$D/workflow/team/builder.md"
expect "the workflow's own machinery isn't the documenter's to change" 1 "workflow/team/builder.md is part of the workflow itself" -- chk --docs "$D"
git -C "$D" checkout -q workflow/team/builder.md
sedi 's|"src/d.py"|"src/"|' "$D/workflow/specs/0001-d.md"
expect "nor is the spec's Contract" 1 "changed since it was committed" -- chk --docs "$D"
git -C "$D" checkout -q workflow/specs/0001-d.md
sedi 's/^- \*\*Checker:\*\* none/&\n- **Verified:** reviewer PASS (strong), checker PASS (fast), 1 round/' "$D/workflow/specs/0001-d.md"
printf -- '- **Verified:** reviewer PASS\n' >> "$D/workflow/specs/0001-d.md"
expect "the Verified line is the coordinator's to fill in" 0 "docs: 4 changed" -- chk --docs "$D"
# docs the build reads are source to this check, listed in the main checkout's project file
mkdir -p "$D/site"; echo "# page" > "$D/site/index.md"
expect "a doc nothing lists as built is a doc" 0 "docs: 5 changed file\(s\), 0 outside the docs" -- chk --docs "$D"
sedi 's|"built_docs": \[\]|"built_docs": ["site/"]|' "$R/workflow/PROJECT.md"
expect "a doc the build reads sends the build through its checks again" 0 "WARN  --docs: 1 file\(s\) outside the docs changed \(site/index.md\)" -- chk --docs "$D"
sedi 's|"built_docs": \["site/"\]|"built_docs": "site/"|' "$R/workflow/PROJECT.md"
expect "built_docs must be a list of globs" 1 "the built-docs block's 'built_docs' must be a list of globs" -- chk
gitc checkout -q workflow/PROJECT.md; rm -r "$D/site"
echo junk > "$(git -C "$D" rev-parse --absolute-git-dir)/index"
expect "docs: a diff git can't make stops the check" 1 "git can't diff" -- chk --docs "$D"
expect "--docs on a fast-lane worktree is refused: the lane has no documenter" 1 "isn't a spec's worktree" -- bash -c "git -C $R worktree add -q .worktrees/quick -b fast/quick; python3 $R/workflow/tools/slop_check.py $R --docs $R/.worktrees/quick"

echo "== 7b. a change to the workflow itself, on a meta branch =="
fresh meta
gitc worktree add -q .worktrees/models -b meta/models; M="$(wt models)"
sedi 's/^| reviewer | `strong` |/| reviewer | `fast` |/' "$M/workflow/team/README.md"
expect "the structure check runs on a meta worktree's own copy" 0 "^single: 0 error" -- $C "$M"
sedi 's/^| reviewer | `fast` |/| reviewer | `nosuch` |/' "$M/workflow/team/README.md"
expect "…and catches what the change broke there, before it merges" 1 "reviewer runs on 'nosuch'" -- $C "$M"
gitc worktree add -q .worktrees/0001-rules -b meta/0001-rules; M="$(wt 0001-rules)"
spec_text 0001 building '"AGENTS.md"' > "$M/workflow/specs/0001-rules.md"; git -C "$M" add -A; git -C "$M" commit -qm spec
echo "- A new rule." >> "$M/AGENTS.md"
expect "a workflow change with a spec is held to it by --owned" 0 "owned: 1 changed" -- chk --owned "$M"
echo x >> "$M/workflow/team/builder.md"
expect "…including what it doesn't own" 1 "workflow/team/builder.md changed, but" -- chk --owned "$M"

echo "== 8. a spec's life: ready, dropped, and what gets left behind =="
fresh life
spec_text 0001 ready '"src/x/"' > "$R/workflow/specs/0001-x.md"; spec_text 0002 building '"src/x/sub.py"' '"0001"' > "$R/workflow/specs/0002-y.md"
expect "a spec built on a ready one, and saying so, may share its files" 0 "0 error" -- chk
expect "a running spec sitting in the main checkout is flagged as stale" 0 "WARN  workflow/specs/0002-y.md: is building, but sits in the main checkout" -- chk
spec_text 0002 building '"src/x/sub.py"' > "$R/workflow/specs/0002-y.md"
expect "…but not without depending on it: a ready spec still holds its files" 1 "0001-x and 0002-y are both running" -- chk
spec_text 0002 building '"other.py"' '"0001"' > "$R/workflow/specs/0002-y.md"; spec_text 0001 docs '"src/x/"' > "$R/workflow/specs/0001-x.md"
expect "a dependency still in docs is not finished" 1 "the spec it depends on, 0001, is docs, not done" -- chk
rm "$R/workflow/specs/0002-y.md"; spec_text 0001 dropped '"src/x/"' > "$R/workflow/specs/0001-x.md"
expect "Status dropped outside specs/done/ is an error" 1 "Status is dropped, so move it to" -- chk
mv "$R/workflow/specs/0001-x.md" "$R/workflow/specs/done/"; printf '\n> **Frozen record.** Dropped.\n' >> "$R/workflow/specs/done/0001-x.md"
expect "a dropped spec in specs/done/ is a clean record" 0 "0 error\(s\), 0 warning" -- chk
spec_text 0002 approved '"a"' '"0001"' > "$R/workflow/specs/0002-y.md"
expect "nothing may depend on a dropped spec" 1 "depends on 0001, which was dropped" -- chk
rm "$R/workflow/specs/0002-y.md" "$R/workflow/specs/done/0001-x.md"
printf '# 0008: a\n\n> **Frozen record.**\n' > "$R/workflow/specs/done/0008-a.md"; gitc worktree add -q .worktrees/0008-a -b spec/0008-a
expect "a worktree whose spec is done on the main checkout is flagged as left behind" 0 "WARN  .worktrees/0008-a: spec 0008 is done; remove the worktree" -- chk
rm "$R/workflow/specs/done/0008-a.md"; mkdir -p "$R/.worktrees/0008-a/workflow/specs/done"; printf '# 0008: a\n\n> **Frozen record.**\n' > "$R/.worktrees/0008-a/workflow/specs/done/0008-a.md"
expect "…but one finished on its own branch is only waiting for its merge" 0 "0 error\(s\), 0 warning" -- chk

echo "== 9. numbers no checkout shows =="
fresh nums
expect "--next on a fresh setup" 0 "^next: spec 0001, decision 0001$" -- chk --next
start_spec 0003-p '"p.txt"'; printf '# 0002: d\n' > "$(wt 0003-p)/workflow/decisions/0002-d.md"; git -C "$(wt 0003-p)" add -A; git -C "$(wt 0003-p)" commit -qm d
expect "--next counts a worktree's specs and decisions" 0 "^next: spec 0004, decision 0003$" -- chk --next
gitc worktree remove --force .worktrees/0003-p
expect "--next still counts the branch once its worktree is gone" 0 "^next: spec 0004, decision 0003$" -- chk --next
spec_text 0003 draft '"q.txt"' > "$R/workflow/specs/0003-q.md"
expect "a number an unmerged branch also uses is warned about before it can clash" 0 "WARN  specs: number 0003 is also 0003-p.md on branch spec/0003-p" -- chk
printf '# 0002: mine\n' > "$R/workflow/decisions/0002-mine.md"; printf '\n- [0002](0002-mine.md)\n' >> "$R/workflow/decisions/README.md"
expect "…and so is a decision number" 0 "WARN  decisions: 0002 is also 0002-d.md on branch spec/0003-p" -- chk
gitc merge -q --ff-only spec/0003-p
expect "once that branch merges, the clash is an error" 1 "number 0003 used twice" -- chk

echo "== 10. exceptions, however they are written =="
fresh exc
printf '# 0042: Looser\n' > "$R/workflow/decisions/0042-looser.md"; printf '\n- [0042](0042-looser.md)\n' >> "$R/workflow/decisions/README.md"; cp "$R/workflow/PROJECT.md" "$R/proj.bak"
exc() { # NAME WANT PATTERN TEXT : the project file with TEXT where its exceptions list says "- None."
  cp "$R/proj.bak" "$R/workflow/PROJECT.md"; python3 -c 'import sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(s.replace("- None.\n", sys.argv[2] + "\n", 1))' "$R/workflow/PROJECT.md" "$4"
  expect "$1" "$2" "$3" -- chk; }
exc "'decision record 0042' in words" 0 "0 error\(s\), 0 warning" "- Generated code is not covered (decision record 0042)."
exc "a link on a wrapped line" 0 "0 error\(s\), 0 warning" "$(printf -- '- Generated code is not covered,\n  see [the record](decisions/0042-looser.md).')"
exc "a link whose text is the number" 0 "0 error\(s\), 0 warning" "- Generated code is not covered: [0042](x.md)"
exc "a date in brackets is not a citation" 0 "0 error\(s\), 0 warning" "- Generated code is not covered (2026-11-25), record 0042."
exc "a date alone cites nothing" 1 "exception without a decision record" "- Generated code is not covered (2026-11-25)."
exc "a * bullet with no record is still an exception" 1 "exception without a decision record: Generated" "* Generated code is not covered."
exc "a numbered item with no record" 1 "exception without a decision record" "1. Generated code is not covered."
exc "a table row with no record" 1 "exception without a decision record: Generated code not covered" "$(printf '| What | Why |\n|---|---|\n| Generated code | not covered |')"
exc "a table row that links its record" 0 "0 error\(s\), 0 warning" "$(printf '| What | Record |\n|---|---|\n| Generated code | [0042](decisions/0042-looser.md) |')"
exc "'None yet' is no exception" 0 "0 error\(s\), 0 warning" "- None yet."
exc "'None yet: …' with a note is refused, and told what to write" 1 "None yet: the first spec adds any. \(write a plain '- None.'" "- None yet: the first spec adds any."
exc "'None of …' is an exception, not an empty list" 1 "exception without a decision record: None of the coverage" "- None of the coverage rules cover generated code."
exc "a paragraph after the list isn't read as part of the last bullet" 1 "exception without a decision record: Generated code is not covered\.$" "$(printf -- '- Generated code is not covered.\n\nSee decision 0042 for something else.')"
cp "$R/proj.bak" "$R/workflow/PROJECT.md"

echo "== 11. the fast lane's settings =="
fresh flc
fl() { # NAME WANT PATTERN SED_EXPR FILE : one edit to a settings block, then put the file back
  cp "$R/$5" "$R/keep.bak"; sedi "$4" "$R/$5"; expect "$1" "$2" "$3" -- chk; cp "$R/keep.bak" "$R/$5"; }
fl "never_fast that isn't valid JSON" 1 "the fast-lane block isn't valid JSON" 's/"never_fast": \[/"never_fast": [,/' workflow/PROJECT.md
fl "a misspelled key in the fast-lane block" 1 "the fast-lane block has no 'never_fast'" 's/"never_fast"/"never"/' workflow/PROJECT.md
fl "…named as well" 1 "has 'never', which isn't a field" 's/"never_fast"/"never"/' workflow/PROJECT.md
fl "never_fast that isn't a list" 1 "'never_fast' must be a list of globs" 's/"never_fast": .*/"never_fast": "package.json"/' workflow/PROJECT.md
fl "an empty glob" 1 "'never_fast' must be a list of globs" 's/"package.json"/""/' workflow/PROJECT.md
fl "a glob that isn't a string" 1 "'never_fast' must be a list of globs" 's/"package.json"/7/' workflow/PROJECT.md
fl "no Fast lane section at all: the lane is off, which is the safe side" 0 "WARN .*fast lane is off" 's/^## Fast lane/## Quick/' workflow/PROJECT.md
fl "a limit of zero" 1 "'max_lines' must be a whole number above zero" 's/"max_lines": 40/"max_lines": 0/' workflow/team/fast-lane.md
fl "a limit that is true" 1 "'max_files' must be a whole number above zero" 's/"max_files": 3/"max_files": true/' workflow/team/fast-lane.md
fl "a missing limit" 1 "the limits block has no 'max_files'" 's/"max_lines": 40,/"max_lines": 40/;/"max_files"/d' workflow/team/fast-lane.md
fl "no Limits section" 1 "fast-lane.md: no '## Limits' section, so there is no fast lane" 's/^## Limits/## Sizes/' workflow/team/fast-lane.md
mkdir -p "$R/db/migrations"
fl "a never-fast folder written without its slash" 0 "WARN .*never-fast path 'db/migrations' is a folder" 's|"migrations/"|"db/migrations"|' workflow/PROJECT.md
fl "…but a glob or a file is left alone" 0 "0 error\(s\), 0 warning" 's|"migrations/"|"db/*"|' workflow/PROJECT.md
sedi 's/"never_fast"/"never"/' "$R/workflow/PROJECT.md"; L=$(mk c2); echo x > "$L/x"
expect "--fast with a broken fast-lane block says why the lane is off" 1 "lists no never-fast paths \(the fast-lane block has no 'never_fast'" -- chk --fast "$L"
gitc checkout -q workflow/PROJECT.md

echo "== 12. two branches each add a changelog line =="
fresh union
for b in one two; do gitc worktree add -q ".worktrees/$b" -b "fast/$b"
  python3 -c 'import sys; p=sys.argv[1]; s=open(p).read(); a,b=s.split("---\n\n",1); open(p,"w").write(a+"---\n\n- 2026-11-25 · fast · "+sys.argv[2]+"\n"+b)' "$R/.worktrees/$b/workflow/CHANGELOG.md" "$b"
  git -C "$R/.worktrees/$b" commit -qam "$b"; done
gitc merge -q --ff-only fast/one
expect "the second branch rebases without a changelog conflict" 0 "" -- git -C "$R/.worktrees/two" rebase -q main
expect "…and both lines survive" 0 "" -- bash -c "grep -q 'fast · one' $R/.worktrees/two/workflow/CHANGELOG.md && grep -q 'fast · two' $R/.worktrees/two/workflow/CHANGELOG.md"

finish
