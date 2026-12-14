#!/usr/bin/env bash
# README "Re-running is safe. `ln -sfn` overwrites old symlinks, and the iTerm
# plist merge only touches the keys we manage": install.sh run twice over a
# machine's own state, in a throwaway HOME. Nothing reaches the network or the
# real user's state: npx is the stand-in (tests/standins/npx), uv runs offline
# from this host's cache, and rolesmith (which fetches) and killall (which
# would restart the real user's cfprefsd) are left off PATH, a path install.sh
# takes on a machine without them.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$PWD
test_home=$(mktemp -d)
trap 'rm -rf "$test_home"' EXIT
UV_CACHE_DIR=$(uv cache dir) UV_PYTHON_INSTALL_DIR=$(uv python dir)
export UV_CACHE_DIR UV_PYTHON_INSTALL_DIR UV_OFFLINE=1
export HOME="$test_home"
unset CODEX_HOME CLAUDE_SETTINGS
bin="$HOME/.path"; mkdir -p "$bin"
IFS=: read -r -a dirs <<<"$PATH"
for d in "${dirs[@]}"; do
  [[ $d == */mise/shims ]] && continue  # shims read HOME and would fetch; the real tools are later on PATH
  for f in "$d"/*; do
    n=${f##*/}
    [[ -x $f && ! -d $f && ! -e $bin/$n && $n != rolesmith && $n != killall && $n != npx ]] && ln -s "$f" "$bin/$n"
  done
done
export PATH="$repo/tests/standins:$bin"

plist="$HOME/Library/Preferences/com.googlecode.iterm2.plist"
guid=$(jq -r '.Profiles[0].Guid' iterm/Default.json)
managed=$(jq -c --arg g "$guid" '["Default Bookmark Guid"] + keys' iterm/app-prefs.json)
as_json() { plutil -convert json -o - "$1"; }

# The machine's own state: a plist holding another profile, a stale copy of
# ours, a key of iTerm's own; a stale file where a link goes.
mkdir -p "$(dirname "$plist")" "$HOME/.config/ghostty"
jq -n --arg g "$guid" '{"New Bookmarks": [{Guid: "other", Name: "Theirs"}, {Guid: $g, Name: "stale"}],
  "Default Bookmark Guid": "other", NoSyncWindowRestores: true, HideTab: "stale"}' > "$HOME/p.json"
plutil -convert binary1 -o "$plist" "$HOME/p.json"
echo stale > "$HOME/.config/ghostty/config"
original=$(as_json "$plist")

snapshot() {
  find "$HOME" -type l ! -path "$bin/*" -exec sh -c 'for l; do echo "$l -> $(readlink "$l")"; done' _ {} + | sort
  for f in "$HOME/.claude/settings.json" "$HOME/.codex/config.toml" \
           "$HOME/.gemini/antigravity-cli/settings.json" "$HOME/.agents/.skill-lock.json"; do
    echo "$f $(cksum <"$f")"
  done
  as_json "$plist"
}

./install.sh >/dev/null
first=$(snapshot)
./install.sh --check >/dev/null

# Every link is one into the repo, the stale file among them replaced.
while IFS= read -r line; do
  l=${line%% -> *} target=${line#* -> }
  [[ $target == "$repo"/* && -e $target ]] || { echo "link $l -> $target is not into the repo" >&2; exit 1; }
done < <(grep ' -> ' <<<"$first")
[[ $(readlink "$HOME/.config/ghostty/config") == "$repo/ghostty/config" ]]

# The plist: ours replaced, every other key and profile as it was.
jq -e -n --argjson before "$original" --argjson after "$(as_json "$plist")" \
  --argjson managed "$managed" --arg g "$guid" --slurpfile profile iterm/Default.json \
  --slurpfile prefs iterm/app-prefs.json '
  ($after["New Bookmarks"] | map(select(.Guid == $g))) == [$profile[0].Profiles[0]]
  and ($after["New Bookmarks"] | map(select(.Guid != $g))) == ($before["New Bookmarks"] | map(select(.Guid != $g)))
  and $after["Default Bookmark Guid"] == $g
  and ($prefs[0] | to_entries | all(. as $e | $after[$e.key] == $e.value))
  and ($after | del(.[$managed[]], .["New Bookmarks"])) == ($before | del(.[$managed[]], .["New Bookmarks"]))
' >/dev/null

./install.sh >/dev/null
second=$(snapshot)
[[ $first == "$second" ]] || { diff -u <(echo "$first") <(echo "$second") | cut -c1-200 >&2; exit 1; }
echo "install-rerun: ok"
