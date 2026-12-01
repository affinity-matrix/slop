# Shared helpers for the test scripts: source this, run checks, end with `finish`.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$HERE/skills/slop"
TMP="$(mktemp -d)"
G="git -c user.email=test@example.com -c user.name=test -c init.defaultBranch=main"
fails=0

ok()   { echo "  ok    $1"; }
fail() { echo "  FAIL  $1"; fails=$((fails + 1)); }
expect_exit() { # name, expected exit, command...
  local name="$1" want="$2"; shift 2
  "$@" > "$TMP/out.txt" 2>&1; local got=$?
  if [ "$got" = "$want" ]; then ok "$name"; else fail "$name (exit $got, wanted $want)"; sed 's/^/        /' "$TMP/out.txt"; fi
}
expect_out() { # name, pattern (in the last command's output)
  if grep -q -- "$2" "$TMP/out.txt"; then ok "$1"; else fail "$1 (no '$2' in output)"; sed 's/^/        /' "$TMP/out.txt"; fi
}
fill() { # project file: give it real standard checks and never-fast paths
  python3 - "$1" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace("every spec's acceptance includes them): …", "every spec's acceptance includes them):\n1. `npm run typecheck`\n2. `npm test`")
s = s.replace('"never_fast": []', '"never_fast": ["package.json", ".github/", "migrations/"]')
open(p, "w").write(s)
PY
}
spec() { # path, project (- for none), status, then the bodies of the owned, depends_on and exceptions lists
  local path="$1" project="$2" status="$3"
  { printf '# %s: Test\n\n- **Status:** %s\n- **Branch:** spec/%s\n- **Checker:** none\n\n## Summary\n\n- **What:** w\n- **Why:** y\n- **Touches:** t\n- **Not doing:** nothing\n- **Worth a look:** nothing unusual %s\n\n## Contract\n\n```json\n{\n' \
      "$(basename "$path" | cut -c1-4)" "$status" "$(basename "$path" .md)" "${6:-}"
    [ "$project" = - ] || printf '  "project": "%s",\n' "$project"
    printf '  "owned": [%s],\n  "depends_on": [%s],\n  "exceptions": [%s]\n}\n```\n\n## Goal\n\nTest.\n' "$4" "${5:-}" "${6:-}"
  } > "$path"
}

sedi() { # EXPR FILE...: edit files in place with sed, the same way under BSD and GNU sed
  local expr="$1" f; shift
  for f in "$@"; do sed -e "$expr" "$f" > "$f.sedi" && cat "$f.sedi" > "$f"; rm -f "$f.sedi"; done
}

finish() {
  echo
  if [ "$fails" = 0 ]; then echo "all passed"; else echo "$fails failed"; fi
  rm -rf "$TMP"
  exit "$fails"
}
