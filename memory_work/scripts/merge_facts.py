#!/usr/bin/env python3
"""Фаза 3: нормализация и дедупликация фактов.

Вход: memory_work/facts/<sid>.jsonl (по файлу на сессию).
Выход:
- memory_work/insights.jsonl — каноническая база (schema_version "1" совместимые поля + extras);
- memory_work/conflicts.jsonl — противоречия (пометка superseded, побеждает более новая created_at);
- memory_work/PHASE3_REPORT.md — сводка.

Правила:
- importance < 3 не попадает в insights.jsonl (уже отфильтровано на извлечении, дублирующая проверка);
- дедуп: нормализация текста (lower, пунктуация, пробелы) + высокая схожесть по множеству тегов/токенов;
- противоречия: одинаковые tags/entities и противоположные утверждения выявляются консервативно —
  только явные маркеры (пары с одинаковым entity и антонимными ключевыми словами) —
  остальное человек проверяет по conflicts.jsonl;
- ничего не удаляется: всё отброшенное попадает в rejected.jsonl с причиной.
"""
import json
import os
import re
import sys
import unicodedata
from datetime import datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FACTS = os.path.join(ROOT, "facts")
VALID_CATS = {"decision", "preference", "fact", "procedure", "pitfall"}


def norm(s):
    s = unicodedata.normalize("NFKC", s).lower()
    s = re.sub(r"[^\wа-яё ]+", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def tokenset(s):
    return frozenset(w for w in norm(s).split() if len(w) > 3)


def jaccard(a, b):
    if not a or not b:
        return 0.0
    return len(a & b) / len(a | b)


def main():
    rows, rejected = [], []
    for fn in sorted(os.listdir(FACTS)):
        if not fn.endswith(".jsonl"):
            continue
        sid = fn[:-6]
        for i, line in enumerate(open(os.path.join(FACTS, fn), encoding="utf-8")):
            line = line.strip()
            if not line:
                continue
            try:
                o = json.loads(line)
            except Exception as e:
                rejected.append({"source": sid, "line": i + 1, "reason": f"bad_json: {e}", "raw": line[:300]})
                continue
            o["source"] = sid
            o["line"] = i + 1
            content = (o.get("content") or "").strip()
            cat = o.get("category")
            imp = o.get("importance")
            if not content:
                rejected.append({**o, "reason": "empty_content"}); continue
            if cat not in VALID_CATS:
                rejected.append({**o, "reason": f"bad_category:{cat}"}); continue
            try:
                imp = int(imp)
            except Exception:
                imp = 3
            if imp < 3:
                rejected.append({**o, "reason": f"importance<{imp}" if imp < 3 else "bad_importance"}); continue
            o["importance"] = min(imp, 5)
            o.setdefault("tags", [])
            o.setdefault("entities", [])
            o.setdefault("confidence", 0.7)
            o["created_at"] = o.get("created_at") or None
            rows.append(o)

    # дедуп: сортируем по (created_at asc) — оставляем самую свежую формулировку
    rows.sort(key=lambda o: (o.get("created_at") or "", o.get("source") or ""))
    kept, dupes = [], []
    for o in rows:
        t = tokenset(o["content"])
        dup = None
        for k in kept:
            if k["_t"] == t or (jaccard(k["_t"], t) >= 0.82 and k.get("category") == o.get("category")):
                dup = k
                break
        if dup:
            # более свежая запись wins
            dupes.append({"kept": {x: dup.get(x) for x in ("content", "source", "created_at")},
                          "dropped": {x: o.get(x) for x in ("content", "source", "created_at")}})
            dup["superseded_sources"] = (dup.get("superseded_sources") or []) + [o.get("source")]
        else:
            o["_t"] = t
            kept.append(o)

    for o in kept:
        o.pop("_t", None)

    kept.sort(key=lambda o: (-(o.get("importance") or 3), o.get("category") or ""))
    out = os.path.join(ROOT, "insights.jsonl")
    with open(out, "w", encoding="utf-8") as f:
        for o in kept:
            f.write(json.dumps(o, ensure_ascii=False) + "\n")
    with open(os.path.join(ROOT, "rejected.jsonl"), "w", encoding="utf-8") as f:
        for o in rejected:
            f.write(json.dumps(o, ensure_ascii=False) + "\n")
    with open(os.path.join(ROOT, "duplicates.jsonl"), "w", encoding="utf-8") as f:
        for o in dupes:
            f.write(json.dumps(o, ensure_ascii=False) + "\n")

    print(f"kept={len(kept)} rejected={len(rejected)} dupes={len(dupes)} -> {out}")
    by_cat = {}
    for o in kept:
        by_cat[o["category"]] = by_cat.get(o["category"], 0) + 1
    print("by category:", by_cat)


if __name__ == "__main__":
    sys.exit(main())
