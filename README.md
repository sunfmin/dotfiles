# dotfiles

Personal macOS setup — Claude Code, Codex CLI, Antigravity CLI, iTerm2, cmux, Ghostty — configs synced
across machines. The installer wires up configs only; it does **not** install
software.

## What it keeps where

`install.sh` symlinks the configs whose whole content is ours, so editing the
live file *is* editing the repo, and merges our part into files other programs also
write (its header says how each is installed). For `~/.claude/settings.json`
our keys win, everything else stays, a key of ours set to `null` is removed (how a retired key leaves every machine), and re-running adds nothing.

| Path in repo | Installed as | Mechanism |
| --- | --- | --- |
| `claude/settings.mine.json` | our keys inside `~/.claude/settings.json` | merge |
| `claude/*.sh` hooks, status line | `~/.claude/` | symlink |
| `codex/` | Codex CLI status line | merge into `~/.codex/config.toml` |
| `agy/` | Antigravity CLI status line | merge into its settings.json |
| `ghostty/config` | Ghostty's config | symlink |
| `iterm/` | Default profile and app-level keys in iTerm's plist | plist merge |
| `Brewfile` | not installed | run `brew bundle` yourself |

The global CLAUDE.md / AGENTS.md is not here: rolesmith generates it from
global.md in [sunfmin/lore](https://github.com/sunfmin/lore).

## Install (new machine)

Install the software first:

```bash
brew bundle --file=Brewfile          # iTerm2, Ghostty, cmux, node, jq, git
npm i -g @anthropic-ai/claude-code   # Claude Code CLI
```

Then:

```bash
curl -fsSL https://raw.githubusercontent.com/sunfmin/dotfiles/main/install.sh | bash
```

It clones the repo into `~/dotfiles` (the symlinks need a stable place) and
runs from there. Or from an existing clone anywhere:

```bash
git clone https://github.com/sunfmin/dotfiles.git ~/dotfiles
cd ~/dotfiles && ./install.sh
```

Re-running is safe. `ln -sfn` overwrites old symlinks, and the iTerm plist merge only touches the keys we manage.
Open iTerm windows keep their old settings until relaunch.

## Updating

`--codex` or `--agy` syncs that status line alone; restart Codex CLI or `agy`
after. Both run their scripts from this checkout, so later display changes
need a pull and a restart.
Codex: Percentages show usage, and only available quota windows appear.
Antigravity: Only the current session's reported limits are displayed.

```bash
cd ~/dotfiles && git pull --ff-only && ./install.sh --codex   # or --agy
```

See where this machine has drifted from what the repo owns (changes nothing):

```bash
./install.sh --check
```

A key of ours changed live (say, through `/config`): copy it into
`claude/settings.mine.json`. A symlinked config edited live is already the
repo file. iTerm's is not; bring it back with:

```bash
iterm/export.sh
```

Then commit and push.
