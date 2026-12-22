#!/usr/bin/env bash
#
# Builds and packages the Linux release artifacts (run on Linux only; the CI
# linux job and the linux-smoke job rely on it).
#
# Usage:
#   scripts/build-linux.sh
#
# Produces, in dist/linux/:
#   diagnostics-<version>-linux-x86_64.tar.gz      raw bundle, as in the old CI
#   diagnostics-<version>-linux-x86_64.AppImage    linuxdeploy-packaged image
#   diagnostics-<version>-linux-x86_64.deb         dpkg-deb package
#   SHA256SUMS                                     checksums of all three
#   device-tools-SHA256SUMS                        hashes of bundled tools
#
# AppDir layout (important for the device section):
#   AppDir/usr/bin/phone_intake_flutter   — the executable
#   AppDir/usr/bin/bin/adb, idevice…      — device tools
#   AppDir/usr/bin/lib, AppDir/usr/bin/data
#   lib/services/device/binary_lookup.dart resolves <exeDir>/bin/<name>, so
#   the tools must sit in a `bin/` directory next to the executable.
# NOTE, NOT VERIFIED (only a Linux CI run can prove it): linuxdeploy may move
# ELF libraries it deploys from usr/bin into usr/lib and rewrite rpaths; the
# Flutter bundle keeps its own lib/*.so next to the executable, so this must
# be re-checked in CI if the packaged AppImage fails to start.
#
# Minimum runtime: built on ubuntu-22.04 → glibc >= 2.35 is required on the
# target machine (documented in docs/RELEASING.md section 5).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ "$(uname -s | tr '[:upper:]' '[:lower:]')" != "linux" ]; then
  echo "ERROR: scripts/build-linux.sh must run on Linux (got $(uname -s)); use build-macos.sh on macOS" >&2
  exit 2
fi

OUT_DIR="$ROOT/dist/linux"
LOG_DIR="$ROOT/logs"
BUILD_DIR="$ROOT/build/linux/x64/release/bundle"
APPDIR="$ROOT/build/linux-appimage/AppDir"
DEB_STAGE="$ROOT/build/linux-deb/diagnostics-app"
mkdir -p "$OUT_DIR" "$LOG_DIR"

VERSION_LINE="$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}')"
VERSION_NAME="${VERSION_LINE%%+*}"
echo "== Version $VERSION_NAME =="

echo "== Building Linux release =="
DEFINES=(--dart-define=APP_VERSION="$VERSION_NAME")
# Private beta builds: UPDATE_CHANNEL=beta compiles the beta channel in
# (stable builds leave it unset and follow stable only).
if [ -n "${UPDATE_CHANNEL:-}" ]; then
  DEFINES+=(--dart-define=UPDATE_CHANNEL="$UPDATE_CHANNEL")
fi
flutter build linux --release "${DEFINES[@]}" \
  2>&1 | tee "$LOG_DIR/build-linux.log" | tail -3
[ -x "$BUILD_DIR/phone_intake_flutter" ] || { echo "ERROR: $BUILD_DIR/phone_intake_flutter not found" >&2; exit 1; }

