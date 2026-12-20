#!/usr/bin/env python3
"""Pixel diff of current regression screenshots against a baseline directory.

For each PNG in --current the script loads the same-named file from
--baseline and reports:

* ``bbox`` — ``[x0, y0, x1, y1]`` of changed pixels (per-channel delta
  greater than TOLERANCE), ``null`` when the frames are identical;
* ``changed_px`` / ``changed_pct`` — count and share (in %) of changed
  pixels relative to the whole frame;
* ``classification`` — matched allowed area or ``unclassified``;
* ``allowed`` — whether the diff falls inside an approved region;
* ``verdict`` — ``identical`` / ``allowed`` / ``NEEDS-REVIEW``.

Size mismatch or a missing baseline file is always ``NEEDS-REVIEW``:
geometry differences between shots are defects, not optimisations.

The report is printed as JSON and, with ``--output``, saved as a JSON
artifact (e.g. ``perf/customization-vr-diff.json``). Exit code is 1 when
any verdict is ``NEEDS-REVIEW`` — resolve those before committing.

Usage:
    python3 pixel_diff.py \
        --baseline docs/regression/baseline-pre-customization/macos \
        --current docs/regression/current \
        --output perf/customization-vr-diff.json

Needs Pillow (harness Python from ``load_workspace_dependencies``).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from PIL import Image, ImageChops

# Per-channel 0..255 delta that counts as a changed pixel.
TOLERANCE = 12
# Share of changed pixels (in %) below which a shot counts as identical.
IDENTICAL_PCT = 0.01

# Header / top-bar band: app-bar capsule and its actions at the top of the
# frame (top 220 physical px at pixelRatio 2). A diff bbox fully inside this
# band classifies as ``top-bar-only``.
TOP_BAR_PX = 220

# Filename prefixes of sections whose insertion the user approved, mapped to
# their classification names. Adjust per task and ONLY with explicit user
# approval; anything not matched here and outside the top-bar band is
# ``unclassified`` -> NEEDS-REVIEW.
APPROVED_SECTIONS = {
    "about": "about-section-insertion",
}


def _threshold_mask(diff: Image.Image) -> Image.Image:
    def thr(v: int) -> int:
        return 255 if v > TOLERANCE else 0

    r, g, b = diff.split()
    return ImageChops.lighter(
        ImageChops.lighter(r.point(thr), g.point(thr)), b.point(thr))


def _classify(name: str, bbox) -> tuple[str, bool]:
    x0, y0, x1, y1 = bbox
    if y1 <= TOP_BAR_PX:
        return "top-bar-only", True
    stem = Path(name).stem
    for prefix, classification in APPROVED_SECTIONS.items():
        if stem.startswith(prefix):
            return classification, True
    return "unclassified", False


def diff_one(baseline_path: Path, current_path: Path) -> dict:
    base = Image.open(baseline_path).convert("RGB")
    cur = Image.open(current_path).convert("RGB")
    if base.size != cur.size:
        return {
            "bbox": None, "changed_px": None, "changed_pct": None,
            "classification": "size-mismatch", "allowed": False,
            "verdict": "NEEDS-REVIEW",
            "note": f"baseline {base.size[0]}x{base.size[1]} vs current "
                    f"{cur.size[0]}x{cur.size[1]}",
        }
    mask = _threshold_mask(ImageChops.difference(base, cur))
    bbox = mask.getbbox()
    total = base.size[0] * base.size[1]
    if bbox is None:
        return {
            "bbox": None, "changed_px": 0, "changed_pct": 0.0,
            "classification": "identical", "allowed": True,
            "verdict": "identical",
        }
    changed_px = mask.histogram()[255]
    changed_pct = round(changed_px / total * 100, 3)
    classification, allowed = _classify(current_path.name, bbox)
    if changed_pct <= IDENTICAL_PCT:
        classification, allowed, verdict = "identical", True, "identical"
    else:
        verdict = "allowed" if allowed else "NEEDS-REVIEW"
    return {
        "bbox": list(bbox),
        "changed_px": changed_px,
        "changed_pct": changed_pct,
        "classification": classification,
        "allowed": allowed,
        "verdict": verdict,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--baseline", required=True,
                    help="directory with baseline PNGs")
    ap.add_argument("--current", required=True,
                    help="directory with current PNGs")
    ap.add_argument("--output", help="write the JSON report to this path")
    args = ap.parse_args()

    report = {}
    needs_review = 0
    for current_path in sorted(Path(args.current).glob("*.png")):
        baseline_path = Path(args.baseline) / current_path.name
        if baseline_path.exists():
            entry = diff_one(baseline_path, current_path)
        else:
            entry = {
                "bbox": None, "changed_px": None, "changed_pct": None,
                "classification": "missing-baseline", "allowed": False,
                "verdict": "NEEDS-REVIEW",
            }
        report[current_path.name] = entry
        if entry["verdict"] == "NEEDS-REVIEW":
            needs_review += 1

    text = json.dumps(report, indent=1, ensure_ascii=False)
    if args.output:
        out = Path(args.output)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text + "\n", encoding="utf-8")
    identical = sum(1 for e in report.values()
                    if e["classification"] == "identical")
    print(text)
    print(f"files: {len(report)}; identical: {identical}; "
          f"NEEDS-REVIEW: {needs_review}", file=sys.stderr)
    return 1 if needs_review else 0


if __name__ == "__main__":
    sys.exit(main())
