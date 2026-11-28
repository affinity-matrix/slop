#!/usr/bin/env bash
# The fixture, plus a hand edit that puts the reviewer on a model the team file doesn't define.
set -euo pipefail
source "$(dirname "$0")/../fixture-single.sh"
sed -i.bak 's/^| reviewer | `strong` |/| reviewer | `opus` |/' workflow/team/README.md && rm workflow/team/README.md.bak
"${GIT[@]}" commit -qam "Try opus for reviews"
