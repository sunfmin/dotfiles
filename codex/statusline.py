"""Adapt Codex status line snapshots to the shared Claude footer."""

import json
import os
import re
import subprocess
import sys
from pathlib import Path

SERVER = "dotfiles-statusline"
TOOL = "statusline"
URI = f"ui://{SERVER}/footer"
RENDERER = Path(__file__).resolve().parents[1] / "claude" / "statusline.sh"


def render(state: dict) -> dict:
    thread = state.get("thread", {})
    context = thread.get("usage", {}).get("context", {})
    # Claude computes a ratio from counts. Normalize Codex's percentage
    # to a 100-unit window when it supplies that ratio directly.
    used = context.get("used_tokens") or 0
    size = context.get("context_window_size") or 0
    if context.get("used_percentage") is not None:
        used, size = int(context["used_percentage"]), 100
    limits = state.get("account", {}).get("rate_limits", [])
    quota = next((q for q in limits if q["limit_id"] == "codex"), {})
    rates = {}
    for key in ("primary_limit", "secondary_limit"):
        window = quota.get(key)
        if window and (
            name := {300: "five_hour", 10080: "seven_day"}.get(window["window_minutes"])
        ):
            rates[name] = {
                "used_percentage": window["used_percent"],
                "resets_at": window.get("resets_at"),
            }
    payload = {
        "model": {
            "display_name": thread.get("model", {}).get("display_name") or "Codex"
        },
        "cwd": thread.get("workspace", {}).get("cwd") or "/",
        "context_window": {
            "context_window_size": size,
            "current_usage": {"input_tokens": used if size else 0},
        },
        "rate_limits": rates,
    }
    # Claude's account and fallback usage must never appear in Codex.
    env = os.environ.copy()
    env.pop("STABLEHAND_ACCOUNT", None)
    try:
        line = subprocess.check_output(
            ["bash", str(RENDERER)],
            input=json.dumps(payload),
            text=True,
            timeout=3,
            env=env,
        )
    except (OSError, subprocess.SubprocessError):
        line = payload["model"]["display_name"]

    # The TUI takes styled text nodes instead of ANSI escape sequences.
    children = []
    color = None
    for part in re.split(r"(\x1b\[[0-9;]*m)", line):
        if part.startswith("\x1b["):
            code = part[2:-1]
            color = "#888888" if code == "2" else None
            if code.startswith("38;2;"):
                color = "#" + bytes(map(int, code.split(";")[2:])).hex()
        elif part:
            children.append(
                {"type": "text", "props": {"color": color}, "children": [part]}
            )
    return {"type": "text", "props": {"preserveWhitespace": True}, "children": children}


def respond(method: str, params: dict) -> dict:
    resource = {"name": "footer", "uri": URI, "mimeType": "application/json"}
    match method:
        case "initialize":
            return {
                "protocolVersion": "2025-06-18",
                "capabilities": {"tools": {}, "resources": {}},
                "serverInfo": {"name": SERVER, "version": "1.0"},
            }
        case "ping":
            return {}
        case "tools/list":
            entry = {"type": "statusline", "resourceUri": URI}
            return {
                "tools": [
                    {
                        "name": TOOL,
                        "title": "Dotfiles status line",
                        "description": "Show the Codex footer.",
                        "inputSchema": {"type": "object", "properties": {}},
                        "_meta": {"openai/ui": {"entrypoints": [entry]}},
                    }
                ]
            }
        case "tools/call" if params.get("name") == TOOL:
            return {"content": [{"type": "text", "text": URI}]}
        case "resources/list":
            return {"resources": [resource]}
        case "resources/templates/list":
            return {"resourceTemplates": []}
        case "resources/read" if params.get("uri") == URI:
            state = params.get("_meta", {}).get("com.openai/codex-statusline-state", {})
            return {"contents": [{**resource, "text": json.dumps(render(state))}]}
        case _:
            raise KeyError(method)


if __name__ == "__main__":
    for line in sys.stdin:
        reply: dict[str, object] = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if "id" not in request:
                continue
            reply["id"] = request["id"]
            reply["result"] = respond(request["method"], request.get("params", {}))
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method not found"}
        except (ValueError, TypeError, AttributeError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)
