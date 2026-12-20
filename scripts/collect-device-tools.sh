#!/usr/bin/env bash
#
# Collects the external device tools for bundling (THIRD_PARTY.md, user
# decision 2026-12-18 «встраивать»): adb (Android platform-tools) and the
# libimobiledevice tools (ideviceinfo/idevicediagnostics/idevice_id/
# irecovery) plus their dylibs and license files.
#
# Usage:
#   scripts/collect-device-tools.sh                 # collect for this OS
#   scripts/collect-device-tools.sh --check         # verify checksums only
#
# Output: build/device-tools/<os>/{bin,licenses} + SHA256SUMS in that dir.
# Integrity: every copied binary is hashed into SHA256SUMS (the app's
# bundle resolution picks Contents/Resources/bin on macOS, <exe>/bin on
# Windows/Linux). Sources:
#   adb      — ANDROID_HOME / standard SDK path; falls back to the
#              official platform-tools zip (dl.google.com) when neither
#              exists; a repo-side device-tools.sha256 entry (if present)
#              must match the download.
#   idevice  — macOS: Homebrew-installed libimobiledevice/libirecovery
#              (`brew install libimobiledevice libirecovery` is a manual,
#              user-approved step per AGENTS.md).
#              Linux: distro packages libimobiledevice-utils /
#              libirecovery-utils (paths under /usr/bin), binaries plus the
#              non-glibc libraries they link (collected via ldd) and the
#              packages' copyright files as licenses.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/build/device-tools"
OS_NAME="$(uname -s | tr '[:upper:]' '[:lower:]')"
case "$OS_NAME" in darwin) OS_NAME=macos;; esac
BIN_DIR="$OUT/$OS_NAME/bin"
LIC_DIR="$OUT/$OS_NAME/licenses"
SUMS="$OUT/$OS_NAME/SHA256SUMS"
mkdir -p "$BIN_DIR" "$LIC_DIR"

CHECK_ONLY=0
[[ "${1:-}" == "--check" ]] && CHECK_ONLY=1

