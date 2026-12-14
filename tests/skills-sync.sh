#!/usr/bin/env bash
# README "Global skills follow skills.txt (`<source> *` means every skill the
# source ships)": claude/skills-sync.sh apply installs what the list names, a
# `*` installs every skill its source ships (one added upstream included), and
# check reports a skill missing or one the list does not name. Offline, through
# the npx stand-in (tests/standins/npx), in a throwaway HOME.
set -euo pipefail
cd "$(dirname "$0")/.."
test_home=$(mktemp -d)
trap 'rm -rf "$test_home"' EXIT
export HOME="$test_home"
export PATH="$PWD/tests/standins:$PATH"
export NPX_SKILLS_SOURCES="$HOME/sources.json"
cp tests/standins/skills-sources.json "$NPX_SKILLS_SOURCES"
lock="$HOME/.agents/.skill-lock.json"

# What skills.txt asks for, `*` read as every skill its source ships now.
want() {
  grep -v '^[[:space:]]*\(#\|$\)' skills.txt | while read -r src names; do
    if [[ $names == '*' ]]; then jq -r --arg s "$src" '.[$s][]' "$NPX_SKILLS_SOURCES"
    else tr ' ' '\n' <<<"$names"; fi | sed "s|^|$src |"
  done | sort
}
have() { jq -r '.skills | to_entries[] | "\(.value.source) \(.key)"' "$lock" | sort; }
grep -q ' \*$' skills.txt   # the list holds a `*` source, so the case below is real

if claude/skills-sync.sh check >/dev/null; then echo "check passed before apply" >&2; exit 1; fi
claude/skills-sync.sh apply >/dev/null
diff -u <(want) <(have)
claude/skills-sync.sh check >/dev/null

# A skill added upstream to a `*` source: check misses it, apply brings it.
star=$(grep -m1 ' \*$' skills.txt | cut -d' ' -f1)
jq --arg s "$star" '.[$s] += ["added-upstream"]' "$NPX_SKILLS_SOURCES" > "$HOME/s" && mv "$HOME/s" "$NPX_SKILLS_SOURCES"
out=$(claude/skills-sync.sh check) && { echo "check missed a new upstream skill" >&2; exit 1; }
grep -qx "  $star added-upstream" <<<"$out"
claude/skills-sync.sh apply >/dev/null
diff -u <(want) <(have)

# A skill installed by hand, not in the list: check names it.
jq '.skills["by-hand"] = {source: "someone/else"}' "$lock" > "$HOME/l" && mv "$HOME/l" "$lock"
out=$(claude/skills-sync.sh check) && { echo "check missed a skill not in the list" >&2; exit 1; }
grep -qx "  someone/else by-hand" <<<"$out"

# An install that fails stops apply.
if NPX_STANDIN_FAULT=install-fails claude/skills-sync.sh apply >/dev/null 2>&1; then
  echo "apply passed over a failed install" >&2; exit 1
fi
echo "skills-sync: ok"
