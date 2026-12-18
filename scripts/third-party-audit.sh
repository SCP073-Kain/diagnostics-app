#!/usr/bin/env bash
#
# Third-party license audit for the pub packages in pubspec.lock: walks the
# pub cache, classifies each LICENSE file and emits a markdown table for
# THIRD_PARTY.md. Unknown classifications are listed explicitly — they need
# a human look, not a silent pass.
#
# Usage: scripts/third-party-audit.sh            # print the table
#        scripts/third-party-audit.sh --check    # exit 1 on unknown/missing
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="$ROOT/pubspec.lock"
CACHE="${PUB_CACHE:-$HOME/.pub-cache}/hosted/pub.dev"
CHECK=0
[[ "${1:-}" == "--check" ]] && CHECK=1

classify() {
  local head
  head=$(head -c 2000 "$1" | tr '[:upper:]' '[:lower:]')
  if grep -q "gnu general public" <<<"$head"; then echo "GPL-3.0"
  elif grep -q "apache license" <<<"$head"; then echo "Apache-2.0"
  elif grep -q "permission is hereby granted, free of charge" <<<"$head"; then echo "MIT"
  elif grep -q "redistribution and use in source and binary" <<<"$head"; then echo "BSD-3-Clause"
  elif grep -q "zlib" <<<"$head"; then echo "Zlib"
  elif grep -q "mozilla public" <<<"$head"; then echo "MPL-2.0"
  else echo "UNKNOWN"
  fi
}

printf '| Пакет | Версия | Лицензия |\n|---|---|---|\n'
unknown=0
seen=" "
while IFS= read -r pkg; do
  [[ "$seen" == *" $pkg "* ]] && continue
  seen="$seen$pkg "
  block=$(awk -v p="$pkg" 'index($0, "  " p ":") == 1 { found=1 } found && /^  [a-z0-9_]+:/ && index($0, "  " p ":") != 1 { exit } found' "$LOCK")
  # dart is the SDK marker package: it lives inside the Flutter SDK.
  [[ "$pkg" == "dart" ]] && continue
  version=$(sed -E -n 's/^    version: "([^"]+)"/\1/p' <<<"$block" | head -1)
  name=$(sed -E -n 's/^      name: ([a-z0-9_]+)/\1/p' <<<"$block" | head -1)
  if grep -q '^    source: sdk$' <<<"$block"; then
    printf '| %s | %s | BSD-3 (Flutter SDK) |\n' "$pkg" "$version"
    continue
  fi
  license_file=""
  for candidate in LICENSE LICENCE COPYING; do
    if [[ -f "$CACHE/$name-$version/$candidate" ]]; then
      license_file="$CACHE/$name-$version/$candidate"
      break
    fi
  done
  if [[ -z "$license_file" ]]; then
    printf '| %s | %s | ⚠ LICENSE не найден |\n' "$pkg" "$version"
    unknown=$((unknown + 1))
  else
    kind=$(classify "$license_file")
    printf '| %s | %s | %s |\n' "$pkg" "$version" "$kind"
    [[ "$kind" == "UNKNOWN" ]] && unknown=$((unknown + 1))
  fi
done < <(grep -o '^  [a-z0-9_]*:' "$LOCK" | tr -d ' :')

if [[ $unknown -gt 0 ]]; then
  echo "# нераспознанных лицензий: $unknown (нужен ручной разбор)" >&2
  if [[ $CHECK -eq 1 ]]; then exit 1; fi
fi
