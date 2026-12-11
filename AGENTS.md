# Правила для агентов

## Эталон внешнего вида

Эталон дизайна — коммит **`796dbaf`** («Add Liquid Glass styling and controls»).
Он лежит в истории и доступен через worktree:

```sh
git worktree add /tmp/ref-796dbaf 796dbaf
```

Скриншоты эталона и текущего состояния — в `docs/regression/`:

* `docs/regression/ref-*.png` — эталон 796dbaf;
* `docs/regression/current/` — текущее состояние (включая все четыре режима
  стекла).

**Перед любым изменением файлов, отвечающих за внешний вид** (`lib/app.dart`,
`lib/widgets/*`, `lib/theme/*`, `lib/act/*` в части текста), сравнивайте
результат со скриншотами в `docs/regression/`. Расхождение с эталоном
допустимо только осознанное и согласованное с пользователем.

## Оптимизация не меняет интерфейс

Производительность нельзя улучшать за счёт внешнего вида и поведения:

* нельзя убирать стекло, размытие, блики, кромку, тени или анимации «ради
  скорости» без явного согласия;
* нельзя подменять стеклянные компоненты пакета (`GlassButton`,
  `GlassContainer`, `GlassSegmentedControl`, `GlassTabBar`, `GlassToggle`,
  `GlassIconButton`) на `Card`/`Material`/`RoundedRectangleBorder`;
* нельзя отключать интерактивность: `stretch: 0` полностью выключает
  `LiquidStretch` (перетаскивание и растяжение), поэтому его значение менять
  только осознанно;
* безопасные приёмы: `RepaintBoundary` вокруг независимых слоёв, уменьшение
  области размытия (а не отключение), ленивые списки, кэш вычислений,
  `const`, `ValueListenableBuilder`.

Перед оптимизацией и после неё снимайте замеры в `profile` и сравнивайте кадры
(см. `README.md`, раздел «Производительность»).

## Стеклянные компоненты

Все стеклянные поверхности создаются через общий интерфейс режимов:

* `GlassSurface` / `GlassSurfaceButton` / `GlassSurfaceCard` в
  `lib/widgets/glass_surface.dart` — единая точка выбора реализации;
* геометрия (радиусы, высоты, отступы) — только из
  `lib/theme/glass_tokens.dart` и `lib/theme/app_dimens.dart`;
* в экранах **не должно быть** `if (mode == LiquidGlassMode...)` вразнобой:
  режим разрешается внутри общего интерфейса.

Новый стеклянный компонент обязан работать во всех четырёх режимах
(`full`, `simplified`, `frosted`, `off`) с одинаковой геометрией.

## Проверки перед коммитом

```sh
flutter analyze
flutter test
```

Скриншоты для сравнения:

```sh
flutter drive -d macos --driver=test_driver/perf_driver.dart \
  --target=integration_test/screenshots_test.dart
```

## Чего не делать

* `git reset --hard`, force-push, удаление файлов без подтверждения;
* переписывание работающей функциональности без необходимости;
* изменение диагностики, скоринга и формата экспорта без отдельной задачи.

## Стек и структура

Проект — **Flutter/Dart** (не Tauri/React). Не переписывать на другой стек.

```
lib/
  app.dart                 # единственный экран-контейнер и навигация
  core/                    # semver, хеши, логирование
  engine/, models/, act/   # диагностика и текст акта
  services/updater/        # автообновление (манифест, загрузка, установка)
  theme/, widgets/         # дизайн-система стекла
test/                      # unit и widget тесты
integration_test/          # замеры кадров и скриншоты
scripts/                   # сборка APK, генерация latest.json
docs/                      # релизы, сборка Android, регрессия UI
```

## Команды

```sh
flutter pub get
flutter analyze                     # должно быть 0 замечаний
flutter test                        # все тесты зелёные

scripts/build-android.sh            # debug + release APK в dist/android
scripts/build-android.sh release    # только release

scripts/generate-latest-json.sh dist/android 1.0.1 dist/latest.json
```

## Переменные окружения

```sh
export ANDROID_HOME="$HOME/Library/Android/sdk"
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
```

Релизная подпись Android читается из `android/keystore.properties`
(git-ignored) или из `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Keystore лежит в
`~/.android-keys/`, в репозиторий не попадает.

## Разрешённые программы (без подтверждения)

`flutter`, `dart`, `npm`/`pnpm`, `git`, `gh`, `gradle`/`gradlew`, `sdkmanager`,
`avdmanager`, `keytool`, `apksigner`, `aapt2`, `adb`, `emulator`, `shasum`,
`ditto`, `hdiutil`, `open -a`.

Долгие процессы (эмулятор, dev-сервер, gradle daemon) — только в фоне, логи в
`logs/`, после проверки останавливать.

## Только с подтверждением пользователя

- `brew install`, скачивание SDK/NDK/образов, `sudo`;
- правка `~/.zshrc`, системных настроек, доступ к Keychain и сертификатам;
- удаление приложений с устройства и данных пользователя;
- действия вне папки проекта, `~/Library/Android/sdk`, `~/.android-keys`.

## Автообновление

- Версия — единый источник `pubspec.yaml` (`version: X.Y.Z+BUILD`), для Android
  это `versionName`/`versionCode`.
- `versionCode` обязан строго расти, подпись APK должна совпадать с
  установленной, иначе обновление невозможно.
- Манифест `latest.json` генерируется `scripts/generate-latest-json.sh`.
- Секреты (keystore, ключи подписи, токены) — только в GitHub Secrets.
