# Сборка беты 2.4.5-beta.2 на macOS / Linux / Android / Windows — памятка для агента

Этот документ — самодостаточная инструкция для агента на другой ОС, чтобы собрать **ровно эту** бету (`2.4.5-beta.2`, versionCode/build `+50`) без догадок и лишних вопросов.

## 1. Где взять исходники и закрытые артефакты

- Публичный репозиторий исходного кода: `https://github.com/SCP073-Kain/diagnostics-app`
- Ветка с этой бетой: **`release/2.4.5-beta.2`** (точный SHA коммита указан в описании GitHub Release и в `README.md` папки `v2.4.5-beta.2/` приватного репозитория беты).
- **Закрытый канал релизов и бинарников:** приватный репозиторий **`SCP073-Kain/diagnostics-app-beta`**, папка **`v2.4.5-beta.2/`** и приватный GitHub Release `v2.4.5-beta.2` (`prerelease=true`). В публичные репозитории (`diagnostics-app`, `diagnostics-app-releases`) тег `v2.4.5-beta.2` и GitHub Release **НЕ пушить и НЕ создавать**: CI `release.yml` специально блокирует бета-теги (`Beta/pre-release versions are private`), а публичный апдейтер не должен видеть бету.
- Ветка `release/2.4.5-beta.2` в публичном репо — **только ветка без тега**: `release.yml` слушает только `push` тегов `v*.*.*` и `workflow_dispatch`, обычный пуш ветки CI-релиз не запускает.

```bash
git clone https://github.com/SCP073-Kain/diagnostics-app.git
cd diagnostics-app
git fetch origin release/2.4.5-beta.2
git checkout release/2.4.5-beta.2
# или после скачивания тега из закрытого репозитория:
git checkout v2.4.5-beta.2
grep -E '^version:' pubspec.yaml   # должно быть: version: 2.4.5-beta.2+50
```

## 2. Тулчейн, который использовался для этой беты

- **Flutter SDK 3.50.3 (stable)**, framework revision `493b58a7f9` (2026-12-10), engine `c2f14115add05f48beb96e5b5fbd13086b6e8dd7`.
- **Dart 3.14.3** (входит в Flutter 3.50.3), DevTools 2.61.0.
- Версия единым источником задаётся в `pubspec.yaml`: `version: 2.4.5-beta.2+50`.
  - `versionName` = `2.4.5-beta.2`, `versionCode` = **50** (последний стабильный `2.4.4` имел код `39`, поэтому бета ложится «вперёд» поверх стабильной установки; при переходе обратно на стабильную после выхода стабильной версии с кодом > 50 — тоже вперёд).
- Обязательные dart-defines для всех сборок:
  `--dart-define=APP_VERSION=2.4.5-beta.2 --dart-define=UPDATE_CHANNEL=beta`
  - Без `APP_VERSION` экран «О тестере» покажет версию `1.0.0`.
  - `UPDATE_CHANNEL=beta` включает приватный канал проверки обновлений. Публичные стабильные сборки работают только на stable.

### Скрипты проекта уже поддерживают бета-канал

`scripts/build-android.sh`, `scripts/build-macos.sh`, `scripts/build-linux.sh` сами читают `VERSION_NAME` из `pubspec.yaml` и передают `APP_VERSION`, а если в окружении задана переменная `UPDATE_CHANNEL=beta`, передают и `--dart-define=UPDATE_CHANNEL=beta`. Поэтому на Unix-системах достаточно:

```bash
flutter pub get
flutter analyze --no-pub     # ожидаем 0 замечаний
export UPDATE_CHANNEL=beta
```

## 3. Сборка по ОС

### macOS (Apple Silicon, целевая — DMG)

Окружение: macOS, Xcode + Command Line Tools, CocoaPods (проверьте `flutter doctor -v`), JDK 17+ и Android SDK platform-tools (для бандла `adb`), Homebrew-пакеты `libimobiledevice` и `libirecovery` (`brew install libimobiledevice libirecovery` — по AGENTS.md установка через brew требует подтверждения пользователя, поэтому проверьте сначала наличие бинарей `which ideviceinfo irecovery`).

