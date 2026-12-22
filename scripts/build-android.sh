#!/usr/bin/env bash
#
# Builds debug and release APKs for the diagnostics app on macOS.
#
# Usage:
#   scripts/build-android.sh            # debug + release
#   scripts/build-android.sh debug      # debug only
#   scripts/build-android.sh release    # release only
#
# Release signing comes from android/keystore.properties (git-ignored) or from
# ANDROID_KEYSTORE_* environment variables. Without them the release build is
# signed with the debug key and cannot update an installed release build.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

TARGET="${1:-all}"
OUT_DIR="$ROOT/dist/android"
LOG_DIR="$ROOT/logs"
mkdir -p "$OUT_DIR" "$LOG_DIR"

# --- Toolchain -------------------------------------------------------------
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
JBR="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
if [ -x "$JBR/bin/java" ]; then
  export JAVA_HOME="$JBR"
fi
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/36.0.0:$PATH"

echo "== Toolchain =="
echo "ANDROID_HOME=$ANDROID_HOME"
echo "JAVA_HOME=${JAVA_HOME:-<system>}"
java -version 2>&1 | head -1

# --- Version ---------------------------------------------------------------
# pubspec.yaml is the single source of truth: `version: X.Y.Z+BUILD`.
VERSION_LINE="$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}')"
VERSION_NAME="${VERSION_LINE%%+*}"
VERSION_CODE="${VERSION_LINE##*+}"
if [ "$VERSION_CODE" = "$VERSION_LINE" ]; then VERSION_CODE=1; fi
echo "== Version $VERSION_NAME ($VERSION_CODE) =="

build() {
  local mode="$1"
  echo "== Building $mode APK =="
  # Only pass the manifest URL when it is set: an empty --dart-define would
  # override the compiled-in default with an empty string.
  local defines=(--dart-define=APP_VERSION="$VERSION_NAME")
  # Private beta builds: UPDATE_CHANNEL=beta compiles the beta channel in
  # (stable builds leave it unset and follow stable only).
  if [ -n "${UPDATE_CHANNEL:-}" ]; then
    defines+=(--dart-define=UPDATE_CHANNEL="$UPDATE_CHANNEL")
  fi
  if [ -n "${UPDATE_MANIFEST_URL:-}" ]; then
    defines+=(--dart-define=UPDATE_MANIFEST_URL="$UPDATE_MANIFEST_URL")
  fi
  flutter build apk "--$mode" "${defines[@]}" \
    2>&1 | tee "$LOG_DIR/build-$mode.log" | tail -3

  local src="$ROOT/build/app/outputs/flutter-apk/app-$mode.apk"
  if [ ! -f "$src" ]; then
    echo "ERROR: APK not found at $src" >&2
    exit 1
  fi
  # The updater matches assets by file name: `assetFor('android-arm64')`
  # requires the name to contain both tokens and to end in `.apk`. Keep the
  # platform in the name or the client will not find the build.
  if [ "$mode" = "release" ]; then
    local dst="$OUT_DIR/diagnostics-$VERSION_NAME-android-arm64.apk"
  else
    local dst="$OUT_DIR/diagnostics-$VERSION_NAME-android-arm64-debug.apk"
  fi
  cp "$src" "$dst"
  echo "  -> $dst"
}

verify() {
  local apk="$1"
  echo "-- $apk"
  echo -n "   versionName/versionCode: "
  aapt2 dump badging "$apk" 2>/dev/null | grep -E "^package:" | \
    sed -E "s/.*versionCode='([0-9]+)'.*versionName='([^']+)'.*/\2 (\1)/" || echo "?"
  echo -n "   signature: "
  if apksigner verify --verbose "$apk" >/dev/null 2>&1; then
    echo "OK (v1/v2 verified)"
  else
    echo "FAILED"
    apksigner verify --verbose "$apk" || true
  fi
  echo -n "   sha256: "
  shasum -a 256 "$apk" | awk '{print $1}'
}

case "$TARGET" in
  debug|release) build "$TARGET" ;;
  all)
    build debug
    build release
    ;;
  *)
    echo "Unknown target: $TARGET (expected debug|release|all)" >&2
    exit 2
    ;;
esac

echo "== Verifying artifacts =="
: > "$OUT_DIR/SHA256SUMS"
for apk in "$OUT_DIR"/diagnostics-"$VERSION_NAME"-*.apk; do
  [ -f "$apk" ] || continue
  verify "$apk"
  ( cd "$OUT_DIR" && shasum -a 256 "$(basename "$apk")" >> SHA256SUMS )
done
echo "  checksums: $OUT_DIR/SHA256SUMS"
cat "$OUT_DIR/SHA256SUMS"

echo "== Done. Artifacts in $OUT_DIR =="
