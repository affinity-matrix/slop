#!/usr/bin/env bash
# Umbrella-mode guardrail tests: each case breaks one thing in a clean umbrella and expects the checker to name it.
#   bash tests/umbrella.sh
. "$(dirname "$0")/lib.sh"
W="$TMP/work"; mkdir -p "$W"; OUT="$TMP/out.txt"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
expect() { local n="$1" want="$2" pat="$3"; shift 4; "$@" >"$OUT" 2>&1; local got=$?
  if [ "$got" != "$want" ]; then fail "$n (exit $got, wanted $want)"; sed 's/^/        | /' "$OUT" | head -8; return; fi
  if [ -n "$pat" ] && ! grep -Eq -- "$([ "$want" = 1 ] && echo "^ERROR .*")($pat)" "$OUT"; then fail "$n (no /$pat/ in output)"; sed 's/^/        | /' "$OUT" | head -8; return; fi
  ok "$n"; }

fresh() { # a scaffolded umbrella with projects web and api (both cloned), project files filled in
  U="$W/$1"; mkdir -p "$U"; git -C "$U" init -q -b main
  python3 "$SKILL/scripts/scaffold.py" umbrella "$U" --name Acme --project web:Website --project api:API --thresholds none --model fast=m-s --model strong=m-b --rule "No secrets." >/dev/null
  fill "$U/workflow/projects/web.md"; fill "$U/workflow/projects/api.md"
  sedi 's/^| `…` | … |$/| `npm test` | tests |/' "$U/workflow/projects/web.md" "$U/workflow/projects/api.md"
  for p in web api; do mkdir -p "$U/$p"; git -C "$U/$p" init -q -b main; git -C "$U/$p" commit -q --allow-empty -m init; done
  git -C "$U" add -A; git -C "$U" commit -qm scaffold; C="python3 $U/workflow/tools/slop_check.py"; }
chk() { $C "$U" "$@"; }
restore() { git -C "$U" checkout -q -- . ; git -C "$U" clean -qfd -e web -e api; }

echo "== a clean umbrella =="
fresh u
expect "fresh scaffold with filled project files: 0 errors, 0 warnings" 0 "0 error\(s\), 0 warning\(s\); projects: web, api" -- chk

echo "== mode =="
sedi '/slop template v/d' "$U/AGENTS.md"
expect "mode guessed from workflow/projects/ when the version line is gone" 0 "^umbrella:" -- chk; restore

echo "== .gitignore allow-list =="
sedi '/^\/\*$/d' "$U/.gitignore"
expect "no '/*' line" 1 "no '/\*' line" -- chk; restore
sedi '/^!\/workflow\/$/d' "$U/.gitignore"
expect "an allow-listed folder missing" 1 "'!/workflow/' missing" -- chk; restore
for old in specs team tools; do mkdir -p "$U/$old"; done
expect "the workflow's folders at the root, as before workflow/, are flagged" 0 "specs/ sits at the umbrella's root" -- chk; rmdir "$U/specs" "$U/team" "$U/tools"
printf '!/web/\n' >> "$U/.gitignore"
expect "a project folder allow-listed" 1 "project folder web/ is allow-listed" -- chk; restore
mkdir "$U/stray"
expect "a folder at the root outside the allow-list warns" 0 "stray/ sits at the umbrella's root" -- chk; rmdir "$U/stray"

echo "== decisions =="
printf '# 0001: x\n' > "$U/workflow/decisions/0001-x.md"; printf '| [0001](0001-x.md) | x | Accepted |\n' >> "$U/workflow/decisions/README.md"
expect "a record without a Scope line" 1 "workflow/decisions/0001-x.md: no Scope line" -- chk; restore

echo "== layout table vs workflow/projects/ =="
rm "$U/workflow/projects/api.md"
expect "a Layout row without a project file" 1 "workflow/projects/api.md missing for api/" -- chk; restore
rmdir "$U/api" 2>/dev/null || rm -rf "$U/api"
expect "a Layout row for a folder not on disk warns" 0 "api/ is in the Layout table but not on disk" -- chk; git -C "$U" checkout -q -- .; mkdir -p "$U/api"; git -C "$U/api" init -q -b main
cp "$U/workflow/projects/api.md" "$U/workflow/projects/zzz.md"
expect "a project file with no Layout row warns" 0 "workflow/projects/zzz.md has no row" -- chk; rm "$U/workflow/projects/zzz.md"

