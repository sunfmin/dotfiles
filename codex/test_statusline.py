import json
import os
import subprocess
import time
import tomllib
from pathlib import Path

from statusline import SERVER, TOOL, URI, render

ROOT = Path(__file__).resolve().parents[1]


def text(tree: dict) -> str:
    return "".join(node["children"][0] for node in tree["children"])


def test_codex_only_install(tmp_path):
    env = dict(os.environ, CODEX_HOME=str(tmp_path))
    path = tmp_path / "config.toml"
    check = ["uv", "run", ROOT / "codex/install.py", "check"]
    assert subprocess.run(check, env=env, check=False).returncode == 1
    assert not path.exists()
    original = '# local\n[tui]\nshow_tooltips = false\nstatus_line = [\n"model",\n]\n[mcp_servers.other]\ncommand = "local"\n'
    path.write_text(original)
    for attempt in range(2):
        subprocess.run([ROOT / "install.sh", "--codex"], env=env, check=True)
        subprocess.run(check, env=env, check=True)
        if attempt == 0:
            first = path.stat().st_ino
    assert path.stat().st_ino == first
    assert path.read_text().startswith("# local\n")
    config = tomllib.loads(path.read_text())
    assert config["tui"]["show_tooltips"] is False
    assert config["mcp_servers"]["other"]["command"] == "local"
    assert config["tui"]["status_line_provider"] == {"server": SERVER, "tool": TOOL}
    server = config["mcp_servers"][SERVER]
    messages = [
        {"method": "tools/list"},
        {"method": "resources/read", "params": {"uri": URI}},
    ]
    replies = subprocess.check_output(
        [server["command"], *server["args"]],
        cwd=tmp_path,
        text=True,
        env=env,
        input="".join(
            json.dumps(dict(msg, id=i)) + "\n" for i, msg in enumerate(messages)
        ),
    )
    tools, resource = [json.loads(line)["result"] for line in replies.splitlines()]
    assert tools["tools"][0]["name"] == TOOL
    assert text(json.loads(resource["contents"][0]["text"])) == "Codex │ ◐ 0%"


def test_quota_and_branch(tmp_path, monkeypatch):
    monkeypatch.setenv("STABLEHAND_ACCOUNT", "claude-only")
    subprocess.run(["git", "init", "-q", "-b", "feature", tmp_path], check=True)
    (tmp_path / "new").touch()
    quota = {
        "limit_id": "codex",
        "primary_limit": {
            "window_minutes": 10080,
            "used_percent": 92,
            "resets_at": int(time.time()) + 1830,
        },
    }
    state = {
        "thread": {
            "model": {"display_name": "GPT"},
            "workspace": {"cwd": str(tmp_path)},
            "usage": {"context": {"used_percentage": 75}},
        },
        "account": {"rate_limits": [quota]},
    }
    weekly = "7d 92%→30m │ GPT │ ◐ 75% │ feature*"
    assert text(render(state)) == weekly
    quota["secondary_limit"] = {
        "window_minutes": 300,
        "used_percent": 0,
        "resets_at": int(time.time()) + 3600,
    }
    tree = render(state)
    assert text(tree).startswith(weekly + " │ 5h 0%→")
    assert any(
        n["props"]["color"] == "#ff5555" and n["children"] == ["92%"]
        for n in tree["children"]
    )
    del quota["primary_limit"]
    assert text(render(state)).startswith("GPT │ ◐ 75% │ feature* │ 5h 0%→")
