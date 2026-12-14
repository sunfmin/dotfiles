#!/usr/bin/env bash
# The fast gate (factorium.toml): every tracked shell script parses
# (bash -n) and passes shellcheck at warning level.
set -euo pipefail
cd "$(dirname "$0")"
scripts=()
while IFS= read -r f; do scripts+=("$f"); done < <(git ls-files '*.sh')
for f in "${scripts[@]}"; do bash -n "$f"; done
shellcheck -S warning "${scripts[@]}"
echo "gate: ${#scripts[@]} scripts parse and pass shellcheck"
