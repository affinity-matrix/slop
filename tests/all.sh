#!/usr/bin/env bash
# Run every test suite.
#   bash tests/all.sh           all suites, plus the versions check and the Python 3.8 check
#   bash tests/all.sh --cov     the same, traced: fails if the scripts' line coverage is under COV_MIN (default 98)
# If a python3.8 is installed the suites also run under it; otherwise that step says it was skipped.
HERE="$(cd "$(dirname "$0")" && pwd)"
SUITES=(run.sh guardrails.sh umbrella.sh scaffold.sh)
fails=0

suites() { # run each suite with the python3 on PATH; print only failures and a line per suite
  local f rc=0
  for f in "${SUITES[@]}"; do
    bash "$HERE/$f" > "${TMPDIR:-/tmp}/slop-$f.log" 2>&1; local got=$?
    if [ $got = 0 ]; then echo "  pass  $f ($(grep -c '^  ok' "${TMPDIR:-/tmp}/slop-$f.log") checks)"; else
      echo "  FAIL  $f"; grep -A6 '^  FAIL' "${TMPDIR:-/tmp}/slop-$f.log" | head -40; rc=1; fi
  done
  return $rc
}

if [ "${1:-}" = "--cov" ]; then
  python3 "$HERE/coverage.py" --min "${COV_MIN:-98}" -- bash "$0" --plain; exit $?
fi

echo "== suites =="
suites || fails=1
if [ "${1:-}" != "--plain" ]; then
  echo "== versions =="
  python3 "$HERE/versions.py" || fails=1
  echo "== python 3.8 =="
  python3 "$HERE/py38.py" || fails=1
  if command -v python3.8 >/dev/null; then
    shim="$(mktemp -d)"; ln -s "$(command -v python3.8)" "$shim/python3"
    echo "  running the suites under $(python3.8 --version)"
    PATH="$shim:$PATH" suites || fails=1; rm -rf "$shim"
  else
    echo "  skipped  no python3.8 on PATH (only the static check ran)"
  fi
fi
echo; [ $fails = 0 ] && echo "all suites passed" || echo "FAILED"
exit $fails
