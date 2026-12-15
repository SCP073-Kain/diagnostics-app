#!/usr/bin/env python3
"""Desktop launcher icons from the Android adaptive icon.

Reads the Android mipmaps (background colour from values/colors.xml,
foreground PNG) and regenerates:

* macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_*.png
* windows/runner/resources/app_icon.ico (16..256)

Geometry is measured from the composed Android launcher icon so the desktop
icon keeps the same proportions: full-bleed rounded square, corner radius
~20% of the side, the foreground layer covering the whole canvas (the visible
phone glyph lands at the same relative size as on Android).

Usage: python3 scripts/generate_desktop_icons.py
"""

from __future__ import annotations

import io
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ANDROID_RES = ROOT / "android" / "app" / "src" / "main" / "res"
MACOS_ICONSET = (
    ROOT / "macos" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
)
WINDOWS_ICON = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"

MASTER = 4096  # draw oversized, then downscale for smooth edges


def read_background_color() -> tuple[int, int, int]:
    colors_xml = (ANDROID_RES / "values" / "colors.xml").read_text(encoding="utf-8")
    match = re.search(
        r'name="ic_launcher_background">#([0-9A-Fa-f]{6})', colors_xml
    )
    if not match:
        raise SystemExit("ic_launcher_background not found in colors.xml")
    value = match.group(1)
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))  # type: ignore[return-value]


def measure_corner_radius() -> float:
    """Corner-radius fraction from the largest composed launcher icon."""
    png = sorted(ANDROID_RES.glob("mipmap-*/ic_launcher.png"), key=lambda p: -p.stat().st_size)[0]
    alpha = Image.open(png).convert("RGBA").split()[-1]
    width = alpha.size[0]
    pixels = alpha.load()
    first_row = next(y for y in range(width) if max(pixels[x, y] for x in range(width)) > 128)
    inset = next(x for x in range(width) if pixels[x, first_row] > 128)
    return inset / width


def compose_master(radius_fraction: float) -> Image.Image:
    foreground = Image.open(
        ANDROID_RES / "mipmap-xxxhdpi" / "ic_launcher_foreground.png"
    ).convert("RGBA").resize((MASTER, MASTER), Image.LANCZOS)

    radius = int(MASTER * radius_fraction)
    canvas = Image.new("RGBA", (MASTER, MASTER), (0, 0, 0, 0))
    mask = Image.new("L", (MASTER, MASTER), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, MASTER - 1, MASTER - 1), radius=radius, fill=255
    )
    background = Image.new("RGBA", (MASTER, MASTER), read_background_color() + (255,))
    canvas.paste(background, (0, 0), mask)
    canvas.alpha_composite(foreground)
    return canvas


def write_macos(master: Image.Image) -> None:
    for size in (16, 32, 64, 128, 256, 512, 1024):
        target = MACOS_ICONSET / f"app_icon_{size}.png"
        master.resize((size, size), Image.LANCZOS).save(target)
        print(f"wrote {target.relative_to(ROOT)}")


def write_windows(master: Image.Image) -> None:
    sizes = (16, 24, 32, 48, 64, 128, 256)
    frames = [master.resize((s, s), Image.LANCZOS) for s in sizes]
    buffer = io.BytesIO()
    frames[-1].save(buffer, format="ICO", sizes=[(s, s) for s in sizes])
    WINDOWS_ICON.parent.mkdir(parents=True, exist_ok=True)
    WINDOWS_ICON.write_bytes(buffer.getvalue())
    print(f"wrote {WINDOWS_ICON.relative_to(ROOT)} ({', '.join(map(str, sizes))})")


def main() -> None:
    radius = measure_corner_radius()
    print(f"corner radius fraction: {radius:.3f}")
    master = compose_master(radius)
    write_macos(master)
    write_windows(master)
    return None


if __name__ == "__main__":
    sys.exit(main())
