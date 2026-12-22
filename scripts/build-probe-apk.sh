#!/usr/bin/env bash
# Сборка минимального Android-зонда батареи (probe/android-battery-probe)
# и укладка артефактов в assets/probe/.
#
# Использование: sh scripts/build-probe-apk.sh [version] [versionCode]
# Аргументы необязательны и влияют только на manifest.json; версии самого APK
# задаются в probe/android-battery-probe/probe/build.gradle.kts (bump — там же).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROBE_ROOT="$REPO_ROOT/probe/android-battery-probe"

if [ -d "$HOME/Library/Android/sdk" ]; then
    export ANDROID_HOME="$HOME/Library/Android/sdk"
fi
if [ -d "/Applications/Android Studio.app/Contents/jbr/Contents/Home" ]; then
    export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
fi

mkdir -p "$REPO_ROOT/logs"
"$REPO_ROOT/android/gradlew" -p "$PROBE_ROOT" assembleDebug

mkdir -p "$REPO_ROOT/assets/probe"
cp "$PROBE_ROOT/probe/build/outputs/apk/debug/probe-debug.apk" \
    "$REPO_ROOT/assets/probe/battery-probe.apk"

shasum -a 256 "$REPO_ROOT/assets/probe/battery-probe.apk"

VERSION="${1:-1.0.0}"
VERSION_CODE="${2:-1}"
printf '{"version":"%s","versionCode":%s}\n' "$VERSION" "$VERSION_CODE" \
    > "$REPO_ROOT/assets/probe/manifest.json"
