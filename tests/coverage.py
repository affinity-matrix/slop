#!/usr/bin/env python3
"""Line coverage of the skill's scripts while a test command runs. Standard library only.

  python3 tests/coverage.py [--min PERCENT] -- bash tests/run.sh

Every Python process the command starts is traced (through a sitecustomize on
PYTHONPATH), including the copies of slop_check.py the scaffold installs into
temporary repos: those count towards the original, matched by file name. Prints
each script's coverage and the lines never executed; exits 1 if the command
fails or any script is under --min.
"""
import argparse
import os
import subprocess
import sys
import tempfile
import types
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent / "skills" / "slop" / "scripts"
NAMES = ["slop_check.py", "scaffold.py"]

SITECUSTOMIZE = '''
import atexit, os, sys
out, names = os.environ.get("SLOP_COV_OUT"), os.environ.get("SLOP_COV_NAMES", "").split(",")
if out:
    hits = set()
    def local(frame, event, arg):
        if event == "line":
            hits.add((os.path.basename(frame.f_code.co_filename), frame.f_lineno))
        return local
    def tracer(frame, event, arg):
        if os.path.basename(frame.f_code.co_filename) not in names:
            return None
        hits.add((os.path.basename(frame.f_code.co_filename), frame.f_lineno))
        return local
    sys.settrace(tracer)
    def dump():
        with open(out, "a") as f:
            for name, n in sorted(hits):
                f.write(f"{name} {n}\\n")
    atexit.register(dump)
'''


def executable_lines(source):
    lines = set()

    def walk(code):
        lines.update(l for _, _, l in code.co_lines() if l)
        for const in code.co_consts:
            if isinstance(const, types.CodeType):
                walk(const)
    walk(compile(source, "script", "exec"))
    return lines


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--min", type=float, default=0, help="fail if any script's coverage is below this percent")
    p.add_argument("command", nargs=argparse.REMAINDER, help="-- then the test command")
    args = p.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        p.error("give the test command after --")

    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / "sitecustomize.py").write_text(SITECUSTOMIZE)
        hits_file = Path(tmp) / "hits.txt"
        env = dict(os.environ, SLOP_COV_OUT=str(hits_file), SLOP_COV_NAMES=",".join(NAMES),
                   PYTHONPATH=os.pathsep.join(filter(None, [tmp, os.environ.get("PYTHONPATH")])))
        status = subprocess.run(command, env=env).returncode
        hits = {}
        for row in (hits_file.read_text().splitlines() if hits_file.exists() else []):
            name, n = row.split()
            hits.setdefault(name, set()).add(int(n))

    failed = status != 0
    print()
    for name in NAMES:
        source = (SCRIPTS / name).read_text()
        lines = executable_lines(source)
        missed = sorted(lines - hits.get(name, set()))
        percent = 100 * (len(lines) - len(missed)) / len(lines)
        print(f"{name}: {percent:.1f}% ({len(lines) - len(missed)}/{len(lines)} lines)")
        text = source.splitlines()
        for n in missed:
            print(f"  {n:4}: {text[n - 1].strip()[:100]}")
        if percent < args.min:
            print(f"  under the minimum of {args.min:g}%")
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
