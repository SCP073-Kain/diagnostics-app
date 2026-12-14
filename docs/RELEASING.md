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
   (сейчас выше 12). Это делает «откат на стабильную» обычным обновлением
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
| Все | `SHA256SUMS`; `latest.json` — генерируется `scripts/generate-latest-json.sh` |

Windows и Linux сейчас не выпускаются; их код и job в `release.yml` сохранены.


## Каналы обновлений и теги

| Канал | Тег | GitHub Release | Ветка |
|---|---|---|---|
| Релиз | `vX.Y.Z` | обычный | `main` |
| Бета | `vX.Y.Z-beta.N` | **Pre-release** | `develop` |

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

CI-путь (не используется без секретов): тег с `-beta` в имени на ветке
`develop` — `release.yml` создаст pre-release и приложит ассеты.

### Как выпустить релиз

Локально, по тому же блоку, но без суффикса и без `--prerelease`: релиз
становится `latest` и доступен обоим каналам. Рабочая ветка мержится в `main`
до сборки, тег `vX.Y.Z` ставится на смерженный коммит.

CI-путь (не используется без секретов): `git checkout main && git merge develop`,
тег без суффикса, `git push origin main --tags`.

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

Сборка сейчас не выпускается; для AppImage/`.deb` добавьте соответствующий шаг;
`DesktopUpdateInstaller` уже умеет заменять AppImage на месте и открывать
`.deb` через системный менеджер пакетов.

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
    "macos-aarch64": {"url": "…macos-aarch64.dmg", "sha256": "…"}
  }
}
```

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
