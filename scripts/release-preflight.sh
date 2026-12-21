#!/usr/bin/env bash
#
# Pre-flight checks for a release: run before uploading anything to the mirror.
#
# Usage:
#   scripts/release-preflight.sh <artifacts-dir> [--published]
#
# It answers the question "will an installed app actually be able to update to
# this release?":
#
#   * the client reads releases through the GitHub Releases API and matches
#     assets by file name, so the APK must contain the `android` and `arm64`
#     tokens (`assetFor('android-arm64')`), and the DMG must contain `macos`;
#   * the stable channel reads `releases/latest`, which never serves a
#     pre-release, so a pre-release cannot leak into the stable channel;
#   * versionCode must be strictly greater than the installed one, and the
#     signing certificate must match, or Android refuses the install;
#   * `latest.json` is still attached for old 1.0.x clients (they read it from
#     `releases/latest/download/latest.json`) and for manual checks, so a
#     stable release must carry one that matches the artifacts.
#
# `--published` additionally downloads the newest stable APK from the mirror
# and compares versionCode with it (needs network and `gh`).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DIR="${1:?artifacts dir is required (e.g. dist/android)}"
CHECK_PUBLISHED=0
[ "${2:-}" = "--published" ] && CHECK_PUBLISHED=1

MAIN_REPO="${MAIN_REPO:-SCP073-Kain/diagnostics-app}"
MIRROR="${MIRROR:-SCP073-Kain/diagnostics-app-releases}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export PATH="$ANDROID_HOME/build-tools/36.0.0:$ANDROID_HOME/platform-tools:$PATH"
JBR="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
if [ -x "$JBR/bin/java" ]; then export JAVA_HOME="$JBR"; export PATH="$JAVA_HOME/bin:$PATH"; fi

fail() { echo "FAIL: $*" >&2; exit 1; }
ok()   { echo "  ok: $*"; }

[ -d "$DIR" ] || fail "$DIR not found"

# --- version ---------------------------------------------------------------
VERSION_LINE="$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}')"
VERSION_NAME="${VERSION_LINE%%+*}"
VERSION_CODE="${VERSION_LINE##*+}"
[ "$VERSION_CODE" != "$VERSION_LINE" ] || fail "pubspec version must be X.Y.Z+N, got '$VERSION_LINE'"
echo "== version $VERSION_NAME ($VERSION_CODE) =="