- Минимальная цель macOS: **12.0** (`MACOSX_DEPLOYMENT_TARGET = 12.0`).
- App Sandbox для macOS снят в entitlements (коммит `f6f3869`): usbmuxd, mDNS и внешние бинарники `idevice*` работают напрямую. Не включайте Sandbox обратно.
- Команды:

```bash
export UPDATE_CHANNEL=beta
sh scripts/build-macos.sh
# Ожидаемый результат: dist/macos/diagnostics-2.4.5-beta.2-macos-aarch64.dmg (+ SHA256SUMS)
# Бандл собирает и подкладывает device tools через scripts/collect-device-tools.sh
# (adb + ideviceinfo, idevice_id, idevicediagnostics, irecovery + библиотеки libimobiledevice/libirecovery/libusbmuxd/libplist).
```

- Внутренний пакет собирается ad-hoc (пользовательские сборки без Developer ID): при скачивании DMG браузером Gatekeeper может сказать «повреждено» — в посте/инструкции дать команду:
  `xattr -dr com.apple.quarantine "/Applications/phone_intake_flutter.app"` (проверьте реальное имя `.app` внутри DMG через `hdiutil attach` перед публикацией — см. имя CFBundleName).
- Имя DMG должно содержать `macos` и `aarch64` (`diagnostics-2.4.5-beta.2-macos-aarch64.dmg`) — клиент ищет ассеты по токенам в имени.

### Linux x86_64 (AppImage + .deb)

- Сборка строго **на Ubuntu 22.04** (glibc 2.35 — иначе собранное приложение не запустится на системах с более старой glibc), пакеты: clang, cmake, ninja-build, pkg-config, libgtk-3-dev, libayatana-appindicator3-dev (или libappindicator3-dev), xz-utils, zsync, dpkg-dev, ruby/fuse по требованиям `linuxdeploy`. Проверьте `flutter doctor -v` для Linux desktop.
- Для бандла устройств до сборки нужны `libimobiledevice-utils` и `libirecovery-utils` (`ideviceinfo`, `idevice_id`, `idevicediagnostics`, `irecovery` ищутся скриптом в `/usr/bin`), а `adb` лежит в `ANDROID_HOME/platform-tools` (или скачивается скриптом `collect-device-tools.sh`).

```bash
export UPDATE_CHANNEL=beta
sh scripts/build-linux.sh
# Результаты в dist/linux/:
#   diagnostics-2.4.5-beta.2-linux-x86_64.AppImage
#   diagnostics-2.4.5-beta.2-linux-x86_64.deb
# AppImage должен иметь исполняемый бит (0755) при публикации.
```

- Linux-скрипт бандлит инструменты внутрь AppDir (`AppDir/usr/bin/bin/adb`, `idevice…`) и проверяет хеши. udev-правило для доступа к телефонам без root лежит в `packaging/linux/udev/51-diagnostics-app.rules` (если тестировщик подключает Android по USB и видит `no permissions`, нужно установить это правило в `/etc/udev/rules.d/` и перезагрузить udev — укажите это в сопроводительном тексте для Linux).

### Android APK (arm64 release)

- Требуется Android Studio / JDK 17+ и Android SDK (`compileSdk`/`targetSdk` берутся из Flutter — для Flutter 3.50.3 это API 36; скрипт дополнительно ищет `build-tools/36.0.0`). `applicationId` релизной сборки: **`com.example.phone_intake_flutter`**.
- Подпись: только **тем же ключом**, что стоит у тестировщиков. Ключи НЕ хранятся в git — используются из локального `android/keystore.properties` или переменных окружения `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` (см. `AGENTS.md`). Перед выдачей проверьте, что сертификат APK совпадает с предыдущими сборками:

```bash
export UPDATE_CHANNEL=beta
# keystore.properties или ANDROID_KEYSTORE_* должны быть заданы заранее
sh scripts/build-android.sh release
# Результат: dist/android/diagnostics-2.4.5-beta.2-android-arm64.apk
apksigner verify --print-certs dist/android/diagnostics-2.4.5-beta.2-android-arm64.apk
# Проверить versionCode/versionName:
aapt2 dump badging dist/android/diagnostics-2.4.5-beta.2-android-arm64.apk | grep "package:" | head -1
# Ожидается versionCode='50' versionName='2.4.5-beta.2'.
```

