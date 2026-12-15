#!/usr/bin/env bash
#
# Visual regression run: screenshots in every glass mode x theme plus the
# contrast table, collected into docs/regression/current/REPORT.md.
#
# Usage:
#   scripts/visual-regression.sh               # screenshots + contrast + report
#   scripts/visual-regression.sh --contrast    # contrast table and report only
#   scripts/visual-regression.sh --defects     # also run glass_defects_test.dart
#                                              # (sidebar, bar, dialogs per mode)
#   scripts/visual-regression.sh --device macos
#
# Produces, in docs/regression/current/:
#   mode-<mode>-<theme>-narrow.png    4 glass modes x 2 themes, intake 390x844
#   01..13-*.png, 10-glass-settings   the rest of integration_test/screenshots_test.dart
#   REPORT.md                         run summary, screenshot matrix, contrast table
#
# Exit code is non-zero when a required screenshot is missing or an enforced
# contrast pair is below its threshold; the report is written either way.
# Logs: logs/visual-regression*.log (git-ignored).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DEVICE="macos"
RUN_SHOTS=1
RUN_DEFECTS=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --contrast) RUN_SHOTS=0 ;;
    --defects) RUN_DEFECTS=1 ;;
    --device) DEVICE="${2:?--device needs a value}"; shift ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown argument: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

CURRENT="$ROOT/docs/regression/current"
BUILD="$ROOT/build/regression"
LOG_DIR="$ROOT/logs"
mkdir -p "$CURRENT" "$BUILD" "$LOG_DIR"

# The macOS runner is sandboxed: Directory.systemTemp is the app container.
MACOS_CONTAINER_TMP="$HOME/Library/Containers/com.example.phoneIntakeFlutter/Data/tmp"
MODES=(full simplified frosted off)
THEMES=(light dark)
REQUIRED=()
for mode in "${MODES[@]}"; do
  for theme in "${THEMES[@]}"; do REQUIRED+=("mode-$mode-$theme-narrow.png"); done
done

FAILED=0

# ── 1. Contrast table ───────────────────────────────────────────────────────
echo "== contrast: flutter test test/glass_contrast_report_test.dart"
if ! flutter test test/glass_contrast_report_test.dart \
    >"$LOG_DIR/visual-regression-contrast.log" 2>&1; then
  echo "   contrast test FAILED, see $LOG_DIR/visual-regression-contrast.log"
  FAILED=1
fi
CONTRAST="$BUILD/contrast.md"
[[ -f "$CONTRAST" ]] || { echo "contrast table was not generated" >&2; exit 1; }
CONTRAST_FAILED=$(sed -nE 's/.*обязательных ниже порога: \*\*([0-9]+)\*\*.*/\1/p' "$CONTRAST" | head -1)
CONTRAST_FAILED=${CONTRAST_FAILED:-?}

# ── 2. Screenshots ──────────────────────────────────────────────────────────
MARKER="$BUILD/.started"
touch "$MARKER"
SHOTS_DIR=""
DEFECTS_DIR=""
COPIED=0
STALE=()

find_shots_dir() {
  # The test prints "SCREENSHOT DIR <path>"; fall back to the sandbox path.
  local printed
  printed=$(sed -nE 's/^.*SCREENSHOT DIR (.*)$/\1/p' "$1" | tail -1)
  if [[ -n "$printed" && -d "$printed" ]]; then echo "$printed"; return 0; fi
  if [[ -d "$2" ]]; then echo "$2"; fi
  return 0
}

mode_label() { # display name of a glass mode (portable: no associative arrays)
  case "$1" in
    full) echo "Полное" ;;
    simplified) echo "Упрощённое" ;;
    frosted) echo "Матовое" ;;
    off) echo "Выключено" ;;
    *) echo "$1" ;;
  esac
}

