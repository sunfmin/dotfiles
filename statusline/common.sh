# shellcheck shell=bash
# shellcheck disable=SC2034 # the colors are used by the scripts that source this file
# ── Colors ──────────────────────────────────────────────
blue='\033[38;2;0;153;255m'
orange='\033[38;2;255;176;85m'
green='\033[38;2;0;175;80m'
cyan='\033[38;2;86;182;194m'
red='\033[38;2;255;85;85m'
yellow='\033[38;2;230;200;0m'
dim='\033[2m'
reset='\033[0m'

sep=" ${dim}│${reset} "

# ── Helpers ─────────────────────────────────────────────
color_for_pct() {
    local pct=$1
    if [ "$pct" -ge 90 ]; then printf "$red"
    elif [ "$pct" -ge 70 ]; then printf "$yellow"
    elif [ "$pct" -ge 50 ]; then printf "$orange"
    else printf "$green"
    fi
}

# The caller adds its own quota windows around this section.
model_context_branch() {
    local model=$1 pct=$2 dir=$3 detail=${4:-} branch dirty=""
    printf '%b%s%b' "$blue" "$model" "${reset}${sep}◐ $(color_for_pct "$pct")$pct%$reset"
    if [ -n "$detail" ]; then
        printf '%b' " $dim$detail$reset"
    fi
    if branch=$(git -C "$dir" symbolic-ref --short HEAD 2>/dev/null); then
        if [ -n "$(git -C "$dir" --no-optional-locks status --porcelain 2>/dev/null)" ]; then
            dirty="*"
        fi
        printf '%b%s%b' "$sep$green" "$branch" "$red$dirty$reset"
    fi
}
