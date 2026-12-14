#!/usr/bin/env bash
# README "Merges the parts of shared files that are ours": claude/settings-merge.sh
# apply over a live file other tools wrote. Our keys win, other keys stay, a key
# of ours set to null is removed, and a re-run changes nothing. Throwaway HOME.
set -euo pipefail
cd "$(dirname "$0")/.."
test_home=$(mktemp -d)
trap 'rm -rf "$test_home"' EXIT
export HOME="$test_home"
unset CLAUDE_SETTINGS
mine=claude/settings.mine.json
live="$HOME/.claude/settings.json"
mkdir -p "$HOME/.claude"

# A key of ours to set to null, one of ours to overwrite, a hook of ours.
retired=$(jq -c '[paths(. == null)][0]' "$mine")
owned=$(jq -c '[del(.hooks, .permissions, .env) | paths(type != "object" and type != "array")][0]' "$mine")
hook=$(jq -c '.hooks | to_entries[0] | {event: .key, group: .value[0]}' "$mine")
event=$(jq -r .event <<<"$hook")
[[ $retired != null && $owned != null ]]

# The live file as another tool left it: a foreign key, our key stale, the
# retired key still set, a foreign permission, a foreign hook, and an older
# copy of our hook (same command, other timeout). Kept behind a symlink, as
# the old install left it.
jq -n --argjson retired "$retired" --argjson owned "$owned" --argjson hook "$hook" '
  {orca: {keep: true}, permissions: {allow: ["Bash(foreign:*)"], deny: ["Bash(foreign-deny)"]},
   hooks: {($hook.event): [
     {matcher: "Foreign", hooks: [{type: "command", command: "foreign-hook"}]},
     ($hook.group | .hooks |= map(.timeout = 999))]}}
  | setpath($retired; "old") | setpath($owned; "stale")' > "$HOME/old-settings.json"
ln -s "$HOME/old-settings.json" "$live"

if claude/settings-merge.sh check >/dev/null; then echo "check passed before apply" >&2; exit 1; fi
claude/settings-merge.sh apply >/dev/null
[[ -f $live && ! -L $live ]]
claude/settings-merge.sh check >/dev/null

jq -e --slurpfile m "$mine" --argjson retired "$retired" --argjson owned "$owned" \
  --arg event "$event" '
  def cmds: [.. | objects | .command? // empty];
  .orca.keep == true                                            # other keys stay
  and getpath($owned) == ($m[0] | getpath($owned))              # ours win
  and (getpath($retired) == null)                               # null removes
  and (getpath($retired[:-1]) | has($retired[-1]) | not)
  and (.permissions.allow | index("Bash(foreign:*)") != null)   # foreign kept
  and .permissions.deny == ["Bash(foreign-deny)"]
  and ($m[0].permissions.allow - .permissions.allow == [])      # ours added
  and ((.hooks[$event] | cmds | map(select(. == "foreign-hook")) | length) == 1)
  and ((.hooks[$event] | cmds) as $live_cmds
        | [$m[0].hooks[$event] | cmds[] as $c | $live_cmds | map(select(. == $c)) | length]
        | all(. == 1))                                          # our hook once
  and ([.hooks[$event][].hooks[] | select(.timeout == 999)] == [])
' "$live" >/dev/null

before=$(cksum <"$live")
claude/settings-merge.sh apply >/dev/null
[[ $(cksum <"$live") == "$before" ]]                            # re-run: no change
echo "settings-merge: ok"
