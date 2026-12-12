#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test_home=$(mktemp -d)
trap 'rm -rf "$test_home"' EXIT
export HOME="$test_home"
settings="$HOME/.gemini/antigravity-cli/settings.json"
if agy/settings-merge.sh check 2>/dev/null; then exit 1; fi
[[ ! -e "$settings" ]]
./install.sh --agy
# Simulate the CLI omitting defaults and keeping local preferences.
command=$(jq -r .statusLine.command "$settings")
jq -n --arg cmd "$command" '{model:"local",statusLine:{command:$cmd,padding:1}}' > "$settings"
agy/settings-merge.sh check
before=$(cksum "$settings")
./install.sh --agy
[[ $(cksum "$settings") == "$before" ]]
printf '%s\n' '{"model":"local","statusLine":{"enabled":false,"padding":1}}' > "$settings"
if agy/settings-merge.sh check 2>/dev/null; then exit 1; fi
./install.sh --agy
jq -e '.model == "local" and .statusLine.padding == 1 and .statusLine.enabled' "$settings" >/dev/null

for model in Claude Gemini; do
    line=$(jq -n --arg model "$model" --arg dir "$HOME" '{
        model:{display_name:$model}, workspace:{current_dir:$dir},
        context_window:{context_window_size:1000000,used_percentage:25},
        quota:{
            "gemini-weekly":{remaining_fraction:0.75,reset_in_seconds:90000},
            "gemini-5h":{remaining_fraction:0,reset_in_seconds:360},
            "3p-weekly":{remaining_fraction:1},
            "3p-5h":{remaining_fraction:0.5,reset_in_seconds:4200},
            "another-pool-weekly":{remaining_amount:0},
            "another-pool-5h":{disabled:true,remaining_fraction:1},
            "missing-weekly":{}
        }
    }' | sh -c "$command" | perl -pe 's/\e\[[0-9;]*m//g')
    diff -u - <(printf '%s\n' "$line") <<EXPECTED
$model │ ◐ 25% (250k/1M)
Claude/GPT │ 7d 0% │ 5h 50%→1h10m
another-pool │ 7d 0 left
Gemini     │ 7d 25%→1d1h │ 5h 100%→6m
EXPECTED
done
