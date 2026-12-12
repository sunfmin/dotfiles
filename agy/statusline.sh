#!/bin/bash
# Read the current session only. A model switch does not hide other pools.
set -f
# shellcheck source=statusline/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../statusline/common.sh" || exit 1
input=$(cat)
if [ -z "$input" ]; then
    printf "Antigravity"
    exit 0
fi

format_duration() {
    local secs=$1
    [ -z "$secs" ] || [ "$secs" = "null" ] && return
    secs=$(printf "%.0f" "$secs" 2>/dev/null)
    [ -z "$secs" ] || [ "$secs" -le 0 ] && return
    local days=$(( secs / 86400 ))
    local hours=$(( secs % 86400 / 3600 ))
    local mins=$(( secs % 3600 / 60 ))
    if [ "$days" -gt 0 ]; then
        printf "%dd%dh" "$days" "$hours"
    elif [ "$hours" -gt 0 ]; then
        printf "%dh%dm" "$hours" "$mins"
    else
        printf "%dm" "$mins"
    fi
}

format_tokens() {
    local n=$1
    [ -z "$n" ] || [ "$n" = "null" ] || [ "$n" -le 0 ] 2>/dev/null && return
    if [ "$n" -ge 1000000 ]; then
        awk -v n="$n" 'BEGIN { v = n / 1000000; if (v >= 10) printf "%.0fM", v; else printf "%.1fM", v }' | sed 's/\.0M$/M/'
    elif [ "$n" -ge 1000 ]; then
        awk -v n="$n" 'BEGIN { v = n / 1000; if (v >= 100) printf "%.0fk", v; else printf "%.1fk", v }' | sed 's/\.0k$/k/'
    else
        printf "%d" "$n"
    fi
}

# Print the selected model once, then one line per shared quota group.
# Read fields as data so paths and model names never become shell commands.
{
    IFS= read -r model || exit 1
    IFS= read -r cwd
    read -r pct current size
    detail=""
    if [ "$size" -gt 0 ]; then
        cur_fmt=$(format_tokens "$current")
        detail="(${cur_fmt:-0}/$(format_tokens "$size"))"
    fi
    model_context_branch "$model" "$pct" "${cwd:-$PWD}" "$detail"

    last_group=""
    while IFS='|' read -r group window value seconds; do
        if [ "$group" != "$last_group" ]; then
            printf '\n%b%-10s%b' "$cyan" "$group" "$reset"
            last_group=$group
        fi
        printf '%b%s%b ' "$sep$dim" "$window" "$reset"
        case "$value" in
            *%) printf '%b%s%b' "$(color_for_pct "${value%\%}")" "$value" "$reset" ;;
            *)  printf '%s left' "$value" ;;
        esac
        left=$(format_duration "$seconds")
        if [ -n "$left" ]; then printf '%b→%s%b' "$dim" "$left" "$reset"; fi
    done
} < <(jq -r '
    def group_name: if . == "3p" then "Claude/GPT" elif . == "gemini" then "Gemini" else . end;
    def remaining_time:
        .reset_in_seconds // (try ((.reset_time | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) - now) catch null) // "";
    def usage:
        if .remaining_fraction != null then
            ((1 - .remaining_fraction) * 100 | round | "\(.)%")
        elif .remaining_amount != null then .remaining_amount
        else empty end;

    (.model.display_name // .model.id // "Antigravity"),
    (.workspace.current_dir // .cwd // ""),
    (.context_window as $c | ($c.context_window_size // 0) as $size |
        ($c.current_usage | [.input_tokens, .cache_creation_input_tokens, .cache_read_input_tokens] | add // 0) as $used |
        ($c.used_percentage // (if $size > 0 then 100 * $used / $size else 0 end)) as $pct |
        [($pct | round), (if $used > 0 then $used else ($size * $pct / 100 | round) end), $size] | @tsv),
    ((.quota // {}) | to_entries |
        map(select(.value.disabled != true and (.value.remaining_fraction != null or .value.remaining_amount != null)) |
            (.key | capture("^(?<group>.+)-(?<window>weekly|5h)$")) + {quota: .value}) |
        sort_by(.group, .window != "weekly")[] |
        [(.group | group_name), (if .window == "weekly" then "7d" else .window end),
         (.quota | usage), (.quota | remaining_time)] | join("|"))
' <<<"$input")
