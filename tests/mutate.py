#!/usr/bin/env python3
"""Mutation test of slop_check.py: break it in small ways and see whether the suites notice.

  python3 tests/mutate.py [--sample N] [--seed S] [--jobs J] [--file slop_check.py]

Each mutant changes one token outside strings and comments (== to !=, < to <=, and to or,
`not` deleted, err to warn, a number off by one ...) in a private copy of the repo, and runs
the suites there. A mutant that makes every suite pass SURVIVED: either the tests don't
pin that behaviour down, or the change is equivalent. Exits 1 if any survive; read them.
Slow (about a minute per mutant per job), so it samples; the same --seed repeats a run.
"""
import argparse
import io
import os
import random
import shutil
import subprocess
import sys
import tempfile
import tokenize
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SUITES = ["guardrails.sh", "run.sh", "umbrella.sh", "scaffold.sh"]
SWAP = {"==": "!=", "!=": "==", "<": "<=", "<=": "<", ">": ">=", ">=": ">", "+": "-", "and": "or", "or": "and",
        "True": "False", "False": "True", "err": "warn", "warn": "err", "in": "not in", "any": "all", "all": "any"}


def mutants(source):
    """(line, column, old, new) for each token worth changing."""
    out, tokens = [], list(tokenize.generate_tokens(io.StringIO(source).readline))
    for i, tok in enumerate(tokens):
        (row, col), text = tok.start, tok.string
        if tok.type == tokenize.OP and text in SWAP or tok.type == tokenize.NAME and text in SWAP:
            if text == "in" and tokens[i - 1].string == "not":
                continue  # `not in` is handled as the `not` below
            if text in ("err", "warn") and not (i + 1 < len(tokens) and tokens[i + 1].string == "("):
                continue
            if text == "in" and any(t.string == "for" for t in tokens[max(0, i - 6):i]):
                continue  # a comprehension's `for x in`: swapping it is a syntax error
            out.append((row, col, text, SWAP[text]))
        elif tok.type == tokenize.NAME and text == "not" and tokens[i + 1].string != "in":
            out.append((row, col, "not ", ""))
        elif tok.type == tokenize.NAME and text == "return" and tokens[i + 1].type != tokenize.NEWLINE and tokens[i + 1].string != "None":
            out.append((row, col, "return", "return None  #"))  # a guard that stops short
        elif tok.type == tokenize.NUMBER and text.isdigit():
            out.append((row, col, text, str(int(text) + 1)))
    return out


def apply(source, mutant):
    row, col, old, new = mutant
    lines = source.splitlines(keepends=True)
    line = lines[row - 1]
    assert line[col:col + len(old)] == old, (row, col, old)
    lines[row - 1] = line[:col] + new + line[col + len(old):]
    return "".join(lines)


def run(args):
    name, source, mutant, index = args
    with tempfile.TemporaryDirectory() as tmp:
        for d in ("skills", "tests"):
            shutil.copytree(ROOT / d, Path(tmp) / d, ignore=shutil.ignore_patterns("__pycache__"))
        mutated = apply(source, mutant)
        try:
            compile(mutated, name, "exec")
        except SyntaxError:
            return index, "invalid", None
        (Path(tmp) / "skills/slop/scripts" / name).write_text(mutated)
        for suite in SUITES:
            try:
                if subprocess.run(["bash", str(Path(tmp) / "tests" / suite)], capture_output=True, timeout=900).returncode:
                    return index, "killed", suite
            except subprocess.TimeoutExpired:
                return index, "killed", suite  # a mutant that hangs a suite is caught too
    return index, "SURVIVED", None


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--sample", type=int, default=100)
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 4) // 2))  # each suite starts many processes of its own
    p.add_argument("--file", default="slop_check.py", choices=["slop_check.py", "scaffold.py"])
    args = p.parse_args()
    source = (ROOT / "skills/slop/scripts" / args.file).read_text()
    pool = mutants(source)
    random.Random(args.seed).shuffle(pool)
    chosen = pool[:args.sample]
    print(f"{len(pool)} possible mutants in {args.file}; running {len(chosen)} on {args.jobs} jobs", flush=True)
    lines = source.splitlines()
    counts = {"killed": 0, "invalid": 0, "SURVIVED": 0}
    survivors = []
    with ThreadPoolExecutor(args.jobs) as ex:
        for index, verdict, by in ex.map(run, [(args.file, source, m, i) for i, m in enumerate(chosen)]):
            counts[verdict] += 1
            if verdict == "SURVIVED":
                row, col, old, new = chosen[index]
                survivors.append((row, f"{row:4}: {old.strip()!r} -> {new.strip()!r}   {lines[row - 1].strip()[:90]}"))
    valid = counts["killed"] + counts["SURVIVED"]
    print(f"killed {counts['killed']} of {valid} valid mutants ({100 * counts['killed'] // max(valid, 1)}%); "
          f"{counts['invalid']} didn't compile")
    for _, text in sorted(survivors):
        print("  SURVIVED", text)
    return 1 if survivors else 0


if __name__ == "__main__":
    sys.exit(main())
