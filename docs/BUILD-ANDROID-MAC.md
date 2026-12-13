# Сборка APK на MacBook Pro (Apple Silicon)

Инструкция для локальной сборки Android-версии на M1/M2 с 8 ГБ ОЗУ.

## 1. Окружение

```sh
export ANDROID_HOME="$HOME/Library/Android/sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/36.0.0:$PATH"
```

Проверка:

```sh
java -version          # openjdk 25 из Android Studio (JBR)
adb version
flutter doctor
```

`scripts/build-android.sh` выставляет всё это сам, если `JAVA_HOME` не задан.

## 2. Компоненты SDK

Нужны (уже установлены на этой машине):

| Компонент | Версия |
|---|---|
| platforms | android-36 |
| build-tools | 36.0.0 (`aapt2`, `apksigner`) |
| platform-tools | `adb` |
| NDK | 28.2.13676358 |

Лицензии:

```sh
sdkmanager --licenses
```

## 3. Keystore для release

Один раз на проект, **вне репозитория**:

```sh
mkdir -p ~/.android-keys
"$JAVA_HOME/bin/keytool" -genkeypair -v \
  -keystore ~/.android-keys/diagnostics-release.jks \
  -alias diagnostics -keyalg RSA -keysize 4096 -validity 10000 \
  -storepass '<пароль>' -keypass '<пароль>' \
  -dname "CN=Diagnostics App, OU=Mobile, O=Diagnostics, L=Moscow, ST=Moscow, C=RU"
```

Затем `android/keystore.properties` (в `.gitignore`):

```properties
storeFile=/Users/<you>/.android-keys/diagnostics-release.jks
storePassword=<пароль>
keyAlias=diagnostics
keyPassword=<пароль>
```

> **Бэкап обязателен.** Потеря keystore делает невозможным обновление уже
> установленных копий: Android отвергает APK с другой подписью
> (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`). Сохраните `.jks` и пароль в
> менеджере паролей и на офлайн-носителе.

## 4. Сборка

```sh
scripts/build-android.sh            # debug + release
scripts/build-android.sh release    # только release
```

Артефакты: `dist/android/diagnostics-<version>-<mode>.apk`.

Скрипт печатает `versionName`, `versionCode`, результат `apksigner verify` и
SHA-256.

## 5. Установка и проверка обновления

```sh
# физический телефон по USB или arm64-эмулятор
adb install -r -t dist/android/diagnostics-<version>-release.apk
adb shell dumpsys package com.example.phone_intake_flutter | grep versionName

# выпустить версию с бо́льшим versionCode (pubspec: 1.1.5+10) и повторить
adb install -r -t dist/android/diagnostics-<version>-release.apk
```

Подпись должна совпадать, иначе установка поверх не пройдёт.

## 6. Типичные ошибки

| Ошибка | Причина и решение |
|---|---|
| `Unable to locate a Java Runtime` | не задан `JAVA_HOME`; используйте JBR из Android Studio |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | установлена сборка с другой подписью (обычно debug). Удалите её: `adb uninstall <package>` (данные пропадут) |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | `versionCode` не вырос; увеличьте `+N` в `pubspec.yaml` |
| «Пакет недействителен (например, повреждён)» | общее сообщение системы для любой неудачной установки, чаще всего это тот же `INSTALL_FAILED_VERSION_DOWNGRADE`; проверьте `adb install -r` и `versionCode` |
| `sdkmanager` ругается на лицензии | `sdkmanager --licenses` |
| Gradle падает по памяти | в `android/gradle.properties` уже стоит `-Xmx2g`; закройте эмулятор перед сборкой |
| `apksigner` не найден | добавьте `$ANDROID_HOME/build-tools/36.0.0` в `PATH` |
| Медленный эмулятор / ANR | на 8 ГБ ОЗУ не держите одновременно Android Studio, эмулятор и Gradle |

## 7. Эмулятор на Apple Silicon

Используйте только **arm64-v8a** образы:

```sh
$ANDROID_HOME/emulator/emulator -avd Medium_Phone_API_37.0 \
  -no-snapshot-save -no-boot-anim -gpu swiftshader_indirect
adb wait-for-device
adb shell getprop sys.boot_completed   # должно быть 1
```

x86-образы на M1 не запускаются.