echo "== shared files must not name one project's tooling =="
python3 - "$U/workflow/projects/web.md" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read()
s=s.replace("2. `npm test`","2. `npm test`\n\n```\nmake verify-all\n```\n\nLint with tools/lint_web.sh.")
open(p,"w").write(s)
PY
echo "Run make verify-all first." >> "$U/workflow/specs/TEMPLATE.md"
expect "a fenced standard check named in a shared file, with its line number" 1 "workflow/specs/TEMPLATE.md:$(wc -l < "$U/workflow/specs/TEMPLATE.md" | tr -d ' '): names web's 'make verify-all'" -- chk
echo "Run tools/lint_web.sh." >> "$U/workflow/team/builder.md"
expect "a project's tool named in a shared file" 1 "tool 'tools/lint_web.sh'" -- chk; restore
echo "mentions web/ folder" >> "$U/workflow/team/builder.md"
expect "a project's folder named in a shared file" 1 "names web's 'web/'" -- chk; restore
sedi 's/^2\. `npm test`$/2. `npm test`, then `git status` stays clean; the steps are in `README.md` and `CHANGELOG.md`/' "$U/workflow/projects/web.md"
expect "a doc's name or a git command beside the checks isn't one project's tooling" 0 "0 error\(s\), 0 warning" -- chk; restore
sedi 's/^\*\*Standard checks\*\*/Standard checks/' "$U/workflow/projects/api.md"
expect "a project file with no Standard checks label: errors, no crash" 1 "no '\*\*Standard checks\*\*'" -- chk; restore

echo "== fenced standard checks: what counts as a command =="
restore
python3 - "$U/workflow/projects/web.md" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read()
s=s.replace("2. `npm test`","2. `npm test`\n\n```\n# lint everything\nls\nmvn\n```")
open(p,"w").write(s)
PY
printf '# lint everything\nls is a command\n' >> "$U/workflow/specs/TEMPLATE.md"
expect "a comment line and a two-character line in a fence are not commands" 0 "0 error" -- chk
echo "mvn" >> "$U/workflow/specs/TEMPLATE.md"
expect "a one-word command in prose is not a leak: it is a word too" 0 "0 error" -- chk
echo 'Run `mvn` first.' >> "$U/workflow/specs/TEMPLATE.md"
expect "a three-character command in a fence is, once a shared file writes it as code" 1 "names web's 'mvn'" -- chk; restore

echo "== placeholders in a project file =="
echo '{{NAME}}' >> "$U/workflow/projects/web.md"
expect "an unrendered placeholder in workflow/projects/web.md" 1 "workflow/projects/web.md: unrendered template placeholder" -- chk; restore

echo "== --repos =="
rm -rf "$U/web/.git"
expect "a project folder that isn't a git repo is skipped" 0 "0 error" -- chk --repos
git -C "$U/web" init -q -b main; git -C "$U/web" commit -q --allow-empty -m init
echo "see specs/done" > "$U/web/N.md"; git -C "$U/web" add N.md; git -C "$U/web" commit -qm n
expect "an absolute path to the umbrella in a project repo warns" 0 "web/N.md: mentions" -- chk --repos
git -C "$U/web" rm -q N.md; git -C "$U/web" commit -qm rm
echo "run ~/$(basename "$U")/tools" > "$U/web/H.md"; git -C "$U/web" add H.md; git -C "$U/web" commit -qm h
expect "a ~/ path to the umbrella in a project repo warns" 0 "web/H.md: mentions '~/$(basename "$U")'" -- env HOME="$(cd "$(dirname "$U")" && pwd -P)" $C "$U" --repos
git -C "$U/web" rm -q H.md; git -C "$U/web" commit -qm rmh

echo "== fast and owned in umbrella =="
mkdir -p "$U/.worktrees/fix"
expect "--fast on a worktree not under .worktrees/<project>/" 1 "isn't a worktree under .worktrees/<project>/" -- chk --fast "$U/.worktrees/fix"
expect "--owned on a worktree not under .worktrees/<project>/" 1 "isn't a worktree under .worktrees/<project>/" -- chk --owned "$U/.worktrees/fix"
mkdir -p "$U/.worktrees/web/zz"; sedi 's/"max_lines": [0-9]*/"max_lines": "many"/' "$U/workflow/team/fast-lane.md"
expect "--fast with no limits in workflow/team/fast-lane.md: there is no fast lane" 1 "gives no limits" -- chk --fast "$U/.worktrees/web/zz"; restore

echo "== the umbrella's committed spec is the one --owned trusts =="
git -C "$U/web" worktree add -q ../.worktrees/web/0001-w -b spec/0001-w
spec "$U/workflow/specs/0001-w.md" web building '"src/a.js"'; git -C "$U" add workflow/specs; git -C "$U" commit -qm "spec 0001"
mkdir -p "$U/.worktrees/web/0001-w/src"; echo 1 > "$U/.worktrees/web/0001-w/src/a.js"; echo 1 > "$U/.worktrees/web/0001-w/other.js"
expect "an unowned file is an error" 1 "other.js changed, but" -- chk --owned "$U/.worktrees/web/0001-w"
sedi 's|"src/a.js"|"src/a.js", "other.js"|' "$U/workflow/specs/0001-w.md"
expect "widening the spec in the umbrella's working copy doesn't help" 1 "changed since it was committed" -- chk --owned "$U/.worktrees/web/0001-w"
git -C "$U" checkout -q -- workflow/specs; git -C "$U/web" worktree remove --force ../.worktrees/web/0001-w

