# Выпуск релизов

Релизы собираются **локально** скриптами `scripts/build-android.sh` и
`scripts/build-macos.sh` либо workflow `release.yml` (тег `vX.Y.Z`;
секреты подписи — Settings → Secrets and variables → Actions). Публикация:
основной репозиторий `SCP073-Kain/diagnostics-app` + зеркало на время
переходного периода (раздел 8).

Единый источник версии — `pubspec.yaml` (`version: X.Y.Z+BUILD`); тег должен
совпадать с `versionName`.

## 0. Схема кода сборки (versionCode)

`versionCode` — **глобальный монотонный счётчик для всех релизов обоих
каналов**. Он не вычисляется из номера версии и не зависит от канала:

1. Любая новая сборка получает versionCode выше всех ранее опубликованных
   (после релиза 1.2.0 — выше 18). Это делает «откат на стабильную» обычным обновлением
   вперёд: Android принимает её без удаления приложения.
2. **Релиз-откат**: если пользователь установил бету (например
   1.2.0-beta.2, код 12), возврат на стабильный канал выпускается как новый
   стабильный релиз с кодом выше беты (например 1.1.6, код 14), собранный из
   кода стабильной ветки плюс только нужные исправления.
3. **Promote**: выпуск беты в стабильную (1.2.0) получает код выше всех бета
   сборок 1.2.0; по SemVer стабильная версия и так выше своей беты.
4. Клиент сравнивает сборки по коду (поле `version_code` в `latest.json`
   каждого релиза; `generate-latest-json.sh` пишет его из pubspec). Без
   поля клиент откатывается к сравнению по SemVer.
5. `scripts/release-preflight.sh` не выпускает релиз с кодом, не превышающим
   максимум среди опубликованных (теги обоих хранилищ).
6. **Запрещённое состояние**: бета нового цикла с кодом ниже опубликованной
   стабильной. Начинать `1.3.0-beta.1` можно только с кодом больше
   `1.2.0+18` — иначе бета-пользователь после отката на стабильную не сможет
   вернуться на бету обновлением (Android отвергнет понижение кода).

## 1. Подготовка версии

```sh
# pubspec.yaml: version: 1.0.1+2   (versionCode строго растёт)
flutter analyze && flutter test
git commit -am "chore(release): 1.0.1"
```

Тег ставится после того, как артефакты собраны и прошли preflight.

Локальная сборка кладёт в `dist/android/` и `dist/macos/`:

| Платформа | Артефакт |
|---|---|
| macOS | `diagnostics-<v>-macos-aarch64.dmg` |
| Android | `diagnostics-<v>-android-arm64.apk` (подписанный) |
| Linux | `diagnostics-<v>-linux-x86_64.tar.gz`, `diagnostics-<v>-linux-x86_64.AppImage`, `diagnostics-<v>-linux-x86_64.deb` |
| Все | `SHA256SUMS`; `latest.json` — генерируется `scripts/generate-latest-json.sh` |

Linux-артефакты собирает `scripts/build-linux.sh` (только на Linux; на macOS
выходит с кодом 2), CI — job `linux` в `release.yml` на `ubuntu-22.04`.
Сборка на ubuntu-22.04 означает **минимальную glibc 2.35** на машине
пользователя (Ubuntu 22.04+, Debian 12+, Fedora 36+).

Windows сейчас не выпускается; его job в `release.yml` не добавлен.


## Каналы обновлений и теги

| Канал | Тег | GitHub Release | Ветка |
|---|---|---|---|
| Релиз | `vX.Y.Z` | обычный | `main` |
| Бета | `vX.Y.Z-beta.N` | **Pre-release** | рабочая ветка `feat/*` от `main` |

Бета выпускается из рабочей ветки, отпочкованной от текущего `main`; её
`versionCode` обязан быть выше кода последнего стабильного релиза (раздел 0,
пункт 6). Перед promote ветка мержится в `main` (PR, как №13 для 1.2.0).

