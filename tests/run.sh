#!/usr/bin/env bash
# The repo's tests. `tests/run.sh --list` prints each test's name, one per line
# ([promises] tests in truefit.toml); with no argument, runs them all.
set -euo pipefail
cd "$(dirname "$0")/.."
shell_tests=(agy/test.sh tests/settings-merge.sh tests/skills-sync.sh tests/install-rerun.sh)
pytest=(uv run -q --with pytest==8.4.2 pytest -q -p no:cacheprovider codex)
if [[ ${1:-} == --list ]]; then
  printf '%s\n' "${shell_tests[@]}"
  "${pytest[@]}" --collect-only | grep '::'
  exit 0
fi
for t in "${shell_tests[@]}"; do
  out=$("$t" 2>&1) || { printf "%s\n" "$out"; echo "FAILED: $t" >&2; exit 1; }
  echo "ok: $t"
done
"${pytest[@]}"
