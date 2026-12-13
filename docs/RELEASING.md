# Выпуск релизов

Релизы собираются **локально** скриптами `scripts/build-android.sh` и
`scripts/build-macos.sh` и публикуются в зеркало вручную через `gh` (раздел
«Ручная публикация»). Workflow `release.yml` требует секретов подписи, которые
сейчас не настроены, поэтому без них его запускать не нужно — он соберёт
неподписанный APK, который не установится поверх выпущенных версий.

Единый источник версии — `pubspec.yaml` (`version: X.Y.Z+BUILD`); тег должен
совпадать с `versionName`.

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

Приложение читает публичное зеркало через GitHub REST API:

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

### Ручная публикация (текущий путь)

Нужен `gh auth login` с правом на зеркало. Артефакты обоих платформ собираются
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
gh release create v1.2.0-beta.1 dist/release-1.2.0-beta.1/*.apk \
  dist/release-1.2.0-beta.1/*.dmg dist/release-1.2.0-beta.1/latest.json \
  dist/release-1.2.0-beta.1/SHA256SUMS \
  --repo SCP073-Kain/diagnostics-app-releases --target main \
  --title v1.2.0-beta.1 --notes-file notes.md --prerelease --latest=false
```

`--notes-file` — тот же текст, что раздел CHANGELOG данной версии: он
показывается в диалоге обновления и в зеркале, куда читатели без доступа к
исходному репозиторию приходят за описанием изменений.

CI-путь (`release.yml`) требует секретов `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` и
`RELEASES_TOKEN`; пока они не настроены, он не используется.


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
version: 1.2.0+12   # versionName+versionCode
```

`versionCode` обязан строго расти. Тег должен совпадать с `versionName`
(`v1.2.0` ↔ `1.2.0`).

### Переход бета → релиз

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

Клиент читает релизы через GitHub Releases API публичного зеркала.
`latest.json` публикуется тем же релизом для старых клиентов (1.0.x) и ручной
проверки и генерируется перед публикацией:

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

## 8. Приватный репозиторий

Если репозиторий приватный, `latest.json` и артефакты недоступны без токена.
Варианты:

1. публичный репозиторий-зеркало только для релизов;
2. GitHub-токен с правами `contents: read` в настройках приложения
   (не в коде!);
3. сделать репозиторий публичным.

Текущая сборка читает публичное зеркало через GitHub Releases API; владелец и
репозиторий задаются при сборке (`--dart-define=UPDATE_RELEASES_OWNER=…`,
`--dart-define=UPDATE_RELEASES_REPO=…`) и по умолчанию указывают на
`SCP073-Kain/diagnostics-app-releases`.
