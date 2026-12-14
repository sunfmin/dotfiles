#!/usr/bin/env bash
# The fast gate (factorium.toml): every tracked shell script (by its .sh, or
# by a bash #! line) parses (bash -n) and passes shellcheck at warning level;
# the tests pass (tests/run.sh); truefit's ties hold (truefit check); every
# Markdown file is registered and within its budget (docfit check).
set -euo pipefail
cd "$(dirname "$0")"
scripts=()
while IFS= read -r f; do
  [[ $f == *.sh ]] || head -n1 "$f" | grep -q '^#!.*bash' && scripts+=("$f")
done < <(git ls-files)
for f in "${scripts[@]}"; do bash -n "$f"; done
shellcheck -S warning "${scripts[@]}"
echo "gate: ${#scripts[@]} scripts parse and pass shellcheck"
tests/run.sh
truefit check >/dev/null || { truefit check; exit 1; }
echo "gate: truefit check passes"
docfit check >/dev/null || { docfit check; exit 1; }
echo "gate: docfit check passes"