Приложение читает GitHub REST API репозитория релизов:

* канал «Релиз» — `releases/latest` (GitHub сам исключает черновики и
  пререлизы);
* канал «Бета» — список `releases`, из которого выбирается **максимальная
  версия по SemVer** среди бета и стабильных. Так бета-пользователь не
  застревает на старой бете, если вышел новый стабильный релиз.

Флаг «Pre-release» — основной признак канала; суффикс `-beta` в теге
дополнительный.

### Имя файла важнее расположения

Клиент выбирает ассет по имени: `GithubRelease.assetFor('android-arm64')`
требует, чтобы имя содержало токены `android` и `arm64` и оканчивалось на
`.apk`. Поэтому APK обязан называться
`diagnostics-<версия>-android-arm64.apk`; файлы вида
`diagnostics-<версия>-release.apk` клиент не увидит, и обновление не
предложится. `scripts/build-android.sh` соблюдает это правило.

`versionCode` в `pubspec.yaml` должен быть строго больше установленного, а
подпись — совпадать с установленной, иначе Android откажется ставить APK
поверх. Проверка: `apksigner verify --print-certs` и
`adb shell dumpsys package com.example.phone_intake_flutter`.

### Ручная публикация

Нужен `gh auth login` с правом на репозиторий (и на зеркало до конца
переходного периода). Артефакты обеих платформ собираются
в одну папку, `latest.json` — из неё же:

```sh
scripts/build-android.sh release
scripts/build-macos.sh
mkdir -p dist/release-1.2.0-beta.1
cp dist/android/diagnostics-1.2.0-beta.1-android-arm64.apk \
   dist/macos/diagnostics-1.2.0-beta.1-macos-aarch64.dmg dist/release-1.2.0-beta.1/
scripts/generate-latest-json.sh dist/release-1.2.0-beta.1 1.2.0-beta.1 \
  dist/release-1.2.0-beta.1/latest.json notes.md
# ВНИМАНИЕ: всегда задавайте RELEASE_REPO явно — и для основного
# репозитория (RELEASE_REPO=SCP073-Kain/diagnostics-app), и для зеркала
# (RELEASE_REPO=SCP073-Kain/diagnostics-app-releases). Без переменной
# скрипт вне CI подставляет плейсхолдер вместо владельца репозитория
# в URL внутри latest.json, и клиент не сможет скачать обновление
# (ошибка замечена в 2.3.1, исправлена повторной генерацией и загрузкой).
( cd dist/release-1.2.0-beta.1 && shasum -a 256 *.apk *.dmg > SHA256SUMS )
scripts/release-preflight.sh dist/release-1.2.0-beta.1
# Основной репозиторий — полный релиз:
gh release create v1.2.0-beta.1 dist/release-1.2.0-beta.1/*.apk \
  dist/release-1.2.0-beta.1/*.dmg dist/release-1.2.0-beta.1/latest.json \
  dist/release-1.2.0-beta.1/SHA256SUMS \
  --repo SCP073-Kain/diagnostics-app \
  --title v1.2.0-beta.1 --notes-file notes.md --prerelease --latest=false
# Зеркало (переходный период) — те же assets, но latest.json со ссылками на
# зеркало (сгенерировать отдельно: RELEASE_REPO=SCP073-Kain/diagnostics-app-releases
# scripts/generate-latest-json.sh …):
gh release create v1.2.0-beta.1 … --repo SCP073-Kain/diagnostics-app-releases \
  --title v1.2.0-beta.1 --notes-file notes.md --prerelease --latest=false
```

`--notes-file` — тот же текст, что раздел CHANGELOG данной версии: он
показывается в диалоге обновления и на странице релиза.

CI-путь (`release.yml`) использует секреты `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`;
`RELEASES_TOKEN` (PAT с `contents: write` на зеркало) нужен только до конца
переходного периода — без него зеркальная публикация пропускается с
предупреждением.