echo "== Bundling device tools (adb + idevice) =="
if "$ROOT/scripts/collect-device-tools.sh"; then
  TOOLS="$ROOT/build/device-tools/linux"
  if [ -d "$TOOLS/bin" ] && [ -n "$(ls "$TOOLS/bin" 2>/dev/null)" ]; then
    # binary_lookup.dart looks for <exeDir>/bin/<name> on Linux, so the tools
    # go to bundle/bin next to the executable.
    mkdir -p "$BUILD_DIR/bin" "$BUILD_DIR/licenses"
    cp "$TOOLS"/bin/* "$BUILD_DIR/bin/"
    [ -d "$TOOLS/licenses" ] && cp "$TOOLS"/licenses/* "$BUILD_DIR/licenses/" 2>/dev/null || true
    echo "   bundled: $(ls "$BUILD_DIR/bin" | tr '\n' ' ')"
  else
    echo "   no tools collected — the app keeps the «tools missing» states"
  fi
else
  echo "   ⚠ collect-device-tools failed — building without bundled tools" >&2
fi

echo "== Packaging tar.gz =="
TARGZ="$OUT_DIR/diagnostics-$VERSION_NAME-linux-x86_64.tar.gz"
rm -f "$TARGZ"
tar -czf "$TARGZ" -C "$BUILD_DIR/.." bundle
echo "  -> $TARGZ"

echo "== Packaging AppImage (linuxdeploy) =="
LINUXDEPLOY_VERSION="1-alpha-20251107-1"
LINUXDEPLOY_URL="https://github.com/linuxdeploy/linuxdeploy/releases/download/$LINUXDEPLOY_VERSION/linuxdeploy-x86_64.AppImage"
# Hash of linuxdeploy-x86_64.AppImage from the release page
# (tag 1-alpha-20251107-1), computed locally with `shasum -a 256` on the
# downloaded file; verify it again when bumping LINUXDEPLOY_VERSION.
LINUXDEPLOY_SHA256="c20cd71e3a4e3b80c3483cef793cda3f4e990aca14014d23c544ca3ce1270b4d"
LINUXDEPLOY="$ROOT/build/tmp/linuxdeploy-x86_64.AppImage"
mkdir -p "$(dirname "$LINUXDEPLOY")"
if [ ! -f "$LINUXDEPLOY" ]; then
  echo "   downloading linuxdeploy $LINUXDEPLOY_VERSION…"
  curl -fsSL -o "$LINUXDEPLOY" "$LINUXDEPLOY_URL"
fi
echo "$LINUXDEPLOY_SHA256  $LINUXDEPLOY" | ( cd "$ROOT/build/tmp" && shasum -a 256 -c - )

# Fresh AppDir: the whole Flutter bundle lives in usr/bin so that the
# executable and its lib/, data/ and bin/ (device tools) stay together —
# exactly the <exeDir>/bin/<name> layout binary_lookup.dart resolves.
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps"
cp -R "$BUILD_DIR/." "$APPDIR/usr/bin/"
cp "$ROOT/packaging/linux/diagnostics-app.desktop" \
  "$APPDIR/usr/share/applications/diagnostics-app.desktop"
cp "$ROOT/packaging/linux/icon/diagnostics-app.png" \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps/diagnostics-app.png"
cp "$ROOT/packaging/linux/AppRun" "$APPDIR/AppRun"
chmod 755 "$APPDIR/AppRun"
chmod +x "$LINUXDEPLOY"
# linuxdeploy resolves the desktop entry's Exec= against AppDir/usr/bin and
# AppRun starts that name, so the launcher is a tiny wrapper next to the
# Flutter binary. Platform.resolvedExecutable stays the real binary (exec),
# hence <exeDir>/bin/<name> keeps resolving for the device tools.
cat > "$APPDIR/usr/bin/diagnostics-app" <<'WRAP'
#!/bin/sh
DIR="$(cd "$(dirname "$0")" && pwd)"
export LD_LIBRARY_PATH="$DIR/bin${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "$DIR/phone_intake_flutter" "$@"
WRAP
chmod +x "$APPDIR/usr/bin/diagnostics-app"
# APPIMAGE_EXTRACT_AND_RUN: no FUSE required (CI runners have /dev/fuse
# disabled; the same flag documents that end users may need
# --appimage-extract-and-run on systems without FUSE).
( cd "$ROOT/build/linux-appimage" && \
  APPIMAGE_EXTRACT_AND_RUN=1 NO_STRIP=1 "$LINUXDEPLOY" \
    --appdir "$APPDIR" \
    --desktop-file "$APPDIR/usr/share/applications/diagnostics-app.desktop" \
    --icon-file "$APPDIR/usr/share/icons/hicolor/256x256/apps/diagnostics-app.png" \
    --output appimage ) | tee "$LOG_DIR/build-linux-appimage.log" | tail -5
# linuxdeploy names the output after the AppDir/desktop entry; take whatever
# single .AppImage it produced (the pinned linuxdeploy itself lives in
# build/tmp, not in this directory).
APPIMAGE_SRC="$ROOT/build/linux-appimage"/*.AppImage
APPIMAGE="$OUT_DIR/diagnostics-$VERSION_NAME-linux-x86_64.AppImage"
rm -f "$APPIMAGE"
# shellcheck disable=SC2086  # the glob is intentional
mv $APPIMAGE_SRC "$APPIMAGE"
echo "  -> $APPIMAGE"

echo "== Packaging .deb (dpkg-deb) =="
rm -rf "$DEB_STAGE"
mkdir -p "$DEB_STAGE/DEBIAN" \
   "$DEB_STAGE/opt/diagnostics-app" \
mkdir -p "$DEB_STAGE/opt/diagnostics-app" \
  "$DEB_STAGE/usr/bin" \
  "$DEB_STAGE/usr/share/applications" \
  "$DEB_STAGE/usr/share/icons/hicolor/256x256/apps" \
  "$DEB_STAGE/usr/lib/udev/rules.d"
cp -R "$BUILD_DIR/." "$DEB_STAGE/opt/diagnostics-app/"
# The wrapper exposes the bundled tool libraries (collected via ldd into
# bin/) to the idevice binaries the device section spawns; the Flutter
# binary itself stays the resolved executable.
cat > "$DEB_STAGE/usr/bin/diagnostics-app" <<'WRAP'
#!/bin/sh
export LD_LIBRARY_PATH="/opt/diagnostics-app/bin${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec /opt/diagnostics-app/phone_intake_flutter "$@"
WRAP
chmod 755 "$DEB_STAGE/usr/bin/diagnostics-app"
cp "$ROOT/packaging/linux/diagnostics-app.desktop" \
  "$DEB_STAGE/usr/share/applications/diagnostics-app.desktop"
cp "$ROOT/packaging/linux/icon/diagnostics-app.png" \
  "$DEB_STAGE/usr/share/icons/hicolor/256x256/apps/diagnostics-app.png"
cp "$ROOT/packaging/linux/udev/51-diagnostics-app.rules" \
  "$DEB_STAGE/usr/lib/udev/rules.d/51-diagnostics-app.rules"
cp "$ROOT/packaging/linux/deb/DEBIAN/control" \
  "$ROOT/packaging/linux/deb/DEBIAN/postinst" \
  "$ROOT/packaging/linux/deb/DEBIAN/postrm" \
  "$DEB_STAGE/DEBIAN/"
sed -i "s/__VERSION__/$VERSION_NAME/" "$DEB_STAGE/DEBIAN/control"
chmod 755 "$DEB_STAGE/DEBIAN/postinst" "$DEB_STAGE/DEBIAN/postrm"
DEB="$OUT_DIR/diagnostics-$VERSION_NAME-linux-x86_64.deb"
rm -f "$DEB"
dpkg-deb --root-owner-group --build "$DEB_STAGE" "$DEB"
echo "  -> $DEB"

echo "== Checksums =="
( cd "$OUT_DIR" && shasum -a 256 \
  "diagnostics-$VERSION_NAME-linux-x86_64.tar.gz" \
  "diagnostics-$VERSION_NAME-linux-x86_64.AppImage" \
  "diagnostics-$VERSION_NAME-linux-x86_64.deb" > SHA256SUMS )
if [ -f "$ROOT/build/device-tools/linux/SHA256SUMS" ]; then
  cp "$ROOT/build/device-tools/linux/SHA256SUMS" "$OUT_DIR/device-tools-SHA256SUMS"
fi
cat "$OUT_DIR/SHA256SUMS"

echo "== Done. Artifacts in $OUT_DIR =="
ls -la "$OUT_DIR"
