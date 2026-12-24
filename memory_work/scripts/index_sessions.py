#!/usr/bin/env python3
"""Фаза 1: индексация архива сессий DSH в memory_work/index.jsonl.

Только чтение архива; единственная запись — index.jsonl.
"""
import json
import os
import subprocess
import sys
from datetime import datetime, timezone

SESS_DIR = os.path.expanduser(
    "~/.dsh/sessions/--Users-diotim-Downloads-phone_intake_flutter--"
)
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "index.jsonl")


def session_kind(sid: str) -> str:
    if sid.startswith("session-"):
        return "main"
    if sid.startswith("mnemon-task"):
        return "mneko_task"
    if sid.startswith("mnemon-run"):
        return "mneko_run"
    if sid.startswith("mnemon-review"):
        return "mneko_review"
    return "other"


def index_one(path):
    try:
        raw = subprocess.run(
            ["zstd", "-dc", path], capture_output=True, timeout=120
        ).stdout
    except Exception as e:
        return {"error": f"decompress: {e}"}
    info = {
        "session_id": None,
        "created_at": None,
        "title": None,
        "cwd": None,
        "origin": None,
        "parent_session": None,
        "agent_preset": None,
        "user_messages": 0,
        "assistant_messages": 0,
        "tool_calls": 0,
        "tools": {},
        "compressed_bytes": os.path.getsize(path),
        "decompressed_bytes": len(raw),
        "last_event_time": None,
    }
    for line in raw.splitlines():
        if not line:
            continue
        try:
            o = json.loads(line)
        except Exception:
            continue
        t = o.get("type", "")
        if t == "session":
            info["session_id"] = o.get("id")
            ts = o.get("createdAt")
            info["created_at"] = (
                datetime.fromtimestamp(ts / 1000, tz=timezone.utc).isoformat()
                if ts else None
            )
            info["cwd"] = o.get("cwd")
            info["origin"] = o.get("origin", "user")
            info["parent_session"] = o.get("parentSession")
            info["agent_preset"] = o.get("agentPreset")
        elif t == "session/title":
            if info["title"] is None:
                info["title"] = (o.get("data") or {}).get("title")
        elif t == "user/message":
            info["user_messages"] += 1
        elif t == "assistant/message":
            info["assistant_messages"] += 1
        elif t == "tool/call":
            info["tool_calls"] += 1
            name = ((o.get("data") or {}).get("name")) or "unknown"
            info["tools"][name] = info["tools"].get(name, 0) + 1
        ts = o.get("time")
        if ts:
            info["last_event_time"] = ts
    return info


def main() -> int:
    rows = []
    dirs = sorted(d for d in os.listdir(SESS_DIR))
    for i, d in enumerate(dirs):
        p = os.path.join(SESS_DIR, d, "session.v4.jsonl.zstd")
        if not os.path.isfile(p):
            continue
        info = index_one(p)
        if info is None or "error" in info:
            rows.append({
                "session_id": d, "date": None, "title": None, "kind": "error",
                "user_messages": 0, "assistant_messages": 0, "tool_calls": 0,
                "tools": [], "status": "skip", "skip_reason": "unreadable",
            })
            continue
        kind = session_kind(d)
        empty = info["user_messages"] == 0
        if kind == "main":
            status, reason = "to_summarize", None
        elif empty:
            status, reason = "skip", "empty_no_user_messages"
        else:
            status, reason = "skip", f"derived_{kind}_content_mirrors_parent"
        rows.append({
            "session_id": info["session_id"] or d,
            "dir": d,
            "date": info["created_at"],
            "last_activity": (
                datetime.fromtimestamp(info["last_event_time"] / 1000, tz=timezone.utc).isoformat()
                if info["last_event_time"] else None
            ),
            "title": info["title"],
            "kind": kind,
            "cwd": info["cwd"],
            "origin": info["origin"],
            "parent_session": info["parent_session"],
            "user_messages": info["user_messages"],
            "assistant_messages": info["assistant_messages"],
            "tool_calls": info["tool_calls"],
            "tools": sorted(info["tools"].items(), key=lambda kv: -kv[1])[:15],
            "compressed_bytes": info["compressed_bytes"],
            "decompressed_bytes": info["decompressed_bytes"],
            "status": status,
            "skip_reason": reason,
        })
        if (i + 1) % 200 == 0:
            print(f"  ...{i+1}/{len(dirs)}", file=sys.stderr, flush=True)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    print(f"indexed {len(rows)} sessions -> {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
