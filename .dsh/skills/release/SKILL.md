---
name: release
description: "Релиз приложения: сверка versionCode с опубликованными релизами обоих хранилищ, сборка артефактов, контрольные суммы, latest.json, preflight и черновик релиза. Публикация — только после явного подтверждения пользователя."
whenToUse: "Когда нужно выпустить новый релиз или бету: проверить версию, собрать и проверить артефакты, подготовить черновик релиза на GitHub."
---

# Релиз

Полный контекст — `docs/RELEASING.md` (схема versionCode, каналы, зеркало).
Единственный источник версии — `pubspec.yaml` (`version: X.Y.Z+BUILD`).
Тег обязан совпадать с `versionName` (`v1.2.0` ↔ `1.2.0`).

Главное правило: **публикация — только после явного подтверждения
пользователя**. До подтверждения работа останавливается на черновике.

## 1. Сверка версии

```sh
grep -E '^version:' pubspec.yaml                      # текущие versionName+versionCode
gh release list --repo SCP073-Kain/diagnostics-app --limit 30
gh release list --repo SCP073-Kain/diagnostics-app-releases --limit 30
```

* `versionCode` — глобальный монотонный счётчик для обоих хранилищ: новый код
  обязан быть **строго больше** максимума среди опубликованных тегов
  (после 1.2.0 — больше 18). Это касается и беты нового цикла
  (`1.3.0-beta.1` стартует с кодом выше `1.2.0+18`).
* Бета (`X.Y.Z-beta.N`) — из рабочей ветки от `main`; стабильный релиз — из
  `main` (ветку сначала мержат).
* Убедитесь, что в `CHANGELOG.md` есть раздел этой версии — он станет
  `--notes-file`.

## 2. Проверки кода перед сборкой

```sh
flutter analyze   # 0 замечаний
flutter test      # все зелёные
```

## 3. Сборка артефактов

```sh
export ANDROID_HOME="$HOME/Library/Android/sdk"
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
scripts/build-android.sh release
scripts/build-macos.sh
```

* Подпись Android — из `android/keystore.properties` (git-ignored) или
  `ANDROID_KEYSTORE_*`; отладочная подпись обновление не поставит.
* Имена файлов фиксированы (клиент ищет ассет по токенам):
  `diagnostics-<v>-android-arm64.apk`, `diagnostics-<v>-macos-aarch64.dmg`.
* Долгие сборки — в фоне, лог в `logs/`, после проверки останавливать.

## 4. Папка релиза, контрольные суммы, latest.json

```sh
V=1.2.1                       # versionName без префикса v
mkdir -p "dist/release-$V"
cp dist/android/diagnostics-$V-android-arm64.apk \
   dist/macos/diagnostics-$V-macos-aarch64.dmg "dist/release-$V/"
# notes.md — скопированный раздел CHANGELOG этой версии
scripts/generate-latest-json.sh "dist/release-$V" "$V" \
  "dist/release-$V/latest.json" notes.md
( cd "dist/release-$V" && shasum -a 256 *.apk *.dmg > SHA256SUMS )
```

Для зеркала `latest.json` генерируется отдельно со ссылками на зеркало:

```sh
RELEASE_REPO=SCP073-Kain/diagnostics-app-releases \
scripts/generate-latest-json.sh "dist/release-$V" "$V" \
  "dist/release-$V/latest-mirror.json" notes.md
```

## 5. Preflight

```sh
scripts/release-preflight.sh "dist/release-$V" --published
```

`--published` скачивает последний стабильный APK с зеркала и сверяет
versionCode и подпись — запускать именно с ним. Расхождение версии,
versionCode, имён ассетов или `latest.json` — остановка и разбор, не публикация.

## 6. Черновик релиза (без публикации)

Тег ставится при публикации, поэтому `--target` не нужен (он принимает только
имя ветки, не sha):

```sh
gh release create "v$V" --draft \
  --repo SCP073-Kain/diagnostics-app \
  --title "v$V" --notes-file notes.md \
  dist/release-$V/*.apk dist/release-$V/*.dmg \
  dist/release-$V/latest.json dist/release-$V/SHA256SUMS
```

Черновик клиент не видит (`releases/latest` пропускает черновики и
пререлизы) — это безопасная точка остановки.

**С 2026-12-21 беты на GitHub не публикуются** (приватный бета-канал):
бета распространяется закрытым постом Boosty + файлом на Google Диске
(README по версиям + SHA256SUMS). В GitHub Releases обоих репозиториев —
только stable. Устаревший путь «бета через `--prerelease --latest=false`»
не использовать.

Черновик в зеркале создаётся той же командой с
`--repo SCP073-Kain/diagnostics-app-releases` и `latest-mirror.json`.
Зеркало публикуем в переходный период всегда; не архивировать его.

## 7. Публикация — только по подтверждению

Прежде чем публиковать, покажите пользователю сводку и спросите явно:
versionName/versionCode, оба артефакта с размерами и SHA-256, результат
preflight, в какие хранилища и как (релиз/бета). Публиковать без ответа
запрещено. После подтверждения:

```sh
git tag "v$V" && git push origin "v$V"     # или тег поставит gh при публикации
gh release edit "v$V" --repo SCP073-Kain/diagnostics-app --draft=false
gh release edit "v$V" --repo SCP073-Kain/diagnostics-app-releases --draft=false
```

Проверка после публикации: `gh release view "v$V"` в обоих хранилищах,
`releases/latest` показывает новый релиз, ассеты на месте.

## 8. Приватный бета-канал и снятие пререлиза

* Бета = папка на Google Диске по версиям (APK/DMG + SHA256SUMS + README)
  и закрытый пост Boosty («База»+); навыки `google-drive-backup-upload-cua`
  и `boosty-page-settings-cua`. Публичный GitHub — только stable.
* Если бета ошибочно попала в GitHub (пререлиз виден клиентам) — снять
  по подтверждению пользователя в **обоих** репозиториях:

```sh
gh release delete "v$V" --repo SCP073-Kain/diagnostics-app --yes --cleanup-tag
gh release delete "v$V" --repo SCP073-Kain/diagnostics-app-releases --yes --cleanup-tag
```

* После снятия сверить: `releases/latest` обоих репозиториев показывает
  предыдущий stable, `latest.json` не ссылается на удалённую версию.
* Если ветка `main` осталась на коммите снятого релиза — вернуть её на
  последний stable-коммит (force-push **только** по явному подтверждению
  пользователя).

## Не делать

* не публиковать релиз, не прошедший preflight, и не опускать versionCode;
* не менять диагностику, скоринг и формат экспорта в рамках релизной задачи;
* не коммитить keystore и секреты; они живут в GitHub Secrets / `~/.android-keys`;
* не удалять и не архивировать зеркало без отдельного решения пользователя.