echo "== contract shapes (umbrella) =="
spec "$U/workflow/specs/0001-a.md" 7 approved '"src/a"'; sedi 's/"project": "7"/"project": 7/' "$U/workflow/specs/0001-a.md"
expect "'project' must be a string" 1 "'project' must be a string" -- chk; rm "$U/workflow/specs/0001-a.md"

echo "== a spec built on a ready one, the documenter, and what gets left behind =="
restore
git -C "$U" rm -q workflow/specs/0001-w.md; git -C "$U" commit -qm "the earlier test's spec is gone"
git -C "$U/web" worktree add -q ../.worktrees/web/0001-a -b spec/0001-a; A="$U/.worktrees/web/0001-a"
spec "$U/workflow/specs/0001-a.md" web ready '"a.txt"'; echo a > "$A/a.txt"; git -C "$A" add -A; git -C "$A" commit -qm a
git -C "$U" add workflow/specs; git -C "$U" commit -qm "0001 is ready"; echo "# the earlier doc" > "$A/README.md"; git -C "$A" add -A; git -C "$A" commit -qm docs
expect "owned: a ready spec has its docs committed, so it asks for --base HEAD" 1 "pass --base HEAD" -- chk --owned "$A"
echo a2 > "$A/a.txt"
expect "owned: a review round on a ready spec is measured from the last commit" 0 "owned: 1 changed" -- chk --owned "$A" --base HEAD
git -C "$A" checkout -q a.txt
git -C "$U/web" worktree add -q ../.worktrees/web/0002-b -b spec/0002-b spec/0001-a; B="$U/.worktrees/web/0002-b"
spec "$U/workflow/specs/0002-b.md" web building '"b.txt", "a.txt"' '"0001"'; git -C "$U" add workflow/specs; git -C "$U" commit -qm specs
echo b > "$B/b.txt"
expect "a spec cut from a ready spec's branch is measured from its own start" 0 "owned: 1 changed" -- chk --owned "$B"
expect "a dependency that is ready, not yet merged, is enough to build on, sharing its files" 0 "0 error\(s\), 0 warning" -- chk
expect "--base-of from inside an umbrella worktree finds the umbrella" 0 "^$(git -C "$U/web" rev-parse spec/0001-a)$" -- bash -c "cd $B && python3 $U/workflow/tools/slop_check.py . --base-of ."
expect "--docs: an umbrella build must be committed first" 1 "the build isn't committed" -- chk --docs "$B"
git -C "$B" add -A; git -C "$B" commit -qm b; echo "# doc" > "$B/README.md"; echo "// why" > "$B/c.js"
expect "--docs in an umbrella worktree names what is outside the docs" 0 "WARN  --docs: 1 file\(s\) outside the docs changed \(c.js\)" -- chk --docs "$B"
sedi 's|"built_docs": \[\]|"built_docs": ["README.md"]|' "$U/workflow/projects/web.md"
expect "--docs reads the project's built docs from the umbrella" 0 "2 file\(s\) outside the docs changed \(README.md, c.js\)" -- chk --docs "$B"
git -C "$U" checkout -q workflow/projects/web.md
git -C "$U/web" worktree remove --force ../.worktrees/web/0002-b
expect "a running spec with no worktree is flagged" 0 "WARN  workflow/specs/0002-b.md: is building, but has no worktree at .worktrees/web/0002-b" -- chk
spec "$U/workflow/specs/0002-b.md" meta building '"AGENTS.md"'
expect "a meta spec has no worktree to miss" 0 "0 error\(s\), 0 warning" -- chk
rm "$U/workflow/specs/0002-b.md" "$U/workflow/specs/0001-a.md"; spec "$U/workflow/specs/done/0001-a.md" web done '"a.txt"'; printf '\n> **Frozen record.** Merged.\n' >> "$U/workflow/specs/done/0001-a.md"
expect "a worktree whose spec is closed is flagged as left behind" 0 "WARN  .worktrees/web/0001-a: spec 0001 is done; remove the worktree" -- chk
sedi 's/Status:\*\* done/Status:** dropped/' "$U/workflow/specs/done/0001-a.md"; spec "$U/workflow/specs/0003-c.md" web approved '"c.txt"' '"0001"'
expect "a dropped spec in workflow/specs/done/ can't be depended on" 1 "depends on 0001, which was dropped" -- chk
git -C "$U/web" worktree remove --force ../.worktrees/web/0001-a; restore; git -C "$U" reset -q --hard HEAD~1

echo "== a one-word standard check =="
sedi 's/`npm run typecheck`/`make`/' "$U/workflow/projects/web.md"
expect "'make' as a standard check doesn't trip on the word in the team files" 0 "0 error" -- chk
echo 'Then run `make` again.' >> "$U/workflow/team/builder.md"
expect "…and is a leak once a shared file writes it as code" 1 "workflow/team/builder.md:[0-9]*: names web's 'make'" -- chk; restore

finish