copy_binary() { # copy_binary <src> — binary + its dylibs + license
  local src="$1" name lib dep dir
  name="$(basename "$src")"
  # Homebrew ships tools mode 0555: drop the previous copy first.
  rm -f "$BIN_DIR/$name"
  cp "$src" "$BIN_DIR/$name"
  ( cd "$BIN_DIR" && shasum -a 256 "$name" >> "$SUMS" )
  # Non-system dylibs the binary links (otool -L): copy next to it.
  while IFS= read -r dep; do
    case "$dep" in
      /usr/lib/*|/System/*) continue ;;
      *) ;;
    esac
    if [[ -f "$dep" && ! -f "$BIN_DIR/$(basename "$dep")" ]]; then
      cp "$dep" "$BIN_DIR/"
      ( cd "$BIN_DIR" && shasum -a 256 "$(basename "$dep")" >> "$SUMS" )
    fi
  done < <(otool -L "$src" 2>/dev/null | awk '$2 ~ /^\(compatibility/ {print $1}')
  echo "   + $name"
}

collect_adb() {
  local adb=""
  for candidate in \
    "${ANDROID_HOME:-}/platform-tools/adb" \
    "$HOME/Library/Android/sdk/platform-tools/adb" \
    "$HOME/Library/Android/sdk/platform-tools/adb.exe"; do
    [[ -f "$candidate" ]] && { adb="$candidate"; break; }
  done
  if [[ -z "$adb" ]]; then
    local zip="build/device-tools/platform-tools-latest-${OS_NAME}.zip"
    local url="https://dl.google.com/android/repository/platform-tools-latest-${OS_NAME}.zip"
    echo "   adb not found locally; downloading platform-tools…"
    mkdir -p "$(dirname "$zip")"
    curl -fsSL -o "$zip" "$url"
    # Integrity: verify against the repo-side checksum when provided.
    local expected
    expected=$(grep "platform-tools-latest-${OS_NAME}.zip" \
      "$ROOT/device-tools.sha256" 2>/dev/null | awk '{print $1}' || true)
    local actual
    actual=$(shasum -a 256 "$zip" | awk '{print $1}')
    if [[ -n "$expected" && "$expected" != "$actual" ]]; then
      echo "ERROR: platform-tools checksum mismatch ($actual != $expected)" >&2
      exit 1
    fi
    [[ -z "$expected" ]] && \
      echo "   ⚠ add $actual to device-tools.sha256 for pinned verification"
    unzip -o -j "$zip" "platform-tools/adb*" -d "$BIN_DIR" >/dev/null
    ( cd "$BIN_DIR" && shasum -a 256 adb* >> "$SUMS" )
    echo "   + adb (downloaded)"
    return
  fi
  copy_binary "$adb"
  # The SDK ships no license text for platform-tools: the canonical
  # Apache-2.0 text is kept in the repository for the bundle.
  cp "$ROOT/packaging/licenses/Apache-2.0.txt" "$LIC_DIR/adb-LICENSE-Apache-2.0.txt"
}

collect_idevice() {
  if [ "$OS_NAME" = "linux" ]; then
    collect_idevice_linux
    return
  fi
  local prefix tools=()
  for formula in libimobiledevice libirecovery; do
    prefix="$(brew --prefix "$formula" 2>/dev/null || true)"
    [[ -z "$prefix" || ! -d "$prefix/bin" ]] && continue
    while IFS= read -r src; do
      copy_binary "$src"
    done < <(find "$prefix/bin" -type f -maxdepth 1 2>/dev/null)
  done
  # License files from the formulae.
  for formula in libimobiledevice libirecovery libusbmuxd libplist; do
    prefix="$(brew --prefix "$formula" 2>/dev/null || true)"
    [[ -z "$prefix" || ! -d "$prefix" ]] && continue
    find -L "$prefix" -maxdepth 3 \( -iname "LICENSE*" -o -iname "COPYING*" \) 2>/dev/null |
      while IFS= read -r f; do
        cp "$f" "$LIC_DIR/${formula}-$(basename "$f")"
      done
  done
}

# Linux: copy a binary plus every linked library that is not a base system
# library (glibc/libgcc) — the shipped bundle must be self-contained when the
# target machine lacks the -dev stack. NOT VERIFIED locally: the exact ldd
# output and package paths are validated by the CI linux job.
copy_binary_linux() { # copy_binary_linux <src>
  local src="$1" name lib dep
  name="$(basename "$src")"
  cp "$src" "$BIN_DIR/$name"
  ( cd "$BIN_DIR" && shasum -a 256 "$name" >> "$SUMS" )
  while IFS= read -r dep; do
    case "$dep" in
      linux-vdso*) continue ;;
      /lib/x86_64-linux-gnu/libc.so*|/lib/x86_64-linux-gnu/libpthread.so*|\
/lib/x86_64-linux-gnu/libdl.so*|/lib/x86_64-linux-gnu/libm.so*|\
/lib/x86_64-linux-gnu/librt.so*|/lib/x86_64-linux-gnu/libgcc_s.so*|\
/lib64/ld-linux-x86-64.so*) continue ;;
      *) ;;
    esac
    if [[ -f "$dep" && ! -f "$BIN_DIR/$(basename "$dep")" ]]; then
      cp "$dep" "$BIN_DIR/"
      ( cd "$BIN_DIR" && shasum -a 256 "$(basename "$dep")" >> "$SUMS" )
    fi
  done < <(ldd "$src" 2>/dev/null | awk '$2=="=>"{print $3} $1~/^\//{print $1}')
  echo "   + $name"
}

collect_idevice_linux() {
  local tool
  for tool in ideviceinfo idevice_id idevicediagnostics irecovery; do
    if [ -x "/usr/bin/$tool" ]; then
      copy_binary_linux "/usr/bin/$tool"
    else
      echo "   ⚠ /usr/bin/$tool not found — install libimobiledevice-utils / libirecovery-utils" >&2
    fi
  done
  # License files from the distro packages.
  local pkg
  for pkg in libimobiledevice-utils libimobiledevice libirecovery-utils \
             libusbmuxd-tools libusbmuxd-2.0-6 libplist3 libplist-2.0-4; do
    if [ -f "/usr/share/doc/$pkg/copyright" ]; then
      cp "/usr/share/doc/$pkg/copyright" "$LIC_DIR/$pkg-copyright"
    fi
  done
}

# Homebrew links every tool and library by an absolute Cellar path
# (/opt/homebrew/Cellar/... or /opt/homebrew/opt/...). Inside the app sandbox
# those paths are unreadable (the real app logged `deny file-read-data
# /opt/homebrew/Cellar/libirecovery/.../libirecovery-1.0.5.dylib`), so every
# non-system dependency and every library ID is repointed at the copy that
# sits in this directory.
relink_cellar_paths() {
  local file dep
  for file in "$BIN_DIR"/*; do
    file "$(readlink -f "$file")" | grep -q Mach-O || continue
    while IFS= read -r dep; do
      case "$dep" in
        /usr/lib/*|/System/*|@executable_path/*) continue ;;
        *) ;;
      esac
      install_name_tool -change "$dep" "@executable_path/$(basename "$dep")" "$file" 2>/dev/null || true
    done < <(otool -L "$file" 2>/dev/null | awk '$2 ~ /^\(compatibility/ {print $1}')
    case "$(basename "$file")" in
      *.dylib) install_name_tool -id "@executable_path/$(basename "$file")" "$file" 2>/dev/null || true ;;
    esac
  done

}

if [[ $CHECK_ONLY -eq 0 ]]; then
  : > "$SUMS"
  echo "== Collecting device tools for $OS_NAME =="
  collect_adb
  collect_idevice
if [ "$OS_NAME" = "macos" ]; then
  relink_cellar_paths
  # install_name_tool invalidates the Homebrew signatures of the tools it
  # touched; Apple Silicon refuses to exec unsigned code, so every bundled
  # Mach-O is re-signed ad hoc (the app bundle re-sign covers the seal).
  for file in "$BIN_DIR"/*; do
    file "$(readlink -f "$file")" | grep -q Mach-O || continue
    codesign --force --sign - --timestamp=none "$file" 2>/dev/null || true
  done
  # The hashes must describe the files as shipped, i.e. after relinking
  # and re-signing: regenerate the list from the final contents.
  : > "$SUMS"
fi
  ( cd "$BIN_DIR" && shasum -a 256 * > "$SUMS" )
  echo "== Tools in $BIN_DIR =="
  ls "$BIN_DIR" 2>/dev/null || echo "   (none — the app keeps the honest «tools missing» states)"
else
  echo "== Verifying $SUMS =="
  ( cd "$BIN_DIR" && shasum -a 256 -c "$SUMS" )
fi
