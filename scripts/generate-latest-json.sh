#!/usr/bin/env bash
#
# Generates latest.json for the updater from the artifacts in a release folder.
#
# Usage:
#   scripts/generate-latest-json.sh <artifacts-dir> <version> [output] [notes-file]
#
# The artifact file names decide the platform key:
#   *-android-*.apk            -> android-arm64
#   *-macos-*.app.tar.gz       -> macos-aarch64
#   *-macos-x86_64-*.app.tar.gz-> macos-x86_64
#   *-windows-*.exe|*.msi      -> windows-x86_64
#   *-linux-*.AppImage|*.deb   -> linux-x86_64
set -euo pipefail

ARTIFACTS_DIR="${1:?artifacts dir is required}"
VERSION="${2:?version is required}"
OUT="${3:-latest.json}"
NOTES_FILE="${4:-}"

if [ ! -d "$ARTIFACTS_DIR" ]; then
  echo "ERROR: $ARTIFACTS_DIR not found" >&2
  exit 1
fi

# Repository that actually hosts the artifacts (the public mirror in CI).
RELEASE_REPO="${RELEASE_REPO:-${GITHUB_REPOSITORY:-OWNER/diagnostics-app}}"

python3 - "$ARTIFACTS_DIR" "$VERSION" "$OUT" "$NOTES_FILE" "$RELEASE_REPO" <<'PY'
import hashlib
import json
import os
import sys
from datetime import datetime, timezone

artifacts_dir, version, out_path, notes_file, release_repo = sys.argv[1:6]

NOTES = ""
if notes_file and os.path.exists(notes_file):
    NOTES = open(notes_file, encoding="utf-8").read().strip()

# Longest suffix first so "macos-x86_64" wins over "macos".
RULES = [
    ("macos-x86_64", ("macos-x86_64", ".app.tar.gz")),
    ("macos-aarch64", ("macos", ".app.tar.gz")),
    ("android-arm64", (".apk",)),
    ("windows-x86_64", (".exe", ".msi")),
    ("linux-x86_64", (".AppImage", ".deb")),
]


def platform_key(name: str):
    lower = name.lower()
    if not any(token in lower for token in (".apk", ".dmg", ".tar.gz", ".exe", ".msi", ".appimage", ".deb")):
        return None
    if "macos" in lower and lower.endswith(".dmg"):
        return "macos-aarch64"
    if "macos-x86_64" in lower and lower.endswith(".app.tar.gz"):
        return "macos-x86_64"
    if "macos" in lower and lower.endswith(".app.tar.gz"):
        return "macos-aarch64"
    if lower.endswith(".apk"):
        return "android-arm64"
    if lower.endswith(".exe") or lower.endswith(".msi"):
        return "windows-x86_64"
    if lower.endswith(".appimage") or lower.endswith(".deb"):
        return "linux-x86_64"
    return None


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


platforms = {}
for name in sorted(os.listdir(artifacts_dir)):
    path = os.path.join(artifacts_dir, name)
    if not os.path.isfile(path):
        continue
    key = platform_key(name)
    if key is None:
        continue
    entry = {
        "url": f"https://github.com/{release_repo}/releases/download/v{version}/{name}",
        "sha256": sha256(path),
        "size": os.path.getsize(path),
    }
    signature = path + ".sig"
    if os.path.exists(signature):
        entry["signature"] = open(signature, encoding="utf-8").read().strip()
    platforms[key] = entry

if not platforms:
    print("ERROR: no recognisable artifacts found", file=sys.stderr)
    sys.exit(1)

manifest = {
    "version": version,
    "pub_date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "notes": NOTES,
    "platforms": platforms,
}

with open(out_path, "w", encoding="utf-8") as handle:
    json.dump(manifest, handle, ensure_ascii=False, indent=2)
    handle.write("\n")

print(
    f"latest.json written to {out_path} with {len(platforms)} platform(s) "
    f"for {release_repo}: {', '.join(sorted(platforms))}"
)
PY
