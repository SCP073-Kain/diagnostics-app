---
name: glass-visual-regression
description: >-
  Визуальная регрессия стекла: скриншоты во всех 4 режимах (full, simplified,
  frosted, off) и двух темах, расчёт контраста (текст ≥ 4.5:1, границы ≥ 3:1),
  пиксельный diff против baseline (bbox изменённых пикселей, changed_pct,
  вердикты allowed/NEEDS-REVIEW) и таблица до/после в docs/regression/current/.
whenToUse: >-
  Когда менялись файлы внешнего вида (lib/app.dart, lib/widgets/*,
  lib/theme/*, тексты lib/act/*) и нужно снять до/после, посчитать контраст,
  сверить пиксельный diff с baseline-снимками и свести таблицу регрессии
  стекла.
---

# Визуальная регрессия стекла (glass-visual-regression)

Прогон фиксирует вид приложения во **всех четырёх режимах стекла**
(`full`, `simplified`, `frosted`, `off`) × **двух темах** (светлая/тёмная),
узкая раскладка 390×844 (нижняя панель — самая нагруженная стеклом),
считает контраст по WCAG, сверяет пиксельный diff с baseline-снимками и
сводит таблицу «до/после» в `docs/regression/current/`.

Правила внешнего вида — в `AGENTS.md`: эталон `v2.4.4` (2.4.4), расхождение с ним —
только осознанное и согласованное; нельзя убирать стекло/размытие/кромку ради
скорости и подменять стеклянные компоненты на `Material`. Контекст набора
снимков — `docs/regression/README.md`.

Пороги: **текст на панели ≥ 4.5:1** (AA), **граница/кромка ≥ 3:1**.
Арбитраж споров — токен-тест (точная формула WCAG по композитным цветам);
пиксельный замер по снимкам — приблизительная проверка рендера.

## Шаг 1. Снимки «после» + контраст (одной командой)

```sh
export PATH="/Users/diotim/flutter/bin:$PATH"
scripts/visual-regression.sh              # снимки + контраст + REPORT.md
scripts/visual-regression.sh --contrast   # только контраст и отчёт
scripts/visual-regression.sh --defects    # ещё и sidebar/бар/диалоги по режимам
```

* Скрипт строит приложение (несколько минут — в фоне, лог
  `logs/visual-regression-*.log`), снимает `mode-<режим>-<тема>-narrow.png`
  и остальные экраны `integration_test/screenshots_test.dart`, копирует их в
  `docs/regression/current/` и пишет `docs/regression/current/REPORT.md`.
* Контраст пар генерирует `test/glass_contrast_report_test.dart`
  (64 пары: текст/кромка/блик, «на странице» и «под затемнением», сводка в
  `build/regression/contrast.md`).
* Код возврата не 0 — снимки не снялись или есть пары ниже порога: разбирать,
  не игнорировать.
* macOS-раннер сэндбоксится: PNG сначала попадают в temp-каталог контейнера
  приложения, скрипт вынимает их сам (строка `SCREENSHOT DIR` в логе).
* **Детерминизм харнесса:** приложение восстанавливает последний посещённый
  раздел из SharedPreferences (ключ `diag_section_v1`), поэтому без сброса
  харнесс рисует на скриншоте последний открытый раздел вместо целевого —
  снимок выглядит валидным, но контент чужой. Перед каждым пампом в
  `integration_test/screenshots_test.dart` сбрасывать сохранённый раздел тем
  же способом, каким харнесс задаёт тему (`diag_theme_v6`) и режим стекла
  (ключ режима — см. SharedPreferences-строки в начале
  `screenshots_test.dart`); после правки перезапустить регрессию и убедиться
  по самому снимку (read_image), что открыт целевой раздел, а не «последний
  посещённый».

## Fallback: flutter drive завис во время полного прогона

Симптом: скрипт не двигается десятки минут. Диагностика по логам и процессам:

```sh
ps aux | grep -E "flutter|visual" | grep -v grep | head -5
ls -la docs/regression/current/ | head -15
tail -30 logs/visual-regression-drive.log
ls -la "$HOME/Library/Containers/com.example.phoneIntakeFlutter/Data/tmp/intake-screenshots/"
tail -8 logs/visual-regression-contrast.log
grep -E "ниже порога|FAILED|OK" build/regression/contrast.md | head -5
```

* В drive-логе — только резолюция pub-зависимостей и ни одной строки теста,
  а PNG в temp-каталоге контейнера появляются по одному за ~40 минут →
  приложение не смогло выйти на передний план («Failed to foreground app»),
  macOS App Nap троттлит его кадры. Слепое ожидание бесполезно.
* Контраст проверяется тестом в **начале** прогона: «All tests passed!» в
  `logs/visual-regression-contrast.log` и 0 пар «ниже порога» в
  `build/regression/contrast.md` — результат валиден и без скриншотов.

Fallback — остановить зависший прогон и пересобрать только контраст-часть
отчёта. Применять **только при обоснованном выводе, что правки не затрагивают
ни одну поверхность, которую снимают скриншоты** (например, drawer в кадры
не входит, тема переключается пересозданием приложения) — тогда уже снятый
набор снимков остаётся валидным:

```sh
pkill -f "flutter_tools.snapshot drive" 2>/dev/null
pkill -f "perf_driver.dart" 2>/dev/null
sleep 2
pkill -f "phone_intake_flutter.app/Contents/MacOS" 2>/dev/null
sleep 1
ps aux | grep -E "flutter.*drive|phone_intake_flutter.app" | grep -v grep | wc -l   # должно быть 0
scripts/visual-regression.sh --contrast
```

* Успех fallback — строка `OK: 8 mode shots fresh, contrast within
  thresholds` в выводе скрипта и зелёный `REPORT.md` в
  `docs/regression/current/`; код возврата 0.
* `--contrast` не переснимает кадры: переиспользует свежий набор снимков и
  пересчитывает контраст + отчёт.
* Без обоснования fallback не применять: разбираться, почему приложение не
  выходит на передний план, и перезапускать полный прогон.
* Не оставлять висящие процессы: следующий `flutter drive` на macOS не
  запускать, пока `ps` не вернёт 0 (см. правило «два drive одновременно
  не запускать» в шаге 2).

## Шаг 2. Снимки «до» (worktree от HEAD)

«До» — состояние **до изменений ветки** (HEAD рабочей ветки), а не эталон
`v2.4.4`; его снимки уже лежат в `docs/regression/ref-2.4.4/`.

```sh
git worktree add /tmp/before-glass-visual HEAD
cp integration_test/mode_shots_test.dart /tmp/before-glass-visual/integration_test/
cd /tmp/before-glass-visual && flutter pub get
flutter drive -d macos \
  --driver=test_driver/perf_driver.dart \
  --target=integration_test/mode_shots_test.dart
# cp <путь из MODE-SHOTS DIR>/*.png docs/regression/current/before/
```

* Точечный скрипт снимает ровно 8 файлов `mode-<режим>-<тема>-narrow.png`;
  путь вывода — строка `MODE-SHOTS DIR` в логе drive.
* Два `flutter drive` на macOS одновременно не запускать; работать
  последовательно.
* Скопировать «до» в `docs/regression/current/before/` (те же имена).
* Worktree «до» наследует ту же персистентность (`diag_section_v1`): сброс
  сохранённого раздела перед пампом нужен и в `mode_shots_test.dart`, если
  снимки «до» показывают чужой раздел.

## Шаг 3. Контраст «до» по токенам

«После» уже посчитан (`REPORT.md`, раздел «Контраст пар»). Для «до» —
адаптированная копия отчётного теста под API HEAD (у `GlassTokens.fill` тогда
ещё не было `panel:`/`panelFillOpacity`; см.
`git show HEAD:lib/theme/glass_tokens.dart`). Тест копируют в worktree как
`test/glass_contrast_before_test.dart`: `fill(s, b, style, panel: true)` →
`fill(scheme, brightness, style)`, `panelFillOpacityOf()` → `fillOpacity`,
`rimInner` убрать; пороги те же (текст ≥ 4.5:1, кромка ≥ 3:1). Запуск из
worktree; числа — в именах тестов:

```sh
flutter test test/glass_contrast_before_test.dart 2>&1 \
  | grep -oE '[a-z]+/(light|dark): [a-z ]+\([0-9.]+\)' | sort -u
```

Не все тесты «до» обязаны падать — если падают, это и есть дефекты, которые
полировка должна чинить (факт падения фиксируется в таблице как ✗).

## Шаг 4. Пиксельная проверка по снимкам

Скрипт навыка меряет фактический рендер: текст/иконки против заливки панели
и кромку капсулы нижней панели против заливки.

```sh
python3 .dsh/skills/glass-visual-regression/scripts/contrast_pixels.py \
  docs/regression/current/mode-*.png docs/regression/current/before/mode-*.png
```

Нужен Python с Pillow (вошний Python среды: `load_workspace_dependencies`).
Оценка приблизительная: кластер крайних яркостей = текст (в него попадают
подписи на тонированной пилюле — светлой теме это занижает число), медиана =
заливка, максимальный шаг у верхнего края капсулы = кромка. Расхождение с
токен-тестом больше 1:1 — сначала перепроверить регион замера, потом код.

## Шаг 5. Пиксельный diff против baseline

Сверить кадры текущего прогона с каталогом baseline-снимков
(переиспользуемый скрипт навыка `scripts/pixel_diff.py`):

```sh
python3 .dsh/skills/glass-visual-regression/scripts/pixel_diff.py \
  --baseline docs/regression/baseline-pre-customization/macos \
  --current docs/regression/current \
  --output perf/customization-vr-diff.json
```

* Перед diff убедиться, что кадры валидны: режимный снимок, дублирующий
  другой режим (например, скролл вернул шапку до снятия материала), — удалить
  из каталога снимков и `baseline-*/device-post/`, а пробел зафиксировать в
  `REPORT.md`; не коммитить мусорный дубль. Снимок не того раздела
  (см. детерминизм харнесса в шаге 1) — такой же невалидный кадр.
* На каждый PNG из `--current` скрипт берёт одноимённый файл из `--baseline`
  и считает bbox `[x0, y0, x1, y1]` изменённых пикселей (поканальный дельта
  > `TOLERANCE`), `changed_px`, `changed_pct` (доля пикселей кадра в %) и
  вердикт: `identical` (≤ `IDENTICAL_PCT` % изменённых), `allowed` или
  `NEEDS-REVIEW`.
* Классификация разрешённых областей — в константах скрипта:
  `top-bar-only` — шапка/действия app bar (bbox целиком в верхних 220
  физических px при pixelRatio 2); разрешённые вставки разделов —
  `APPROVED_SECTIONS` по префиксу имени файла (например `about` →
  `about-section-insertion`). Список корректировать под задачу и только по
  явному согласию пользователя; всё остальное — `unclassified` →
  `NEEDS-REVIEW`.
* `NEEDS-REVIEW` также ставится при несовпадении размеров кадров
  (расхождение геометрии — дефект, а не оптимизация) и при отсутствии
  baseline-файла. Любой `NEEDS-REVIEW` — код возврата 1: разобрать до
  коммита, не игнорировать.
* JSON-артефакт отчёта сохранить как `perf/customization-vr-diff.json`
  (имя под задачу: `perf/<задача>-vr-diff.json`); в таблицу до/после вынести
  число идентичных кадров и перечень разрешённых областей.
* Нужен Python с Pillow (путь из `load_workspace_dependencies`).

## Шаг 6. Таблица до/после

Записать `docs/regression/current/before-after.md` и заполнить «Визуальный
обзор» в `REPORT.md`:

* шапка: ветка, хэши «до»/«после», дата, способ снятия;
* таблица по строкам «режим × тема»: текст (body/secondary) до/после,
  кромка до/после, пиксельная оценка, вердикт (✓/✗ по порогам);
* пары под скримом (пилюля сайдбара) и обводка `off` — отдельными строками;
* сводка пиксельного diff (`perf/<задача>-vr-diff.json`): число идентичных
  кадров, перечень разрешённых областей и оставшиеся `NEEDS-REVIEW`;
* список исправленных дефектов и оставшихся расхождений с эталоном
  (каждое — «осознанное», со ссылкой на согласие пользователя);
* обновить таблицу файлов в `docs/regression/README.md`, если поменялись имена.

## Проверки перед итогом

```sh
git status --short | grep -E "test/failures"   # пусто — stale-артефакты возвращены к HEAD
grep -c NEEDS-REVIEW perf/customization-vr-diff.json  # 0 — все diff-вердикты разобраны
flutter analyze     # 0 замечаний
flutter test        # golden-тесты нижней панели и сегментов обязаны пройти;
                    # их дифф — ожидаемая часть полировки, обновляется осознанно
```

Артефакты golden-фейлов (`test/failures/*Diff.png`, `*_masterImage.png`,
`*_testImage.png`), оставленные прогоном, после успешной регрессии возвращать
к HEAD: `git checkout -- test/failures/`. Это stale-мусор worktree, а не
результат для коммита; повторный `git status --short | grep test/failures`
должен быть пуст.

## Не делать

* не перезаписывать `docs/regression/ref-2.4.4/` и архивные `docs/regression/ref-*.png`;
* не удалять старые `before/`-снимки и отчёты без подтверждения пользователя;
* не коммитить невалидные или дублирующие кадры: дубль другого режима —
  удалить и отметить пробел в `REPORT.md`, а не «закрыть» его мусорным
  снимком;
* не снимать скриншоты без сброса сохранённого раздела (`diag_section_v1`):
  снимок «последнего посещённого раздела» выглядит как валидный результат;
* не коммитить изменённые `test/failures/*.png` после зелёной регрессии —
  вернуть их к HEAD (`git checkout -- test/failures/`);
* не игнорировать `NEEDS-REVIEW` пиксельного diff — либо отнести bbox к
  разрешённой области по явному согласию, либо чинить;
* не «улучшать» контраст убиранием стекла/размытия/бликов — только плотность
  заливки, цвет rim/текста из токенов (`lib/theme/glass_tokens.dart`);
* не менять геометрию между режимами: расхождение размеров в снимках — дефект,
  а не оптимизация;
* не применять fallback `--contrast` без обоснования, что правки не
  затрагивают снимаемые скриншотами поверхности;
* не коммитить результат без прогона `flutter analyze` и `flutter test`.
