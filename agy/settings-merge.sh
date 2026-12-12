#!/usr/bin/env bash
# Keep the user's standalone script and all unrelated settings intact.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
live="$HOME/.gemini/antigravity-cli/settings.json"
wanted=$(jq -cn --arg script "$here/statusline.sh" \
    '{type:"command", command:("bash " + ($script | @sh)), enabled:true, stack_with_default:false}')
case "${1:-}" in
    apply|check) ;;
    *) echo "usage: $0 apply|check" >&2; exit 2 ;;
esac

if [[ -f "$live" ]]; then
    before=$(cat "$live")
    # Refuse malformed settings, including an empty file, before writing.
    jq -es 'length == 1 and (.[0] | type == "object")' <<<"$before" >/dev/null
    # agy drops default-valued options on save. Only the command is required.
    if jq -e --argjson wanted "$wanted" '
        .statusLine | objects | ( ($wanted | del(.command)) + . == . + $wanted )
    ' <<<"$before" >/dev/null; then
        echo "  agy status line is up to date"
        exit 0
    fi
else
    before='{}'
fi
if [[ "$1" == check ]]; then
    echo "  agy status line differs in $live" >&2
    exit 1
fi
if [[ -L "$live" ]]; then
    echo "Refusing to replace the symlink at $live" >&2
    exit 1
fi
mkdir -p "$(dirname "$live")"
tmp=$(mktemp "$live.XXXXXX")
trap 'rm -f "$tmp"' EXIT
jq --argjson wanted "$wanted" \
    '.statusLine |= ((if type == "object" then . else {} end) + $wanted)' <<<"$before" >"$tmp"
if [[ -e "$live" && "$(cat "$live")" != "$before" ]]; then
    echo "Settings changed during install, please retry" >&2
    exit 1
fi
mv "$tmp" "$live"
echo "  Merged agy status line into $live"