- Поверх предыдущей бета/стабильной версии ставится командой `adb install -r -d ...apk` (проверить установку вручную: открыть «О тестере» — версия `2.4.5-beta.2`; подключить телефон и открыть «Устройство»).
- Сборка APK в CI через тег запрещена. В публичном репо CI не трогаем вообще.

### Windows x64 (портативный ZIP + установщик EXE)

Окружение: Visual Studio 2022 с компонентом «Desktop development with C++», Inno Setup 6 (`ISCC.exe`), Git for Windows, Flutter 3.50.3.
Замечание по локальному `flutter` SDK на Windows без прав администратора: при сборке Flutter tool создаёт символические ссылки плагинов; если `mklink` для symlink падает без прав администратора, на нашем рабочем SDK вшит fallback на `mklink /J` (junction). На новой машине с включённым Developer Mode проблема не возникает.

```powershell
flutter pub get
flutter build windows --release `
  --dart-define=APP_VERSION=2.4.5-beta.2 `
  --dart-define=UPDATE_CHANNEL=beta

# Соберите staging-папку (точно такую же структуру ожидает .iss):
$stage = "dist/win-stage/diagnostics-app"
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path "$stage/bin", "$stage/licenses" | Out-Null
Copy-Item "build/windows/x64/runner/Release/*" $stage -Recurse -Force
# Положите adb и его DLL из Android platform-tools:
Copy-Item "$env:ANDROID_HOME/platform-tools/adb.exe",
          "$env:ANDROID_HOME/platform-tools/AdbWinApi.dll",
          "$env:ANDROID_HOME/platform-tools/AdbWinUsbApi.dll" "$stage/bin/"
Copy-Item "packaging/licenses/Apache-2.0.txt" "$stage/licenses/adb-LICENSE-Apache-2.0.txt"
Copy-Item "THIRD_PARTY.md" "$stage/"

# Инсталлятор (в репозитории уже лежит переносимый скрипт без абсолютных путей):
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" packaging\windows\diagnostics-app.iss
# Готовый файл: dist/windows-fix/diagnostics-2.4.5-beta.2-windows-x86_64-setup.exe
```

- `AppId` инсталлятора `{A7E5C3D1-4F2B-4C8E-9A10-2B4C6D8E0F12}` — обновление ставится поверх существующей установки в `%LOCALAPPDATA%\Programs\DiagnosticsApp` без потери данных.
- Если агент запускает собранный exe из терминала, где выставлен `ADB_SERVER_SOCKET`, убедитесь, что приложение запущено с чистой переменной (`Remove-Item Env:\ADB_SERVER_SOCKET` перед запуском — провайдер приложения сам удаляет ключ для дочерних процессов adb, но сторонний `adb` сервер на нестандартном сокете не должен быть запущен до старта).

## 4. Лицензии и бандлы сторонних бинарников

- `adb` — Apache-2.0 (`packaging/licenses/Apache-2.0.txt` кладётся в `licenses/adb-LICENSE-Apache-2.0.txt` рядом с приложением, `THIRD_PARTY.md` кладётся в корень поставки).
- `libimobiledevice` / `libusbmuxd` / `libplist` / `libirecovery` — LGPL-2.1, бандлятся как отдельные исполняемые процессы и разделяемые библиотеки без модификации (таблица лицензий — `docs/LICENSES.md`, `THIRD_PARTY.md`). Скрипты `collect-device-tools.sh` и `build-*.sh` укладывают их и лицензии автоматически — не удаляйте папку `licenses/` из бандла.

## 5. Что вошло в эту бету (краткая памятка для тестировщика и сборщика)