### Как выпустить бету

Локально, по блоку выше: `pubspec.yaml` получает суффикс `-beta.N`
(`version: 1.2.0-beta.1+11`), релиз публикуется с `--prerelease` и
`--latest=false`. Пользователи канала «Бета» получат её, канал «Релиз» — нет.

CI-путь: пуш тега с `-beta` в имени — `release.yml` соберёт ассеты; publishing
открывается только через `workflow_dispatch` с `publish=true` (см.
«Проверка до публикации»).

### Проверка до публикации

Порядок, опробованный на 1.2.0: CI-сборка по тегу (`release.yml`,
`workflow_dispatch`, `publish=false` — ассеты без публикации) → проверка
локально (`versionCode`/`versionName` через `aapt2`, подпись через
`apksigner verify --print-certs`, `latest.json`, `release-preflight.sh`) →
установка на тестовое устройство поверх предыдущей версии → только затем
`publish=true` или ручной `gh release create`.

Замечание: `gh release create vX.Y.Z --target <sha>` не принимает sha — только
имя ветки; тег ставится на нужный коммит заранее, тогда `--target` не нужен.

### Как выпустить релиз

Локально, по тому же блоку, но без суффикса и без `--prerelease`: релиз
становится `latest` и доступен обоим каналам. Рабочая ветка мержится в `main`
до сборки, тег `vX.Y.Z` ставится на смерженный коммит.

CI-путь: мерж PR-ом (например №13 из `release/v1.2.0`), тег без суффикса на
коммите в `main`, `release.yml` собирает и публикует (гейт `publish`,
раздел выше). Публикуются оба репозитория: основной — полный релиз (`latest`),
зеркало — те же assets с `latest.json` на зеркальные URL.

### Повышение версии

Единственный источник — `pubspec.yaml`:

```yaml
version: 1.2.0+15   # versionName+versionCode, код выше всех бета-сборок
```

`versionCode` обязан строго расти (раздел 0). Тег должен совпадать с
`versionName` (`v1.2.0` ↔ `1.2.0`).

### Переход бета → релиз (promote)

Стабильный релиз 1.2.0 выпускается с кодом выше всех бета-сборок 1.2.0 — для
пользователя беты это обычное обновление вперёд.

Проверено на реальном OTA: `1.2.0-beta.6+17` → `1.2.0+18` обновляется
«поверх» без удаления, `firstInstallTime` сохраняется, канал и настройки
переживают обновление.

### Релиз-откат (стабильный релиз поверх беты)

Если откат нужен, а SemVer-номер стабильной ниже беты, выпускается **новый**
стабильный релиз (например 1.1.6, код выше беты) из кода стабильной ветки:
`git checkout v1.1.5`, cherry-pick нужных исправлений, `version: 1.1.6+N`
(где N выше всех опубликованных), сборка и preflight. Приложение предложит
его как обычное обновление — данные и настройки сохраняются. Пока релиза
-отката нет, переключение на стабильный канал показывает объяснение и мастер
с сохранением данных.

Если пользователь переключился на «Релиз», а стабильная версия ниже
установленной беты, приложение не предлагает понижение молча: оно сообщает,
что стабильная версия старше установленной, и оставляет выбор — остаться до
следующего релиза или откатиться.

## 2. Секреты GitHub

`Settings → Secrets and variables → Actions`:

| Секрет | Что это | Как получить |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | keystore в base64 | `base64 -i ~/.android-keys/diagnostics-release.jks \| pbcopy` |
| `ANDROID_KEYSTORE_PASSWORD` | пароль хранилища | из `keystore.properties` |
| `ANDROID_KEY_ALIAS` | алиас ключа | обычно `diagnostics` |
| `ANDROID_KEY_PASSWORD` | пароль ключа | из `keystore.properties` |
| `APPLE_CERTIFICATE_BASE64` | Developer ID Application (.p12) | экспорт из Keychain |
| `APPLE_CERTIFICATE_PASSWORD` | пароль .p12 | при экспорте |
| `APPLE_ID` / `APPLE_APP_PASSWORD` / `APPLE_TEAM_ID` | нотаризация | Apple ID + app-specific password |