if [[ "$VERSION_NAME" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
  ok "semantic version"
else
  fail "'$VERSION_NAME' is not a semantic version"
fi
[[ "$VERSION_CODE" =~ ^[0-9]+$ ]] || fail "versionCode must be an integer"

IS_PRERELEASE=0
[[ "$VERSION_NAME" == *-* ]] && IS_PRERELEASE=1

# --- versionCode monotonicity ----------------------------------------------
# The scheme keeps the versionCode growing across BOTH channels, so any new
# build must be above every published one (this is what makes a stable
# rollback release installable over a beta). Published codes are read from
# pubspec.yaml at each release tag.
PUBLISHED_MAX=0
PUBLISHED_SOURCE=""
for REPO in "$MAIN_REPO" "$MIRROR"; do
  TAGS="$(gh release list --repo "$REPO" --limit 100 --json tagName --jq '.[].tagName' 2>/dev/null || true)"
  for TAG in $TAGS; do
    # Ensure the tag exists locally (mirror tags mirror the source history).
    git cat-file -e "$TAG":pubspec.yaml 2>/dev/null || git fetch -q origin "tag $TAG" 2>/dev/null || true
    TAG_CODE="$(git show "$TAG":pubspec.yaml 2>/dev/null | grep -E '^version:' | head -1 | sed -E 's/.*\+([0-9]+).*/\1/' || true)"
    [ -n "$TAG_CODE" ] || continue
    if [ "$TAG_CODE" -gt "$PUBLISHED_MAX" ] 2>/dev/null; then
      PUBLISHED_MAX="$TAG_CODE"
      PUBLISHED_SOURCE="$TAG@$REPO"
    fi
  done
done
if [ "$PUBLISHED_MAX" -eq 0 ]; then
  fail "could not determine the highest published versionCode (no gh access or no tags)"
fi
if [ "$VERSION_CODE" -le "$PUBLISHED_MAX" ]; then
  fail "versionCode $VERSION_CODE must be greater than the highest published $PUBLISHED_MAX ($PUBLISHED_SOURCE) — Android rejects downgrades"
fi
ok "versionCode $VERSION_CODE is above the highest published $PUBLISHED_MAX"

# --- artifacts -------------------------------------------------------------
APK="$DIR/diagnostics-$VERSION_NAME-android-arm64.apk"
MANIFEST="$DIR/latest.json"

[ -f "$APK" ] || fail "missing $APK (name must contain 'android' and 'arm64' — the client matches by name)"
ok "APK name is matchable by assetFor('android-arm64')"

if [ "$IS_PRERELEASE" -eq 0 ]; then
  [ -f "$MANIFEST" ] || fail "a stable release needs latest.json: the installed 1.0.x client updates only through releases/latest/download/latest.json"
  ok "latest.json present (stable release)"
else
  [ -f "$MANIFEST" ] && echo "  note: pre-release also ships latest.json (private beta only — never upload it to public GitHub Releases)"
fi

# --- APK metadata and signature -------------------------------------------
BADGING_ALL="$(aapt2 dump badging "$APK" 2>/dev/null || true)"
BADGING="$(printf '%s\n' "$BADGING_ALL" | grep -m1 '^package:')"
echo "$BADGING" | grep -q "versionName='$VERSION_NAME'" \
  || fail "APK versionName does not match $VERSION_NAME ($BADGING)"
echo "$BADGING" | grep -q "versionCode='$VERSION_CODE'" \
  || fail "APK versionCode does not match $VERSION_CODE ($BADGING)"
ok "APK reports $VERSION_NAME ($VERSION_CODE)"

apksigner verify "$APK" >/dev/null 2>&1 || fail "APK signature is not valid"
CERTS="$(apksigner verify --print-certs "$APK" 2>/dev/null || true)"
CERT="$(printf '%s\n' "$CERTS" | grep -m1 'SHA-256 digest' | awk '{print $NF}')"
ok "APK signed, cert $CERT"

# The installed app must accept the update: same package, same cert, lower code.
if adb get-state >/dev/null 2>&1; then
  PKG="$(printf '%s\n' "$BADGING" | sed -E "s/.*package: name='([^']+)'.*/\1/")"
  INSTALLED_CODE="$(adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionCode | sed -E 's/.*versionCode=([0-9]+).*/\1/' | tr -d '\r')"
  if [ -n "${INSTALLED_CODE:-}" ]; then
    [ "$VERSION_CODE" -gt "$INSTALLED_CODE" ] \
      || fail "versionCode $VERSION_CODE must be greater than the installed $INSTALLED_CODE"
    ok "versionCode $VERSION_CODE > installed $INSTALLED_CODE"
    PATHS="$(adb shell pm path "$PKG" 2>/dev/null || true)"
    P="$(printf '%s\n' "$PATHS" | grep -m1 '^package:' | sed 's/package://' | tr -d '\r')"
    if [ -n "${P:-}" ]; then
      adb pull "$P" /tmp/preflight-installed.apk >/dev/null 2>&1 || true
      if [ -f /tmp/preflight-installed.apk ]; then
        ICERTS="$(apksigner verify --print-certs /tmp/preflight-installed.apk 2>/dev/null || true)"
        INSTALLED_CERT="$(printf '%s\n' "$ICERTS" | grep -m1 'SHA-256 digest' | awk '{print $NF}')"
        [ "$INSTALLED_CERT" = "$CERT" ] \
          || fail "signing key differs from the installed app ($INSTALLED_CERT) — Android will refuse the update"
        ok "signing key matches the installed app"
      fi
    fi
  else
    echo "  note: $PKG is not installed on the device"
  fi
else
  echo "  note: no adb device attached, skipped the installed-app comparison"
fi

# --- latest.json -----------------------------------------------------------
if [ -f "$MANIFEST" ]; then
  python3 - "$MANIFEST" "$VERSION_NAME" "$DIR" <<'PY'
import hashlib, json, os, sys
manifest_path, version, directory = sys.argv[1:4]
data = json.load(open(manifest_path, encoding="utf-8"))
errors = []
if data.get("version") != version:
    errors.append(f"latest.json version {data.get('version')!r} != {version!r}")
platforms = data.get("platforms") or {}
if "android-arm64" not in platforms:
    errors.append("latest.json has no android-arm64 entry")
for key, entry in platforms.items():
    name = os.path.basename(entry.get("url", ""))
    path = os.path.join(directory, name)
    if not os.path.exists(path):
        errors.append(f"{key}: artifact {name} is not in {directory}")
        continue
    digest = hashlib.sha256(open(path, "rb").read()).hexdigest()
    if digest != entry.get("sha256"):
        errors.append(f"{key}: sha256 mismatch for {name}")
    if os.path.getsize(path) != entry.get("size"):
        errors.append(f"{key}: size mismatch for {name}")
if errors:
    print("FAIL: " + "; ".join(errors), file=sys.stderr)
    sys.exit(1)
print(f"  ok: latest.json matches {len(platforms)} artifact(s) and their hashes")
PY
fi

