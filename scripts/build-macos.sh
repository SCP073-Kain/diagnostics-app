#!/usr/bin/env bash
#
# Builds and packages the macOS release artifacts.
#
# Usage:
#   scripts/build-macos.sh
#
# Produces, in dist/macos/:
#   diagnostics-<version>-macos.dmg           installer image
#   diagnostics-<version>-macos.app.tar.gz    archive the updater installs from
#   SHA256SUMS
#
# The archive name must contain `macos` and end in `.app.tar.gz`: the client
# matches assets by name (assetFor('macos-aarch64')), and `generate-latest-json.sh`
# derives the platform key from the same rule.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT_DIR="$ROOT/dist/macos"
LOG_DIR="$ROOT/logs"
mkdir -p "$OUT_DIR" "$LOG_DIR"

VERSION_LINE="$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}')"
VERSION_NAME="${VERSION_LINE%%+*}"
VERSION_CODE="${VERSION_LINE##*+}"
if [ "$VERSION_CODE" = "$VERSION_LINE" ]; then VERSION_CODE=1; fi
echo "== Version $VERSION_NAME ($VERSION_CODE) =="

echo "== Building macOS release =="
flutter build macos --release \
  --dart-define=APP_VERSION="$VERSION_NAME" \
  2>&1 | tee "$LOG_DIR/build-macos.log" | tail -3

APP="$ROOT/build/macos/Build/Products/Release/phone_intake_flutter.app"
[ -d "$APP" ] || { echo "ERROR: $APP not found" >&2; exit 1; }

echo "== Checking the bundle =="
BIN="$APP/Contents/MacOS/phone_intake_flutter"
ARCHS="$(lipo -archs "$BIN" 2>/dev/null || true)"
echo "   architectures: ${ARCHS:-unknown}"
case "$ARCHS" in
  *arm64*) ;;
  *) echo "ERROR: the bundle is not arm64 ($ARCHS)" >&2; exit 1 ;;
esac
codesign --verify --deep --strict "$APP" >/dev/null 2>&1 \
  && echo "   codesign: OK" \
  || echo "   codesign: ad-hoc or unsigned (expected for a local build)"
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist" 2>/dev/null \
  | sed 's/^/   CFBundleShortVersionString: /'

DMG="$OUT_DIR/diagnostics-$VERSION_NAME-macos.dmg"
TARBALL="$OUT_DIR/diagnostics-$VERSION_NAME-macos.app.tar.gz"

echo "== Packaging DMG =="
rm -f "$DMG"
hdiutil create -volname "Diagnostics" -srcfolder "$APP" -ov -format UDZO "$DMG" >/dev/null
echo "  -> $DMG"

echo "== Packaging updater archive =="
rm -f "$TARBALL"
tar -czf "$TARBALL" -C "$(dirname "$APP")" "$(basename "$APP")"
echo "  -> $TARBALL"

echo "== Checksums =="
: > "$OUT_DIR/SHA256SUMS"
( cd "$OUT_DIR" && shasum -a 256 "$(basename "$DMG")" "$(basename "$TARBALL")" >> SHA256SUMS )
cat "$OUT_DIR/SHA256SUMS"

echo "== Done. Artifacts in $OUT_DIR =="