> Keystore и ключи **никогда** не коммитятся. `android/keystore.properties`,
> `*.jks`, `*.keystore` уже в `.gitignore`.

## 3. macOS: подпись и нотаризация

Локальная сборка даёт DMG с ad-hoc подписью (без Developer ID). При первом
запуске Gatekeeper покажет предупреждение, и пользователю нужно:

1. открыть DMG и перетащить приложение в `Applications`;
2. кликнуть по приложению правой кнопкой → «Открыть» → «Открыть»;
3. либо `Системные настройки → Конфиденциальность и безопасность →
   «Всё равно открыть»`.

Самообновление на macOS использует `diagnostics-<v>-macos-aarch64.dmg`:
приложение скачивает образ, проверяет SHA-256, снимает с него флаг карантина и
открывает; дальше пользователь перетаскивает приложение в «Программы». Заменить
свой бандл самостоятельно приложение не может — оно работает в песочнице.

## 4. Windows

Сборка сейчас не выпускается. Для установщика NSIS/MSI добавьте шаг
сборки (`msix`/`inno`/`nsis`) в `release.yml` — структура job уже готова.
Откат: приложение хранит предыдущий `.app`/архив, `UpdateService.rollback()`
возвращает его.

## 5. Linux

Linux-сборка выпускается в трёх форматах (все собирает
`scripts/build-linux.sh` в CI, job `linux` на `ubuntu-22.04`):

| Артефакт | Для чего | Устройства (adb/idevice) |
|---|---|---|
| `diagnostics-<v>-linux-x86_64.tar.gz` | распаковать в любой каталог | инструменты внутри `bundle/bin/` |
| `diagnostics-<v>-linux-x86_64.AppImage` | «портативный» запуск | инструменты внутри образа, рядом с бинарем |
| `diagnostics-<v>-linux-x86_64.deb` | установка в систему | инструменты в `/opt/diagnostics-app/bin/` |

Инструменты adb и libimobiledevice встроены в каждый формат (бинари в
`<exe>/bin/`, лицензии в `licenses/`; см. `docs/DEVICE-STACK.md`).

Минимальные требования: glibc ≥ 2.35 (сборка на ubuntu-22.04), GTK3,
libusb-1.0; без FUSE AppImage запускается как
`./diagnostics-<v>-linux-x86_64.AppImage --appimage-extract-and-run`.

### Установка .deb

```sh
sudo apt install ./diagnostics-<v>-linux-x86_64.deb
```

Пакет ставит приложение в `/opt/diagnostics-app/`, симлинк
`/usr/bin/diagnostics-app`, `.desktop`-файл, иконку и udev-правила
(`/usr/lib/udev/rules.d/51-diagnostics-app.rules`, ставит **только .deb**).
В пакет включены Depends на `libgtk-3`, `libusb`, `libimobiledevice`,
`libusbmuxd`, `libplist` — точные имена альтернатив для Ubuntu 22.04/24.04
и Debian 12 сверяются smoke-тестом CI (job `linux-smoke`, контейнеры
ubuntu:22.04, ubuntu:24.04, debian:12).

### Установка AppImage

AppImage ничего не ставит в систему, поэтому udev-правила нужно добавить
вручную (иначе устройство в разделе «Устройства» не появится без root):

```sh
sudo cp packaging/linux/udev/51-diagnostics-app.rules /etc/udev/rules.d/
sudo usermod -aG plugdev "$USER"   # выйти и зайти снова
sudo udevadm control --reload-rules && sudo udevadm trigger
```

