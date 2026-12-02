#!/usr/bin/env python3
"""Check that the three places a version is written agree (see "Versions" in DEVELOPMENT.md).

- `.claude-plugin/plugin.json` holds the release, X.Y.Z.
- `CHANGELOG.md` has one `## X.Y.Z (template vN)` heading per release, newest first. Work since the last
  release sits above them under `## Unreleased`, or `## Unreleased (template vN)` once it raises the
  template version.
- `VERSION` in `slop_check.py` is the template version.

The newest release in the changelog must be the plugin's version, and the first heading that names a
template version must name the checker's.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HEADING = re.compile(r"## (Unreleased|\d+\.\d+\.\d+)(?: \(template v(\d+)\))?")


def check(plugin, changelog, template):
    """The plugin's version, the changelog's text and the checker's VERSION; returns the problems found."""
    problems = []
    if not re.fullmatch(r"\d+\.\d+\.\d+", plugin):
        problems.append(f"plugin.json: version '{plugin}' is not X.Y.Z")
    heads = []  # (line number, "Unreleased" or "X.Y.Z", template version or None)
    for n, line in enumerate(changelog.splitlines(), 1):
        if not line.startswith("## "):
            continue
        m = HEADING.fullmatch(line)
        if not m:
            problems.append(f"CHANGELOG.md:{n}: a heading is '## X.Y.Z (template vN)' or '## Unreleased', not '{line}'")
        elif m.group(1) == "Unreleased" and heads:
            problems.append(f"CHANGELOG.md:{n}: Unreleased goes above every release")
        elif m.group(1) != "Unreleased" and m.group(2) is None:
            problems.append(f"CHANGELOG.md:{n}: release {m.group(1)} doesn't name its template version")
        else:
            heads.append((n, m.group(1), m.group(2)))
    releases = [(n, name) for n, name, _ in heads if name != "Unreleased"]
    if not releases:
        problems.append("CHANGELOG.md: no release heading")
    elif releases[0][1] != plugin:
        problems.append(f"CHANGELOG.md:{releases[0][0]}: the newest release is {releases[0][1]}, and plugin.json says {plugin}")
    numbers = [(n, tuple(int(part) for part in name.split("."))) for n, name in releases]
    problems += [f"CHANGELOG.md:{n}: releases go newest first" for (_, a), (n, b) in zip(numbers, numbers[1:]) if b >= a]
    templates = [(n, int(t)) for n, _, t in heads if t is not None]
    if templates and templates[0][1] != int(template):
        problems.append(f"CHANGELOG.md:{templates[0][0]}: says template v{templates[0][1]}, and slop_check.py's VERSION is {template}")
    problems += [f"CHANGELOG.md:{n}: template v{b} sits below an older v{a}" for (_, a), (n, b) in zip(templates, templates[1:]) if b > a]
    return problems


def self_test():
    """The check must pass a changelog in the right form and fire on each kind of slip, or a pass means nothing."""
    good = "# Changelog\n\n## Unreleased (template v2)\n\n- x\n\n## 1.1.0 (template v1)\n\n- y\n\n## 1.0.0 (template v1)\n\n- z\n"
    if check("1.1.0", good, "2"):
        print("  FAIL  self-test: the versions check rejects a correct changelog")
        return False
    bad = {"a plugin version the changelog lacks": ("1.2.0", good, "2"),
           "a template version the changelog lacks": ("1.1.0", good, "3"),
           "a plugin version that isn't X.Y.Z": ("1.1", good, "2"),
           "a release with no template version": ("1.1.0", good.replace("## 1.1.0 (template v1)", "## 1.1.0"), "2"),
           "Unreleased below a release": ("1.1.0", "## 1.1.0 (template v2)\n## Unreleased\n", "2"),
           "releases out of order": ("1.0.0", "## 1.0.0 (template v1)\n## 1.1.0 (template v1)\n", "1"),
           "template versions out of order": ("1.1.0", "## 1.1.0 (template v1)\n## 1.0.0 (template v2)\n", "1"),
           "a heading in another form": ("1.1.0", good.replace("## 1.0.0 (template v1)", "## v1.0.0, the first"), "2"),
           "no release at all": ("1.0.0", "# Changelog\n\n## Unreleased\n", "1")}
    for name, args in bad.items():
        if not check(*args):
            print(f"  FAIL  self-test: the versions check missed {name}")
            return False
    print(f"  ok    the versions check fires on {len(bad)} known-bad cases")
    return True


def main():
    if not self_test():
        return 1
    plugin = json.loads((ROOT / ".claude-plugin" / "plugin.json").read_text())["version"]
    template = re.search(r'^VERSION = "(\d+)"', (ROOT / "skills" / "slop" / "scripts" / "slop_check.py").read_text(), re.M).group(1)
    problems = check(plugin, (ROOT / "CHANGELOG.md").read_text(), template)
    for p in problems:
        print(f"  FAIL  {p}")
    if not problems:
        print(f"  ok    plugin.json, CHANGELOG.md and slop_check.py agree on release {plugin}, template v{template}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