1. Стабильное определение Android на Windows: удаление `ADB_SERVER_SOCKET` из окружения дочерних `adb`, очистка переменных окружения сервера, группировка USB-интерфейсов (`&MI_`), исключение Bluetooth, HONOR VID `0x339b`, статус `authorizing` без ошибочного запуска shell, счётчик подтверждённых устройств, автореконнект.
2. «Диагностика Android» — авто-лечение с шагами и журналом (`android_connection_doctor.dart`, `android_doctor_panel.dart`). Внимание при ручном QA: действие «Перезапустить USB» вызывает системный UAC `pnputil` — на удалённой машине UAC окно подтверждает только человек за компьютером. Не путать со «Сбросить сервер adb».
3. «Мониторинг устройства» — блок на карточке Android (по умолчанию свёрнут — это сделано осознанно, включайте вручную кнопкой): CPU график, ОЗУ/батарея, температуры HAL, топ процессов.
4. GPU: строка «GPU» в «Память и сеть» (`lib/services/device/gpu_provider.dart`). На тестовом HONOR LNA-NX1 (ARM Mali-G610 MC2, `mt6858`, без root) сработал **Perfetto `power/gpu_frequency`** — показывает `Частота GPU: 385 МГц` с пометкой «нагрузка недоступна» и приглушённым источником. На этом ядре нет узла `utilization` в sysfs, поэтому честного % загрузки GPU без root не получить — это задокументированное ограничение, а не баг сборки. `power/gpu_frequency` эмитит события при смене OPP: если частота не меняется, цепочка честно показывает кадры активного приложения из `gfxinfo` или «Недоступно» с причиной.
5. Облегчённое оформление карточек (пользователь утвердил 2026-12-26): зазоры 24 px, padding 24/20 px, радиус 16 px, рамка 1 px (10 %), капсулы только для `USB`/`device`/`Исправна`, компактный баннер статуса и одна иконка обновления справа сверху. Эталон скриншотов 2.4.4 (`docs/regression/ref-2.4.4/`) внутри карточек сознательно отличается. Снимки QA этой беты — `docs/regression/current/qa-2.4.5-beta.2-*.png`.
6. Маскирование приватных данных в журнале `device.log` (SSID, MAC/BSSID, IPv4, IMEI 15 цифр маскируются при записи строки лога; серийник `-s` маскируется как прежде).

## 6. Тесты и известный базлайн на Windows (чтобы агент не пугался лишнего)

- Обязательный базовый гейт перед сборкой: `flutter analyze --no-pub` — **0 замечаний**.
- Проверенный зелёный набор на Windows (277 тестов):

```bash
flutter test --no-pub test/device \
  test/widgets/gpu_row_widget_test.dart \
  test/widgets/hardware_monitor_panel_test.dart \
  test/widgets/android_doctor_panel_test.dart \
  test/widgets/device_section_test.dart \
  test/widgets/device_card_test.dart \
  test/widgets/info_alignment_test.dart \
  test/ui/device_matrix_test.dart
```

- На чистом `main` 2.4.4 на Windows известны предсуществующие падения полного `flutter test` в `desktop_update_installer_test.dart` (4 теста) и `app_drawer_test` (`the last visited section reopens on launch`) — они не связаны с этой бетой.
- `test/device_layout_golden_test.dart` пропускает пиксельные сравнения на не-macOS платформах. Если на macOS эти эталоны падают ровно внутри карточек из-за нового согласованного оформления — перегенерируйте golden-снимки **на macOS** (`flutter test test/device_layout_golden_test.dart --update-goldens`) отдельным осознанным коммитом и приложите дифф для проверки владельцу. Не перезаписывайте эталоны 2.4.4 вслепую.

## 7. Куда сдавать собранные файлы для закрытого канала

Собранные файлы для других ОС складываются в ту же закрытую папку приватного репозитория `SCP073-Kain/diagnostics-app-beta` в каталог **`v2.4.5-beta.2/`** (и/или ассетами в приватный GitHub Release `v2.4.5-beta.2` того же приватного репозитория) с обновлением `SHA256SUMS.txt` и таблицы файлов в `v2.4.5-beta.2/README.md`. Публичные репозитории и публичный Google Drive-бэкап для закрытых бет **не используются**.