tar.gz — то же самое: распаковать, запустить `bundle/phone_intake_flutter`,
udev-правила добавить вручную по блоку выше.

## 6. Android

Обновление **не может быть бесшумным**: Android требует подтверждения
пользователя. Приложение:

1. скачивает APK в фоне с прогрессом и докачкой;
2. проверяет SHA-256 из ответа Releases API (поле `digest` ассета);
3. сверяет подпись APK с подписью установленного приложения
   (`MainActivity.installApk`);
4. открывает системный установщик через FileProvider.

Пользователю нужно один раз разрешить установку из этого источника:
`Настройки → Приложения → Диагностика → Установка неизвестных приложений`.
Приложение показывает это разрешение в диалоге обновления.

## 7. Манифест обновлений

Клиент читает релизы через GitHub Releases API репозитория
`SCP073-Kain/diagnostics-app`. `latest.json` публикуется тем же релизом для
старых клиентов (1.0.x) и ручной проверки и генерируется перед публикацией:

```json
{
  "version": "1.1.5",
  "pub_date": "2026-12-13T00:00:00Z",
  "notes": "…",
  "platforms": {
    "android-arm64": {"url": "…apk", "sha256": "…", "size": 61797516},
    "macos-aarch64": {"url": "…macos-aarch64.dmg", "sha256": "…"},
    "linux-x86_64-appimage": {"url": "…linux-x86_64.AppImage", "sha256": "…"},
    "linux-x86_64-deb": {"url": "…linux-x86_64.deb", "sha256": "…"},
    "linux-x86_64-tar.gz": {"url": "…linux-x86_64.tar.gz", "sha256": "…"}
  }
}
```

Ключи Linux раздельные по формату пакета (`linux-x86_64-appimage`,
`linux-x86_64-deb`, `linux-x86_64-tar.gz`): один общий ключ приводил к тому,
что `.deb` перезаписывал AppImage в манифесте. Для arm64-сборок —
`linux-aarch64-{appimage,deb,tar.gz}`.

Локально:

```sh
scripts/generate-latest-json.sh dist/release-1.1.5 1.1.5 dist/release-1.1.5/latest.json
```

## 8. Переходный период зеркала

Репозиторий теперь публичный, поэтому отдельное зеркало релизов больше не
обязательно. Установленные сборки 1.1.x и 1.2.0-beta.1 читают старое зеркало
`SCP073-Kain/diagnostics-app-releases`, поэтому:

1. новые сборки по умолчанию смотрят в `SCP073-Kain/diagnostics-app`
   (`UPDATE_RELEASES_OWNER`/`UPDATE_RELEASES_REPO` в
   `lib/services/updater/update_bootstrap.dart`);
2. на время перехода каждый релиз публикуется в оба репозитория: в основном —
   полный релиз, в зеркале — те же assets, но `latest.json` со ссылками на
   зеркало (шаг «Publish to the legacy mirror» в `release.yml`, секрет
   `RELEASES_TOKEN`);
3. зеркало остаётся с README-указателем на основной репозиторий; удалять или
   архивировать его можно только после выхода стабильной 1.2.0, когда все
   обновляемые клиенты уже получили сборку, читающую основной репозиторий.

Стабильная 1.2.0 выпущена (код 18) и опубликована в оба хранилища. Зеркало
пока **не архивировать**: его читают установленные 1.0.x и 1.1.x (включая
реплику `*.debug`), и они уже видят через зеркало 1.2.0. Критерий архива —
уверенность, что активных установок, читающих зеркало, не осталось (журнал
обновлений, опрос пользователей); даже тогда безопаснее оставить зеркало
read-only, чем удалять — оно не мешает и служит историей релизов. Анонимный
лимит GitHub API (60 запросов/час с IP) касается и зеркала: при интенсивном
тестировании клиент может получить 403 — это ожидаемо и не дефект релиза.
