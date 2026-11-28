#!/usr/bin/env python3
"""Static check that the skill's scripts stay within Python 3.8, which SKILL.md promises.

Parses each script with the 3.8 grammar (no match statements, no parenthesised
with-items, no `except*`) and flags names from later standard libraries. It can't
prove compatibility the way running under 3.8 does (all.sh does that when a
python3.8 exists), but it catches the usual slips on whatever Python runs the tests.
"""
import ast
import sys
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent / "skills" / "slop" / "scripts"
# attribute or name -> the version that added it
LATER = {"removeprefix": "3.9", "removesuffix": "3.9", "is_relative_to": "3.9", "readlink": "3.9", "with_stem": "3.9",
         "lcm": "3.9", "cache": "3.9", "zoneinfo": "3.9", "pairwise": "3.10", "bit_count": "3.10", "TaskGroup": "3.11",
         "tomllib": "3.11", "batched": "3.12", "fromisoformat": "3.7+ (full ISO forms 3.11)"}
LATER.pop("fromisoformat")  # fromisoformat itself exists in 3.7; only the extended forms are later


def check(path):
    problems = []
    source = path.read_text()
    try:
        tree = ast.parse(source, str(path), feature_version=(3, 8))
    except SyntaxError as e:
        return [f"{path.name}:{e.lineno}: not valid in the 3.8 grammar ({e.msg})"]
    for node in ast.walk(tree):
        name = node.attr if isinstance(node, ast.Attribute) else node.id if isinstance(node, ast.Name) else None
        if name in LATER:
            problems.append(f"{path.name}:{node.lineno}: '{name}' needs Python {LATER[name]}")
        if isinstance(node, ast.ImportFrom) and node.module in LATER:
            problems.append(f"{path.name}:{node.lineno}: module '{node.module}' needs Python {LATER[node.module]}")
        if isinstance(node, ast.Import):
            problems += [f"{path.name}:{node.lineno}: module '{a.name}' needs Python {LATER[a.name]}" for a in node.names if a.name in LATER]
        if isinstance(node, ast.BinOp) and isinstance(node.op, ast.BitOr) and isinstance(node.left, ast.Dict):
            problems.append(f"{path.name}:{node.lineno}: dict | dict needs Python 3.9")
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            for a in [node.returns] + [x.annotation for x in node.args.args + node.args.kwonlyargs]:
                if a is not None and any(isinstance(n, ast.Subscript) and isinstance(n.value, ast.Name) and n.value.id in
                                         {"list", "dict", "set", "tuple"} for n in ast.walk(a)):
                    problems.append(f"{path.name}:{node.lineno}: a builtin generic in an annotation (list[str]) needs Python 3.9")
    return problems


def self_test():
    """The detector must fire on known-bad code, or a pass means nothing."""
    import tempfile
    bad = {"removeprefix": "x = 'a'.removeprefix('b')\n", "match": "match 1:\n    case 1: pass\n",
           "dict union": "x = {} | {}\n", "list[str]": "def f(a: list[str]) -> None: pass\n", "zoneinfo": "import zoneinfo\n"}
    with tempfile.TemporaryDirectory() as tmp:
        for name, code in bad.items():
            path = Path(tmp) / "bad.py"
            path.write_text(code)
            if not check(path):
                print(f"  FAIL  self-test: the 3.8 check missed {name}")
                return False
    print("  ok    the 3.8 check fires on 5 known-bad snippets")
    return True


if __name__ == "__main__":
    good = self_test()
    problems = [p for f in sorted(SCRIPTS.glob("*.py")) for p in check(f)]
    for p in problems:
        print(f"  FAIL  {p}")
    if not problems:
        print("  ok    scripts parse as Python 3.8 and use no later standard-library names")
    sys.exit(0 if good and not problems else 1)
