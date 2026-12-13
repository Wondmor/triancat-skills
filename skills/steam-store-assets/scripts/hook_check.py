# -*- coding: utf-8 -*-
"""Cursor 钩子：改过 steam-assets 里的图之后，检查分辨率。"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check_assets import IMAGE_EXT, asset_root, check_tree, find_project

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def emit(payload):
    sys.stdout.write(json.dumps(payload, ensure_ascii=False))


def mentions_assets(value, root):
    if isinstance(value, dict):
        return any(mentions_assets(item, root) for item in value.values())
    if isinstance(value, list):
        return any(mentions_assets(item, root) for item in value)
    if not isinstance(value, str):
        return False
    text = value.replace("\\", "/").lower()
    root_text = str(root).replace("\\", "/").lower()
    if root_text in text:
        return True
    return "steam-assets" in text and any(text.endswith(ext) or ext in text for ext in IMAGE_EXT)


def main():
    raw = sys.stdin.read().lstrip("\ufeff")
    if not raw.strip():
        emit({})
        return 0
    try:
        payload = json.loads(raw)
    except json.JSONDecodeError:
        emit({})
        return 0

    event = payload.get("hook_event_name") or ""
    project = Path(payload.get("cwd") or __import__("os").environ.get("CURSOR_PROJECT_DIR") or Path.cwd())
    project = find_project(project)
    root = asset_root(project)

    if event == "stop":
        if payload.get("status") not in (None, "completed"):
            emit({})
            return 0
        passed, lines = check_tree(root)
        if passed:
            emit({})
            return 0
        text = "\n".join(lines)
        emit({
            "followup_message": "steam-assets 里有图不符合 Steam 的尺寸要求。按下面的结果改好对应文件，不要改别的：\n" + text
        })
        return 0

    tool_input = payload.get("tool_input") or payload
    if isinstance(tool_input, str):
        try:
            tool_input = json.loads(tool_input)
        except json.JSONDecodeError:
            tool_input = {"command": tool_input}
    if not mentions_assets(tool_input, root) and not mentions_assets(payload.get("file_path"), root):
        emit({})
        return 0

    passed, lines = check_tree(root)
    if passed:
        emit({})
        return 0
    emit({
        "additional_context": "刚改过的 Steam 图没有通过尺寸检查。先改这些文件再继续：\n" + "\n".join(lines)
    })
    return 0


if __name__ == "__main__":
    sys.exit(main())
