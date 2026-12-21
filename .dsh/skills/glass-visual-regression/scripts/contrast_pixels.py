#!/usr/bin/env python3
"""Pixel-level contrast measurement for glass regression screenshots.

For each screenshot (intake, narrow 390x844 @ pixelRatio 2) it measures:

* text contrast — the extreme-luminance cluster (text and icons) against
  the median panel fill of the floating bottom bar;
* rim contrast — the strongest luminance step at the capsule top edge
  against the panel fill.

Ratios use the WCAG relative-luminance formula. These are render-level
ESTIMATES: the extreme cluster approximates the label colour and the median
approximates the fill. The authoritative check is the token test
(`test/glass_contrast_test.dart`); investigate disagreements > 1:1.

Usage:
    python3 contrast_pixels.py shot1.png [shot2.png ...]

Needs Pillow (bundled with the harness Python or `pip install pillow`).
"""

from __future__ import annotations

import sys

from PIL import Image

# Logical geometry of the floating bottom bar (lib/theme/glass_tokens.dart):
# barHeight 62 + vertical padding 20 → the capsule sits 82..20 logical px
# above the bottom edge. Derived from the frame height, because older
# screenshots were captured at an 800-logical-px surface and newer ones at
# 844.
SCALE = 2
MARGIN = 8 * SCALE                             # skip the rim when sampling fill
RIM_BAND = 6 * SCALE                           # search band around the edge


def _capsule_y(img):
    h_logical = img.height / SCALE
    top = int((h_logical - 62 - 20) * SCALE)
    bottom = int((h_logical - 20) * SCALE)
    return top, bottom


def _channel(v: float) -> float:
    return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4


def _luminance(px) -> float:
    r, g, b = (c / 255 for c in px[:3])
    return 0.2126 * _channel(r) + 0.7152 * _channel(g) + 0.0722 * _channel(b)


def _contrast(la: float, lb: float) -> float:
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)


def _capsule_bounds(img, y_mid: int):
    """Find capsule x-range on a row: pixels that differ from the page."""
    width = img.width
    row = [img.getpixel((x, y_mid)) for x in range(width)]
    edge_x = [x for x in range(1, width - 1)
              if _luminance(row[x - 1]) != _luminance(row[x])]
    # The capsule interior is the widest contiguous run next to the centre.
    cx = width // 2
    left = cx
    while left > 0 and not _is_page(row[left - 1], row[cx]):
        left -= 1
    right = cx
    while right < width - 1 and not _is_page(row[right + 1], row[cx]):
        right += 1
    return left, right


def _is_page(a, b) -> bool:
    """True when colours are far apart (backdrop vs panel)."""
    return _contrast(_luminance(a), _luminance(b)) > 2.0


def measure(path: str) -> dict:
    img = Image.open(path).convert("RGB")
    if abs(img.width / img.height - 390 / 844) > 0.02:
        return {"file": path, "error": f"unexpected size {img.size}"}

    capsule_top, capsule_bottom = _capsule_y(img)
    y_mid = (capsule_top + capsule_bottom) // 2
    left, right = _capsule_bounds(img, y_mid)
    inner = img.crop((left + MARGIN, capsule_top + MARGIN,
                      right - MARGIN, capsule_bottom - MARGIN))
    fill_l = _median_luminance(inner)

    # Text cluster: 2 % of capsule pixels farthest from the fill luminance.
    lums = sorted(_luminance(p) for p in inner.getdata())
    n = max(1, len(lums) // 50)
    dark = sum(lums[:n]) / n
    light = sum(lums[-n:]) / n
    text_c = max(_contrast(fill_l, dark), _contrast(fill_l, light))

    # Rim: strongest step against the fill just inside the top edge (pixels
    # above the edge belong to the page backdrop and would swamp the rim).
    rim_c = 0.0
    band_top, band_bottom = capsule_top + 1, capsule_top + RIM_BAND
    for x in range(left + SCALE, right - SCALE, SCALE):
        for y in range(band_top, band_bottom):
            l = _luminance(img.getpixel((x, y)))
            c = _contrast(fill_l, l)
            if c > rim_c:
                rim_c = c

    return {
        "file": path,
        "text": round(text_c, 2),
        "rim": round(rim_c, 2),
        "verdict": "OK" if text_c >= 4.5 and rim_c >= 3.0 else "FAIL",
    }


def _median_luminance(img) -> float:
    lums = sorted(_luminance(p) for p in img.getdata())
    return lums[len(lums) // 2]


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    rows = [measure(p) for p in sys.argv[1:]]
    print(f"{'file':60} {'text':>7} {'rim':>7} verdict")
    for r in rows:
        if "error" in r:
            print(f"{r['file']:60}  ERROR {r['error']}")
        else:
            print(f"{r['file']:60} {r['text']:>6.2f}:1 {r['rim']:>6.2f}:1 "
                  f"{r['verdict']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