# --- Linux artifacts --------------------------------------------------------
# Linux packages get one latest.json key per format; a missing key means the
# installed Linux client cannot see its artifact. Run on macOS, dpkg-deb is
# absent and the metadata check is skipped with a note.
LINUX_KEYS_NEEDED=""
if ls "$DIR"/*linux*.AppImage >/dev/null 2>&1; then LINUX_KEYS_NEEDED="$LINUX_KEYS_NEEDED linux-x86_64-appimage"; fi
if ls "$DIR"/*.deb >/dev/null 2>&1; then LINUX_KEYS_NEEDED="$LINUX_KEYS_NEEDED linux-x86_64-deb"; fi
if ls "$DIR"/*linux-x86_64*.tar.gz >/dev/null 2>&1; then LINUX_KEYS_NEEDED="$LINUX_KEYS_NEEDED linux-x86_64-tar.gz"; fi
if [ -n "$LINUX_KEYS_NEEDED" ]; then
  if [ -f "$MANIFEST" ]; then
    for KEY in $LINUX_KEYS_NEEDED; do
      if python3 -c "import json,sys; sys.exit(0 if '$KEY' in json.load(open(sys.argv[1]))['platforms'] else 1)" "$MANIFEST"; then
        ok "latest.json has the $KEY key"
      else
        fail "latest.json has no '$KEY' entry although the directory ships that artifact"
      fi
    done
  else
    fail "Linux artifacts present but latest.json is missing (needed keys:$LINUX_KEYS_NEEDED)"
  fi
  for APPIMAGE in "$DIR"/*linux*.AppImage; do
    [ -e "$APPIMAGE" ] || continue
    [ -x "$APPIMAGE" ] || fail "$APPIMAGE has no executable bit (AppImages must be uploaded 0755)"
    ok "AppImage is executable: $(basename "$APPIMAGE")"
  done
  if command -v dpkg-deb >/dev/null 2>&1; then
    for DEB in "$DIR"/*.deb; do
      [ -e "$DEB" ] || continue
      META="$(dpkg-deb -f "$DEB" Package Version Architecture)"
      echo "  $(basename "$DEB"): $META"
      printf '%s\n' "$META" | grep -q "Version: $VERSION_NAME" \
        || fail "$(basename "$DEB") reports a version other than $VERSION_NAME ($META)"
    done
  else
    echo "  note: dpkg-deb not available, skipped .deb metadata check"
  fi
fi

# --- published versionCode -------------------------------------------------
if [ "$CHECK_PUBLISHED" -eq 1 ]; then
  echo "== comparing with the published releases =="
  TAG="$(gh release list --repo "$MIRROR" --limit 20 --json tagName,isPrerelease \
    --jq '[.[] | select(.isPrerelease == false)][0].tagName' 2>/dev/null || true)"
  if [ -n "${TAG:-}" ] && [ "$TAG" != "null" ]; then
    ASSET="$(gh release view "$TAG" --repo "$MIRROR" --json assets \
      --jq '[.assets[] | select(.name | test("android.*arm64.*\\.apk$"))][0].name' 2>/dev/null || true)"
    if [ -z "${ASSET:-}" ] || [ "$ASSET" = "null" ]; then
      # Legacy releases used an asset name without the platform tokens, which
      # the client cannot match; still compare versionCode against them.
      ASSET="$(gh release view "$TAG" --repo "$MIRROR" --json assets \
        --jq '[.assets[] | select(.name | endswith(".apk"))][0].name' 2>/dev/null || true)"
      if [ -n "${ASSET:-}" ] && [ "$ASSET" != "null" ]; then
        echo "  note: $TAG ships '$ASSET' — a name the client cannot match by platform"
      fi
    fi
    if [ -n "${ASSET:-}" ] && [ "$ASSET" != "null" ]; then
      gh release download "$TAG" --repo "$MIRROR" --pattern "$ASSET" \
        --dir /tmp/preflight-published --clobber >/dev/null 2>&1 || true
      PUBLISHED_APK="/tmp/preflight-published/$ASSET"
      if [ -f "$PUBLISHED_APK" ]; then
        PUB_ALL="$(aapt2 dump badging "$PUBLISHED_APK" 2>/dev/null || true)"
        PUBLISHED_CODE="$(printf '%s\n' "$PUB_ALL" | grep -m1 '^package:' \
          | sed -E "s/.*versionCode='([0-9]+)'.*/\1/")"
        if [ -n "${PUBLISHED_CODE:-}" ]; then
          [ "$VERSION_CODE" -gt "$PUBLISHED_CODE" ] \
            || fail "versionCode $VERSION_CODE must be greater than the published $PUBLISHED_CODE ($TAG)"
          ok "versionCode $VERSION_CODE > published $PUBLISHED_CODE ($TAG)"
        fi
      fi
    fi
  fi
fi

echo "== preflight passed: an installed app can update to $VERSION_NAME ($VERSION_CODE) =="
