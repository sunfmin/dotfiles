# /// script
# requires-python = ">=3.12"
# dependencies = [
#     "tomlkit==0.13.3",
# ]
# ///
"""Merge the status line into the machine's own Codex config."""

import argparse
import os
import shutil
from pathlib import Path
from tempfile import NamedTemporaryFile

import tomlkit
from statusline import SERVER, TOOL


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["apply", "check"])
    mode = parser.parse_args().mode
    home = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
    path = (home / "config.toml").resolve()
    before = path.read_bytes() if path.exists() else b""
    config = tomlkit.parse(before)
    selection = tomlkit.inline_table()
    selection.update(server=SERVER, tool=TOOL)
    owned = {
        "features": {"tui_extensions_statusline": True},
        "tui": {
            "status_line_provider": selection,
            "status_line_use_colors": True,
            "status_line": [
                "weekly-limit",
                "model",
                "context-used",
                "git-branch",
                "five-hour-limit",
            ],
        },
        "mcp_servers": {
            SERVER: {
                "command": shutil.which("uv") or "uv",
                "args": [
                    "run",
                    "--no-python-downloads",
                    "--directory",
                    str(Path(__file__).resolve().parent),
                    "--no-project",
                    "statusline.py",
                ],
            }
        },
    }
    drift = []
    for section, keys in owned.items():
        table = config.setdefault(section, tomlkit.table())
        for key, value in keys.items():
            if table.get(key) != value:
                drift.append(f"{section}.{key}")
                table[key] = value
    if not drift:
        print("  Codex status line is up to date")
        return
    if mode == "check":
        raise SystemExit("Codex status line differs on " + ", ".join(drift))

    after = config.as_string().encode()
    tomlkit.parse(after)
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=path.parent, delete_on_close=False) as tmp:
        tmp.write(after)
        tmp.close()
        if (path.read_bytes() if path.exists() else b"") != before:
            raise SystemExit(f"{path} changed during install, please retry")
        Path(tmp.name).replace(path)
    print(f"  Merged Codex status line into {path}")


if __name__ == "__main__":
    main()
