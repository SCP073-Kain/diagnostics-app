---
name: android-device-check
description: "Проверка Android-устройства и установленного приложения по adb: модель, версия Android, установленная версия и versionCode, логи установки, ожидаемые ошибки (INSTALL_FAILED_VERSION_DOWNGRADE). Строго без adb uninstall без подтверждения."
whenToUse: "Когда нужно проверить, что стоит на подключённом Android-устройстве: версия приложения и versionCode, свежесть сборки, почему установка не проходит или проходит — до релиза и проверки автообновления."
---

# Проверка Android-устройства

Диагностика устройства по adb **только на чтение и установку**. Главные
правила:

* **`adb uninstall` и любой другой способ удаления пакета — только после
  явного подтверждения пользователя.** Это относится и к
  `adb shell pm uninstall`, и к `pm uninstall -k`, и к `pm clear`
  (стирает данные). Без подтверждения — не вызывать ни при каких ошибках
  установки.
* Не использовать флаг `adb install -d` (разрешает даунгрейд) — он маскирует
  ошибку, которую мы проверяем.
* Установка разрешена: `adb install -r` (тот же или больший versionCode),
  включая переустановку стянутого с устройства APK — данные пользователя
  при этом сохраняются (`firstInstallTime` не меняется).

## 1. Устройство

adb не в PATH — брать из SDK (как в `AGENTS.md`):

```sh
export ADB="$HOME/Library/Android/sdk/platform-tools/adb"
"$ADB" devices -l                       # серийный номер, модель, transport
for p in ro.product.brand ro.product.model ro.build.version.release \
         ro.build.version.sdk ro.build.version.emui ro.product.cpu.abilist; do
  "$ADB" -s <serial> shell getprop "$p"
done
```

`ro.build.version.emui` на Huawei/HONOR показывает сборку MagicOS.
Запоминайте серийник и передавайте `-s` во все последующие команды, если
устройств больше одного.

## 2. Установленное приложение

`applicationId` — `android/app/build.gradle.kts`; при `APP_ID_SUFFIX` на
устройстве может лежать пакет с суффиксом (`.debug`, `.stg`) — проверить
варианты. Сверять с `pubspec.yaml` (`version: X.Y.Z+BUILD`):

```sh
P=com.example.phone_intake_flutter      # applicationId из build.gradle.kts
"$ADB" -s <serial> shell dumpsys package "$P" \
  | grep -E "versionCode=|versionName=|firstInstallTime|lastUpdateTime|minSdk|targetSdk"
"$ADB" -s <serial> shell dumpsys package "$P" \
  | grep -E "installerPackageName"      # кто ставил
"$ADB" -s <serial> shell pm path "$P"   # путь к base.apk
```

* `versionCode`/`versionName` должны совпадать с `pubspec.yaml`
  (например, `1.2.0+18` → `versionCode=18 versionName=1.2.0`).
* `firstInstallTime` — точка отсчёта данных пользователя; он **не должен
  меняться** после ваших проверок. Если изменился — данные стёрты, стоп.
* Отладочные APK (`APP_ID_SUFFIX=.debug`) ставятся рядом с релизным пакетом,
  а не вместо него — не путать.

## 3. Локальные APK: карта versionCode

Пробежать все APK в `dist/` и `build/app/outputs`, чтобы понять, что можно
ставить:

```sh
AAPT2="$HOME/Library/Android/sdk/build-tools/36.0.0/aapt2"
find dist build/app/outputs -name '*.apk' | while read apk; do
  echo "$("$AAPT2" dump badging "$apk" | grep -oE "versionCode='[0-9]+'" | head -1)  $apk"
done | sort
```

* Установку пройдут только APK с versionCode **≥** установленного.
* APK ниже — материал для проверки даунгрейда (шаг 5).
* Если локального APK ≥ установленного нет и сборка нужна — собрать
  `scripts/build-android.sh release`; сборка может быть сломана на рабочей
  ветке (смотреть лог `logs/build-release.log`), тогда успешный путь
  проверяют переустановкой APK, стянутого с устройства:

```sh
"$ADB" -s <serial> pull "$("$ADB" -s <serial> shell pm path "$P" \
  | sed 's/package://' | head -1)" dist/ota-diag/installed-<ver>.apk
```

## 4. Логи установки

На Huawei/HONOR (MagicOS) **logcat практически молчит**: буферы 256 KiB,
events пуст, строки PackageInstaller не доходят. Единственный надёжный лог
установки — **stderr `adb install`**. Захват logcat вокруг установки можно
попробовать, но не считать его отсутствие ошибкой:

```sh
"$ADB" -s <serial> logcat -c 2>/dev/null
"$ADB" -s <serial> install -r path/to.apk 2>&1   # главный источник
"$ADB" -s <serial> logcat -d 2>/dev/null | grep -i packageinstaller
```

## 5. Ожидаемые ошибки (проверяются установкой, без удаления)

Даунгрейд — воспроизводится безопасно: установка APK с меньшим versionCode
просто отклоняется, ничего не меняется:

```
Failure [INSTALL_FAILED_VERSION_DOWNGRADE: Downgrade detected:
Update version code 15 is older than current 18]
```

Другие ожидаемые ошибки и их смысл:

| Ошибка | Причина | Что делать |
|---|---|---|
| `INSTALL_FAILED_VERSION_DOWNGRADE` | APK старее установленного | норма; сборка/релиз не готов к установке |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | подпись APK не совпадает с установленной | остановка и разбор, **не** uninstall без подтверждения |
| `INSTALL_PARSE_FAILED_NO_CERTIFICATES` / недействительная подпись | релизная подпись не подхватилась (`keystore.properties`/`ANDROID_KEYSTORE_*`) | пересборка с правильной подписью |
| `INSTALL_FAILED_INSUFFICIENT_STORAGE` | нет места на устройстве | отчёт пользователю |

Успешный путь — `adb install -r` APK с тем же versionCode, что установлен:
```
Performing Streamed Install
Success
```
после этого сверить, что `versionCode`, `firstInstallTime` и подпись в
`dumpsys package` не изменились кроме ожидаемого `lastUpdateTime`.

## 6. Отчёт

Свести результаты в компактный отчёт (устройство, установленная версия и
versionCode, сверка с `pubspec.yaml`, карта versionCode, проведённые
установки с выводом, найденные ошибки) и сохранить как проектный документ —
он нужен сверке релиза (см. навык `release`, шаг 1).

**Маскирование в отчётах и документах**: серийный номер, IMEI/MEID, MAC и
UDID — идентификаторы пользователя; в файлы проекта, чаты и память они не
попадают. В отчёте пишите первые 3 символа + `***` (например `AE3***`),
полный серийник используйте только в командах `adb -s <serial>` в терминале.
(Индекс поисковика по сессиям хранит сырой текст — замаскируйте до записи.)

## Не делать

* `adb uninstall` / `pm uninstall` / `pm clear` — только с явным
  подтверждением пользователя;
* `adb install -d` (даунгрейд), `adb install --bypass-low-target-sdk-block`
  и прочие обходные флаги без отдельной задачи;
* любые действия с данными пользователя (очистка, сброс);
* правки `pubspec.yaml`/`build.gradle.kts` ради «починить» установку —
  versionCode меняется только задачей релиза (см. `AGENTS.md`).
