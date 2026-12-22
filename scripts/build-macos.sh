#!/usr/bin/env bash
#
# Builds and packages the macOS release artifacts.
#
# Usage:
#   scripts/build-macos.sh
#
# Produces, in dist/macos/:
#   diagnostics-<version>-macos-aarch64.dmg   installer image the updater opens
#   SHA256SUMS
#
# The image name must contain `macos` and end in `.dmg`: the client matches
# assets by name (assetFor('macos-aarch64')), and `generate-latest-json.sh`
# derives the platform key from the same rule. No `.app.tar.gz` is built: the
# sandboxed app cannot replace its own bundle, so the updater installs from
# the DMG only.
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
DEFINES=(--dart-define=APP_VERSION="$VERSION_NAME")
# Private beta builds: UPDATE_CHANNEL=beta compiles the beta channel in
# (stable builds leave it unset and follow stable only).
if [ -n "${UPDATE_CHANNEL:-}" ]; then
  DEFINES+=(--dart-define=UPDATE_CHANNEL="$UPDATE_CHANNEL")
fi
flutter build macos --release "${DEFINES[@]}" \
  2>&1 | tee "$LOG_DIR/build-macos.log" | tail -3

APP="$ROOT/build/macos/Build/Products/Release/phone_intake_flutter.app"
[ -d "$APP" ] || { echo "ERROR: $APP not found" >&2; exit 1; }

echo "== Bundling device tools (adb + idevice) =="
if "$ROOT/scripts/collect-device-tools.sh"; then
  TOOLS="$ROOT/build/device-tools/macos"
  if [ -d "$TOOLS/bin" ] && [ -n "$(ls "$TOOLS/bin" 2>/dev/null)" ]; then
    mkdir -p "$APP/Contents/Resources/bin" "$APP/Contents/Resources/licenses"
    # Homebrew tools are mode 0555: a plain cp cannot overwrite the previous
    # build's copies, so the directory starts empty.
    rm -f "$APP/Contents/Resources/bin"/*
    cp "$TOOLS"/bin/* "$APP/Contents/Resources/bin/"
    # Mode 0555 (Homebrew default) blocks removing per-file quarantine
    # attributes after install (xattr needs write access); keep tools 0755.
    chmod 755 "$APP/Contents/Resources/bin"/*
    [ -d "$TOOLS/licenses" ] && cp "$TOOLS"/licenses/* "$APP/Contents/Resources/licenses/" 2>/dev/null || true
    echo "   bundled: $(ls "$APP/Contents/Resources/bin" | tr '\n' ' ')"
    # The tools are added after Flutter signed the bundle, so the seal no
    # longer covers Resources/.
    # Re-sign:
    # --deep also refreshes the nested frameworks — after an incremental
    # build App.framework's own signature no longer matches its contents
    # and `codesign --verify --deep --strict` rejects the bundle. The
    # entitlements apply to the main executable only (verified: the
    # frameworks carry none afterwards). Local builds stay ad hoc — a
    # Developer ID signature is applied by the release pipeline.
    codesign --force --deep --sign - --timestamp=none \
      --entitlements "$ROOT/macos/Runner/Release.entitlements" "$APP" >/dev/null
    codesign --verify --deep --strict "$APP" \
      || { echo "ERROR: bundle signature is invalid after re-signing" >&2; exit 1; }
    echo "   re-signed (ad hoc) after bundling the tools"
  else
    echo "   no tools collected — the app keeps the «tools missing» states"
  fi
else
  echo "   ⚠ collect-device-tools failed — building without bundled tools" >&2
fi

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

DMG="$OUT_DIR/diagnostics-$VERSION_NAME-macos-aarch64.dmg"

echo "== Packaging DMG =="
rm -f "$DMG"
# GitHub macOS runners sometimes answer "Resource busy" to a first
# hdiutil create (a lingering detach from a previous job); retry a few
# times before giving up.
DMG_OK=0
for attempt in 1 2 3 4; do
  if hdiutil create -volname "Diagnostics" -srcfolder "$APP" -ov -format UDZO "$DMG" >/dev/null; then
    DMG_OK=1
    break
  fi
  echo "   hdiutil create failed (attempt $attempt), retrying in 10s…" >&2
  hdiutil detach "Diagnostics" -force >/dev/null 2>&1 || true
  sleep 10
done
[ "$DMG_OK" -eq 1 ] || { echo "ERROR: could not create $DMG" >&2; exit 1; }
echo "  -> $DMG"

echo "== Checksums =="
: > "$OUT_DIR/SHA256SUMS"
( cd "$OUT_DIR" && shasum -a 256 "$(basename "$DMG")" >> SHA256SUMS )
cat "$OUT_DIR/SHA256SUMS"

echo "== Done. Artifacts in $OUT_DIR =="
