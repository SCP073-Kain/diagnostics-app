#!/usr/bin/env python3
"""Фаза 2, шаг 1: дижесты сессий с маскированием секретов ДО записи на диск.

Правила:
- user/message — до MAX_USER символов (инструкции пользователя важны полностью);
- assistant/message — до MAX_ASSISTANT символов (первая часть);
- tool/call — имя + до 100 символов аргументов;
- tool/result — не включается;
- секреты маскируются регулярками до записи.
Выход: memory_work/digests/<sid>/chunk-N.txt + memory_work/digests/manifest.json
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SESS_DIR = os.path.expanduser(
    "~/.dsh/sessions/--Users-diotim-Downloads-phone_intake_flutter--"
)
OUT_DIR = os.path.join(ROOT, "digests")
MAX_USER = 4000
MAX_ASSISTANT = 300
MAX_TOOL = 100
CHUNK = 180_000

MASKS = [
    (re.compile(r"gh[pousr]_[A-Za-z0-9]{20,}"), "[REDACTED:github-token]"),
    (re.compile(r"github_pat_[A-Za-z0-9_]{20,}"), "[REDACTED:github-pat]"),
    (re.compile(r"sk-[A-Za-z0-9_-]{16,}"), "[REDACTED:api-key]"),
    (re.compile(r"AKIA[0-9A-Z]{16}"), "[REDACTED:aws-key]"),
    (re.compile(r"AIza[0-9A-Za-z_-]{30,}"), "[REDACTED:google-key]"),
    (re.compile(r"xox[abpo]-[A-Za-z0-9-]{10,}"), "[REDACTED:slack-token]"),
    (re.compile(r"eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"), "[REDACTED:jwt]"),
    (re.compile(r"(?i)(api[_-]?key|token|secret|passwd|password|pwd)\s*[=:]\s*[\"']?[^\s\"']{8,}", ),
     r"\1=[REDACTED]"),
    (re.compile(r"(?i)bearer\s+[A-Za-z0-9._-]{16,}"), "bearer [REDACTED]"),
    (re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b"), "[REDACTED:email]"),
    (re.compile(r"\b(?:\+?7|8)[\s\-(]?\d{3}[\s\-)]?\d{3}[\s\-]?\d{2}[\s\-]?\d{2}\b"), "[REDACTED:phone]"),
    (re.compile(r"\b\d{15}\b(?![\d%])"), "[REDACTED:imei-like-15d]"),
    (re.compile(r"\b([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b"), "[REDACTED:mac]"),
    (re.compile(r"(?i)\b(serial[^\n:]*|imei|meid|udid|sn)\s*[:=]\s*[A-Za-z0-9-]{6,}", ),
     r"\1=[REDACTED]"),
]


def mask(text):
    for rx, repl in MASKS:
        text = rx.sub(repl, text)
    return text


def first_user_prompt(raw_lines):
    for o in raw_lines:
        if o.get("type") == "user/message":
            c = o.get("data", {}).get("content", [])
            txts = [p.get("text", "") for p in c if isinstance(p, dict) and p.get("type") == "text"]
            return mask("\n".join(txts))[:MAX_USER]
    return ""


def build_lines(raw_bytes):
    events = []
    for line in raw_bytes.splitlines():
        if not line:
            continue
        try:
            o = json.loads(line)
        except Exception:
            continue
        t = o.get("type", "")
        if t == "user/message":
            c = o.get("data", {}).get("content", [])
            txts = [p.get("text", "") for p in c if isinstance(p, dict) and p.get("type") == "text"]
            txt = mask("\n".join(txts)).strip()
            if txt:
                events.append(("USER", txt[:MAX_USER]))
        elif t == "assistant/message":
            c = o.get("data", {}).get("content", [])
            txts = [p.get("text", "") for p in c if isinstance(p, dict) and p.get("type") == "text"]
            txt = mask("\n".join(txts)).strip()
            if txt:
                events.append(("AGENT", txt[:MAX_ASSISTANT]))
        elif t == "tool/call":
            d = o.get("data") or {}
            name = d.get("name", "?")
            args = d.get("arguments")
            if not isinstance(args, str):
                args = json.dumps(args or {}, ensure_ascii=False)
            events.append(("TOOL", mask(f"{name}({args[:MAX_TOOL]})")))
    return events


def main():
    index_path = os.path.join(ROOT, "index.jsonl")
    rows = [json.loads(l) for l in open(index_path, encoding="utf-8")]
    targets = [r for r in rows if r.get("status") == "to_summarize"]
    os.makedirs(OUT_DIR, exist_ok=True)
    manifest = []
    for r in targets:
        sid = r["session_id"]
        zpath = os.path.join(SESS_DIR, r["dir"], "session.v4.jsonl.zstd")
        raw = subprocess.run(["zstd", "-dc", zpath], capture_output=True, timeout=300).stdout
        lines = []
        for line in raw.splitlines():
            try:
                o = json.loads(line)
            except Exception:
                continue
            if o.get("type") == "session/title" and o.get("data", {}).get("title"):
                lines.append(f"TITLE: {o['data']['title']}")
                break
        events = build_lines(raw)
        # чанки по объёму
        chunks, cur, size = [], [], 0
        for kind, txt in events:
            s = len(txt)
            if size + s > CHUNK and cur:
                chunks.append(cur)
                cur, size = [], 0
            cur.append(f"[{kind}] {txt}")
            size += s
        if cur:
            chunks.append(cur)
        sdir = os.path.join(OUT_DIR, sid)
        os.makedirs(sdir, exist_ok=True)
        paths = []
        for i, ch in enumerate(chunks, 1):
            p = os.path.join(sdir, f"chunk-{i:03d}.txt")
            with open(p, "w", encoding="utf-8") as f:
                f.write(f"SESSION {sid} chunk {i}/{len(chunks)}\n\n" + "\n".join(ch))
            paths.append(p)
        prompt = first_user_prompt([json.loads(l) for l in raw.splitlines() if l.strip()])
        pp = os.path.join(sdir, "prompt.txt")
        with open(pp, "w", encoding="utf-8") as f:
            f.write(prompt)
        manifest.append({
            "session_id": sid,
            "date": r["date"],
            "title": r["title"],
            "chunks": len(chunks),
            "chunk_bytes": sum(os.path.getsize(p) for p in paths),
            "prompt_bytes": os.path.getsize(pp),
            "events": len(events),
        })
        print(f"{sid[:40]} chunks={len(chunks)} digestKB={sum(os.path.getsize(p) for p in paths)//1024}")
    with open(os.path.join(OUT_DIR, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
    total = sum(m["chunk_bytes"] + m["prompt_bytes"] for m in manifest)
    print(f"TOTAL digest MB: {total/1e6:.1f} for {len(manifest)} sessions")


if __name__ == "__main__":
    sys.exit(main())