if [[ $RUN_SHOTS -eq 1 ]]; then
  echo "== screenshots: flutter drive -d $DEVICE (this builds the app, several minutes)"
  DRIVE_LOG="$LOG_DIR/visual-regression-drive.log"
  if ! flutter drive -d "$DEVICE" --driver=test_driver/perf_driver.dart \
      --target=integration_test/screenshots_test.dart >"$DRIVE_LOG" 2>&1; then
    echo "   flutter drive FAILED, see $DRIVE_LOG"
    tail -20 "$DRIVE_LOG"
    exit 1
  fi
  SHOTS_DIR=$(find_shots_dir "$DRIVE_LOG" "$MACOS_CONTAINER_TMP/intake-screenshots")
  if [[ -z "$SHOTS_DIR" ]]; then
    echo "screenshot directory not found (see $DRIVE_LOG)" >&2; exit 1
  fi
  echo "   shots dir: $SHOTS_DIR"
  cp "$SHOTS_DIR"/*.png "$CURRENT"/
  for name in "${REQUIRED[@]}"; do
    if [[ ! -f "$CURRENT/$name" || ! "$CURRENT/$name" -nt "$MARKER" ]]; then
      STALE+=("$name")
    fi
  done
  COPIED=$(ls "$SHOTS_DIR"/*.png | wc -l | tr -d ' ')

  if [[ $RUN_DEFECTS -eq 1 ]]; then
    DEFECTS_TEST="integration_test/glass_defects_test.dart"
    if [[ -f "$DEFECTS_TEST" ]]; then
      echo "== defects: $DEFECTS_TEST"
      DEFECTS_LOG="$LOG_DIR/visual-regression-defects.log"
      if ! flutter drive -d "$DEVICE" --driver=test_driver/perf_driver.dart \
          --target="$DEFECTS_TEST" >"$DEFECTS_LOG" 2>&1; then
        echo "   flutter drive FAILED, see $DEFECTS_LOG"
        exit 1
      fi
      DEFECTS_DIR=$(find_shots_dir "$DEFECTS_LOG" "$MACOS_CONTAINER_TMP/glass-defects")
      # The defects test prints "GLASS-DEFECTS DIR <path>".
      if grep -q 'GLASS-DEFECTS DIR' "$DEFECTS_LOG"; then
        DEFECTS_DIR=$(sed -nE 's/^.*GLASS-DEFECTS DIR (.*)$/\1/p' "$DEFECTS_LOG" | tail -1)
      fi
      if [[ -n "$DEFECTS_DIR" ]]; then
        cp "$DEFECTS_DIR"/sidebar-*.png "$DEFECTS_DIR"/bar-*.png \
            "$DEFECTS_DIR"/dialog-*.png "$CURRENT"/
      fi
    else
      echo "   $DEFECTS_TEST not found, skipped"
    fi
  fi
fi

# ── 3. Report ───────────────────────────────────────────────────────────────
dims() { # "780x1688" or "" when sips is unavailable
  command -v sips >/dev/null 2>&1 || return 0
  local w h
  w=$(sips -g pixelWidth "$1" 2>/dev/null | awk '/pixelWidth/{print $2}')
  h=$(sips -g pixelHeight "$1" 2>/dev/null | awk '/pixelHeight/{print $2}')
  if [[ -n "$w" && -n "$h" ]]; then echo "${w}×${h}"; fi
  return 0
}

REPORT="$CURRENT/REPORT.md"
{
  echo "# Визуальная регрессия — $(date '+%Y-%m-%d %H:%M %Z')"
  echo
  echo "| | |"
  echo "|---|---|"
  echo "| Ветка | \`$(git rev-parse --abbrev-ref HEAD)\` @ \`$(git rev-parse --short HEAD)\` |"
  if [[ -n "$(git status --porcelain)" ]]; then
    echo "| Рабочее дерево | изменено ($(git status --porcelain | wc -l | tr -d ' ') файлов) — снимки отражают незакоммиченные правки |"
  else
    echo "| Рабочее дерево | чистое |"
  fi
  echo "| Flutter | $(flutter --version 2>/dev/null | head -1 | sed 's/ •.*//') |"
  echo "| Устройство | \`$DEVICE\` |"
  echo "| Контраст | пар с порогом: $(sed -nE 's/.*Пар с порогом: ([0-9]+);.*/\1/p' "$CONTRAST"); обязательных ниже порога: **$CONTRAST_FAILED** |"
  echo
  echo "Эталон — коммит \`796dbaf\` (\`../ref-*.png\`), осознанные расхождения —"
  echo "\`../README.md\`. Скриншоты сняты \`integration_test/screenshots_test.dart\`"
  echo "(фиксированное окно, \`pixelRatio: 2\`), поэтому сравнимы попиксельно."
  echo
  echo "## Скриншоты: 4 режима стекла × 2 темы (Приёмка, 390×844)"
  echo
  echo "| Режим | Светлая | Тёмная |"
  echo "|---|---|---|"
  for mode in "${MODES[@]}"; do
    row="| $(mode_label "$mode") |"
    for theme in "${THEMES[@]}"; do
      name="mode-$mode-$theme-narrow.png"
      if [[ -f "$CURRENT/$name" ]]; then
        d=$(dims "$CURRENT/$name")
        row="$row [$name]($name)${d:+, $d} |"
      else
        row="$row ❌ нет |"
      fi
    done
    echo "$row"
  done
  echo
  if [[ $RUN_SHOTS -eq 1 ]]; then
    echo "Всего скопировано из \`$SHOTS_DIR\`: $COPIED PNG (включая \`01…13-*.png\` —"
    echo "экраны в обеих темах, широкое и узкое окно, масштаб текста 200 %)."
    [[ -n "$DEFECTS_DIR" ]] && echo "Дополнительно из \`glass_defects_test.dart\`: \`sidebar-*\`, \`bar-*\`, \`dialog-*\` по режимам и темам."
  else
    echo "Скриншоты в этом прогоне не обновлялись (\`--contrast\`); файлы выше — от предыдущего прогона."
  fi
  if [[ ${#STALE[@]} -gt 0 ]]; then
    echo
    echo "**Не найдены или не обновлены:** ${STALE[*]}"
  fi
  echo
  echo "## Контраст пар"
  echo
  # Drop the table's own H1; it lives under this section.
  tail -n +2 "$CONTRAST"
  echo
  echo "## Визуальный обзор"
  echo
  echo "_Заполняется после просмотра снимков (навык \`glass-visual-regression\`): отличия от эталона, дефекты стекла, решения по каждому._"
  echo
} > "$REPORT"

# ── 4. Verdict ──────────────────────────────────────────────────────────────
echo
echo "report: ${REPORT#$ROOT/}"
if [[ ${#STALE[@]} -gt 0 ]]; then
  echo "MISSING or stale screenshots: ${STALE[*]}"
  FAILED=1
fi
if [[ "$CONTRAST_FAILED" != "0" ]]; then
  echo "contrast: $CONTRAST_FAILED enforced pair(s) below threshold"
  FAILED=1
fi
if [[ $FAILED -eq 0 ]]; then
  echo "OK: 8 mode shots fresh, contrast within thresholds"
fi
exit $FAILED
