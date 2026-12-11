# Diagnostics App

Phone intake and diagnostics tool for a repair service center.
Cross-platform: Android, macOS, Windows and Linux.

**Stack:** Flutter 3.50 / Dart (not Tauri/React).

Features: guided intake, rule-based diagnostics with confidence scores,
journal, statistics, printable intake act, JSON/CSV export, liquid-glass UI
with four quality modes, and in-app auto-update.

## Build and test

```sh
flutter pub get
flutter analyze
flutter test
```

Android APK (signed release, macOS host):

```sh
scripts/build-android.sh release
```

Update manifest:

```sh
scripts/generate-latest-json.sh dist/android 1.0.1 dist/latest.json
```

See [docs/BUILD-ANDROID-MAC.md](docs/BUILD-ANDROID-MAC.md) and
[docs/RELEASING.md](docs/RELEASING.md). Russian documentation follows below.

---

# Диагностика приёмки

Кроссплатформенное Flutter-приложение для первичной приёмки телефонов.

## Правка сценариев без изменения кода

Причины, исходные приоритеты, вопросы и правила начисления баллов находятся в
`assets/data/diagnostics.json`. Условия используют разделители ` И ` и ` ИЛИ `,
а сравнения чисел — `<`, `<=`, `>` и `>=`. Общие константы и список подсказок
моделей находятся в начале того же файла.

После правки JSON проверьте его корректность и запустите тесты приложения.

## Жидкое стекло

Режим меняется кнопкой с символом стекла в верхней панели. Доступны четыре
режима; рядом с каждым в диалоге показана относительная нагрузка:

| Режим | Что рисует | Нагрузка |
|---|---|---|
| Полное | шейдерное стекло: преломление, блик, кромка, отклик на касание | высокая |
| Упрощённое | стекло без преломления, блеск и кромка | средняя |
| Матовое | полупрозрачная заливка + `BackdropFilter` (sigma 10), кромка, мягкий градиент; без шейдера | низкая |
| Выключено | плотная заливка с обводкой, без размытия | минимальная |

Выбор сохраняется на устройстве и применяется сразу, без перезапуска. На
первом запуске на macOS, iOS и Android включается «Полное», на Windows и Linux
— «Матовое» (с пояснением в диалоге), потому что шейдер преломления там
нестабилен. Форма, радиусы и отступы во всех режимах одинаковые: переключение
не меняет вёрстку.

Все стеклянные поверхности строятся через общий интерфейс
(`lib/widgets/glass_surface.dart`), а геометрия берётся из
`lib/theme/glass_tokens.dart`. Свайп по сегментам, перетаскивание и нижняя
панель работают во всех режимах; в «Матовом» и «Выключено» деформация заменена
лёгким масштабом при нажатии.

Качество стекла в режимах «Полное»/«Упрощённое» понижается автоматически, если
кадры перестают укладываться в бюджет; фактический уровень виден в диалоге.
Системная настройка уменьшения анимации учитывается. На узком экране панель
навигации снизу, на широком — стеклянный сайдбар слева.

## Производительность

Замеры снимаются в режиме `profile` (не в `debug`): debug-сборка всегда заметно
медленнее. Стенд лежит в `integration_test/performance_test.dart` и меряет
`FrameTiming` (время build, raster и сумму) по сценариям: журнал, статистика,
переключение вкладок, ответы на проверки, смена темы и стекла.

### macOS

```sh
flutter drive --profile -d macos \
  --driver=test_driver/perf_driver.dart \
  --target=integration_test/performance_test.dart
# отчёт: build/integration_response_data.json
```

### Android

На части прошивок (например, Honor/MTK) Dart VM service скрыт от `adb logcat`,
поэтому `flutter run --profile`, `flutter drive` и DevTools к устройству не
подключаются. Для таких устройств в приложении есть встроенный пробник кадров:
он собирает те же `FrameTiming` и сохраняет их в `SharedPreferences`.

```sh
flutter build apk --profile --dart-define=PERF_PROBE=true
# установить APK, открыть приложение, выполнить сценарии,
# затем забрать отчёт:
adb shell run-as com.example.phone_intake_flutter \
  cat shared_prefs/FlutterSharedPreferences.xml | grep diag_perf_frames_v1
```

Флаг `PERF_PROBE` по умолчанию `false`, поэтому в обычных сборках пробник
полностью вырезается. Готовые замеры «до/после» лежат в `perf/`.

### Что сделано для скорости

* Стекло (BackdropFilter) осталось только на панелях, шапке, шторках и активной
  вкладке. Чипы, сегменты и кнопки используют обычную заливку с той же
  геометрией — раньше blur перерисовывался под каждым элементом списка.
* Журнал и статистика строятся лениво (`ListView.builder`), расчёт попаданий по
  сценариям кешируется до изменения журнала.
* Текст акта собирается один раз на правку, а не дважды за перерисовку.
* Скомпилированные условия правил кешируются в движке оценки.
* `GlassAdaptiveScope` сам понижает качество стекла, если кадры не
  укладываются в бюджет: сначала отключается самый дорогой эффект (frost),
  затем качество шагает к `standard`/`minimal`. Фактический уровень виден в
  диалоге «Жидкое стекло».
* Системная настройка «уменьшить анимацию» (`MediaQuery.disableAnimations`)
  учитывается всеми анимациями.

### Скриншоты

```sh
flutter drive -d macos --driver=test_driver/perf_driver.dart \
  --target=integration_test/screenshots_test.dart
```

Тест рендерит приложение в заданных размерах окна и складывает PNG в
`screenshots/` (на macOS — во временный каталог песочницы приложения).

## Автообновление

Приложение проверяет обновления при запуске и далее каждые 6 часов, не
блокируя интерфейс. Источник — `latest.json` из GitHub Releases.

- диалог «Доступна версия X.Y.Z»: обновить сейчас, позже, пропустить версию;
- загрузка в фоне с прогрессом, отменой и докачкой;
- обязательная проверка SHA-256 и подписи перед установкой;
- настройки: автопроверка, канал stable/beta, «Проверить сейчас», текущая версия;
- логи: `<Application Support>/diagnostics-app/logs/updater.log`.

На Android бесшумная установка невозможна: система требует подтверждения.
Приложение сверяет подпись APK с установленной версией и открывает системный
установщик; один раз нужно разрешить установку из этого источника.

URL манифеста задаётся при сборке:

```sh
flutter build apk --release \
  --dart-define=UPDATE_MANIFEST_URL=https://github.com/<owner>/<repo>/releases/latest/download/latest.json
```

Подробности — [docs/RELEASING.md](docs/RELEASING.md).

## Запуск

Нужны Flutter 3.47 или новее и Xcode. Создайте нативные папки платформ из
корня проекта, затем получите пакеты и запустите проверки:

```sh
flutter create --platforms=android,ios,macos,windows,linux .
flutter pub get
flutter analyze
flutter test
flutter run -d macos
```

Для macOS включите доступ к выбранным пользователем файлам в
`macos/Runner/DebugProfile.entitlements` и
`macos/Runner/Release.entitlements` (`com.apple.security.files.user-selected.read-write`),
чтобы импорт и экспорт работали в sandbox.
