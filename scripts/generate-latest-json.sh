#!/usr/bin/env bash
#
# Generates latest.json for the updater from the artifacts in a release folder.
#
# Usage:
#   scripts/generate-latest-json.sh <artifacts-dir> <version> [output] [notes-file] [version-code]
#
# The artifact file names decide the platform key:
#   *-android-*.apk            -> android-arm64
#   *-macos-x86_64-*.dmg       -> macos-x86_64 (legacy, not built anymore)
#   *-macos-*.dmg              -> macos-aarch64
#   *-windows-*.exe|*.msi      -> windows-x86_64
# Linux gets one key per package format — a single key made AppImage and .deb
# overwrite each other:
#   *linux-x86_64*.AppImage    -> linux-x86_64-appimage
#   *.deb                      -> linux-x86_64-deb
#   *linux-x86_64*.tar.gz      -> linux-x86_64-tar.gz
#   the same with aarch64|arm64 in the name -> linux-aarch64-{appimage,deb,tar.gz}
#
# The versionCode (the "+N" of pubspec.yaml) is written into version_code: it
# is what the updater and release-preflight compare across channels.
set -euo pipefail

ARTIFACTS_DIR="${1:?artifacts dir is required}"
VERSION="${2:?version is required}"
OUT="${3:-latest.json}"
NOTES_FILE="${4:-}"
VERSION_CODE="${5:-}"

# Fall back to the "+N" of pubspec.yaml when the code is not passed.
if [ -z "$VERSION_CODE" ]; then
  VERSION_CODE=$(grep -E '^version:' pubspec.yaml | head -1 | sed -E 's/.*\+([0-9]+).*/\1/')
fi
if [ -z "$VERSION_CODE" ]; then
  echo "ERROR: no versionCode (pass it or use pubspec.yaml version: X.Y.Z+N)" >&2
  exit 1
fi

if [ ! -d "$ARTIFACTS_DIR" ]; then
  echo "ERROR: $ARTIFACTS_DIR not found" >&2
  exit 1
fi

if [[ "$VERSION" == *-* ]]; then
  echo "WARNING: $VERSION is a pre-release. Beta builds are private:" >&2
  echo "  this latest.json must NOT be uploaded to public GitHub Releases" >&2
  echo "  (diagnostics-app or diagnostics-app-releases). Publish the beta to" >&2
  echo "  the private repository or the closed post instead." >&2
fi

# Repository that actually hosts the artifacts (the public mirror in CI).
RELEASE_REPO="${RELEASE_REPO:-${GITHUB_REPOSITORY:-OWNER/diagnostics-app}}"

python3 - "$ARTIFACTS_DIR" "$VERSION" "$OUT" "$NOTES_FILE" "$RELEASE_REPO" "$VERSION_CODE" <<'PY'
import hashlib
import json
import os
import sys
from datetime import datetime, timezone

artifacts_dir, version, out_path, notes_file, release_repo, version_code = sys.argv[1:7]

NOTES = ""
if notes_file and os.path.exists(notes_file):
    NOTES = open(notes_file, encoding="utf-8").read().strip()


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
    # Linux: one key per package format so distinct assets never overwrite
    # each other under a single linux-x86_64 key.
    if lower.endswith(".deb"):
        arch = "aarch64" if ("aarch64" in lower or "arm64" in lower) else "x86_64"
        return f"linux-{arch}-deb"
    if lower.endswith(".appimage"):
        arch = "aarch64" if ("aarch64" in lower or "arm64" in lower) else "x86_64"
        return f"linux-{arch}-appimage"
    if "linux" in lower and lower.endswith(".tar.gz"):
        arch = "aarch64" if ("aarch64" in lower or "arm64" in lower) else "x86_64"
        return f"linux-{arch}-tar.gz"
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
    "version_code": int(version_code),
    "pub_date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "notes": NOTES,
    "platforms": platforms,
}

with open(out_path, "w", encoding="utf-8") as handle:
    json.dump(manifest, handle, ensure_ascii=False, indent=2)
    handle.write("\n")

print(
    f"latest.json written to {out_path} with {len(platforms)} platform(s), "
    f"version_code={version_code} for {release_repo}: "
    f"{', '.join(sorted(platforms))}"
)
PY
