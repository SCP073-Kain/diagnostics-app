# Сторонние компоненты (THIRD_PARTY)

Черновик аудита лицензий относительно модели распространения приложения:
**бесплатно, исходники открыты (MIT)** — см. `LICENSE`. Аудит обновляется
перед каждым этапом, который добавляет внешние компоненты; финальная
версия — обязательный артефакт релиза (этап H).

## Принципы

1. Компоненты **LGPL** (libimobiledevice-стек) используются **только как
   отдельные неизменённые процессы** — без линковки в наш код. Это
   позволяет распространять их в составе приложения при любой модели,
   при условии доступности исходников и текстов лицензий.
2. Компоненты **GPL** в приложение не попадают (pymobiledevice3 отклонён
   именно по этой причине — решение зафиксировано в плане «Навигация,
   Устройство, Прошивка», 2026-12-18).
3. Каждая внешняя утилита поставляется с текстом её лицензии в
   `bundle/licenses/` (скрипт сборки копирует; этап H).

## Внешние бинарники

| Компонент | Назначение | Лицензия | Способ встраивания |
|---|---|---|---|
| adb (Android platform-tools) | обнаружение и статистика Android | Apache-2.0 | бинарь в bundle (решение пользователя 2026-12-18: «встраивай»), sha256 при сборке |
| ideviceinfo, idevice_id (libimobiledevice) | lockdown-данные iPhone | LGPL-2.1 | отдельные процессы из bundle; исходники + лицензия прилагаются |
| idevicediagnostics (libimobiledevice) | батарея/диагностика iPhone | LGPL-2.1 | отдельные процессы из bundle |
| irecovery (libirecovery) | Recovery/DFU | LGPL-2.1 | отдельные процессы из bundle |
| idevicerestore (этап F) | прошивка iPhone | LGPL-2.1 | отдельный процесс из bundle |

На Linux те же компоненты берутся иначе (`scripts/collect-device-tools.sh`,
ветка linux): adb — из официального
`platform-tools-latest-linux.zip` (dl.google.com, sha256 зафиксирован в
`device-tools.sha256`, лицензии Apache-2.0 поставляются в zip);
idevice-утилиты (`ideviceinfo`, `idevice_id`, `idevicediagnostics`,
`irecovery`) — из apt-пакетов дистрибутива
`libimobiledevice-utils` / `libirecovery-utils` с их `copyright`-файлами
в `licenses/` (те же LGPL-2.1, отдельные процессы).

Версии бинарников фиксируются в скриптах сборки (этап H); обновления —
только осознанной правкой версии с повторной проверкой форматов вывода
(протокол Apple закрытый, отказ функции на новой iOS не должен ломать
приложение).

## Пакеты pub

Автоматический аудит `scripts/third-party-audit.sh` по `pubspec.lock` (113 пакетов + пакеты Flutter SDK): **GPL не обнаружен, 0 нераспознанных
лицензий**. Ниже — прямые зависимости и наиболее значимые транзитивные;
полный список воспроизводится командой скрипта.

| Пакет (прямой) | Версия | Лицензия |
|---|---|---|
| cupertino_ui | 1.1.8 | BSD-3-Clause |
| file_picker | 13.6.1 | MIT |
| flutter_displaymode | 0.7.0 | MIT |
| intl | 0.20.3 | BSD-3-Clause |
| liquid_glass_widgets | 1.27.0 | MIT |
| material_ui | 1.13.0 | BSD-3-Clause |
| pdf | 3.13.1 | Apache-2.0 |
| printing | 5.15.1 | Apache-2.0 |
| shared_preferences | 2.5.6 | BSD-3-Clause |
| url_launcher | 6.3.3 | BSD-3-Clause |

Полный вывод аудита (все 113 пакетов):

| Пакет | Версия | Лицензия |
|---|---|---|
| android_file_picker | 2.4.0 | MIT |
| archive | 4.7.1 | MIT |
| args | 2.7.0 | BSD-3-Clause |
| async | 2.13.1 | BSD-3-Clause |
| barcode | 2.2.9 | Apache-2.0 |
| bidi | 2.0.13 | MIT |
| boolean_selector | 2.1.2 | BSD-3-Clause |
| characters | 1.4.1 | BSD-3-Clause |
| clock | 1.1.3 | Apache-2.0 |
| code_assets | 2.2.0 | BSD-3-Clause |
| collection | 1.19.1 | BSD-3-Clause |
| cross_file | 0.3.5+5 | BSD-3-Clause |
| crypto | 3.0.8 | BSD-3-Clause |
| cupertino_ui | 1.1.8 | BSD-3-Clause |
| dbus | 0.8.1 | MPL-2.0 |
| fake_async | 1.3.3 | Apache-2.0 |
| ffi | 2.2.0 | BSD-3-Clause |
| ffi_leak_tracker | 0.1.2 | BSD-3-Clause |
| file | 7.0.1 | BSD-3-Clause |
| file_picker | 13.6.1 | MIT |
| file_picker_darwin | 2.7.0 | MIT |
| file_picker_linux | 2.1.0 | MIT |
| file_picker_platform_interface | 4.5.0 | MIT |
| file_picker_web | 4.3.0 | MIT |
| flutter | 0.0.0 | BSD-3 (Flutter SDK) |
| flutter_displaymode | 0.7.0 | MIT |
| flutter_driver | 0.0.0 | BSD-3 (Flutter SDK) |
| flutter_lints | 4.0.0 | BSD-3-Clause |
| flutter_localizations | 0.0.0 | BSD-3 (Flutter SDK) |
| flutter_test | 0.0.0 | BSD-3 (Flutter SDK) |
| flutter_web_plugins | 0.0.0 | BSD-3 (Flutter SDK) |
| fuchsia_remote_debug_protocol | 0.0.0 | BSD-3 (Flutter SDK) |
| hooks | 2.2.0 | BSD-3-Clause |
| http | 1.6.0 | BSD-3-Clause |
| http_parser | 4.1.2 | BSD-3-Clause |
| image | 4.13.1 | MIT |
| integration_test | 0.0.0 | BSD-3 (Flutter SDK) |
| intl | 0.20.3 | BSD-3-Clause |
| jni | 1.2.1 | BSD-3-Clause |
| jni_flutter | 1.1.0 | BSD-3-Clause |
| jni_util | 1.0.0 | BSD-3-Clause |
| json_annotation | 4.12.0 | BSD-3-Clause |
| leak_tracker | 11.0.2 | BSD-3-Clause |
| leak_tracker_flutter_testing | 3.0.10 | BSD-3-Clause |
| leak_tracker_testing | 3.0.2 | BSD-3-Clause |
| lints | 4.0.0 | BSD-3-Clause |
| liquid_glass_widgets | 1.27.0 | MIT |
| listen | 1.0.1 | BSD-3-Clause |
| logging | 1.3.0 | BSD-3-Clause |
| matcher | 0.12.20 | BSD-3-Clause |
| material_color_utilities | 0.13.0 | Apache-2.0 |
| material_ui | 1.13.0 | BSD-3-Clause |
| meta | 1.19.0 | BSD-3-Clause |
| objective_c | 9.6.4 | BSD-3-Clause |
| package_config | 3.0.0 | BSD-3-Clause |
| path | 1.9.1 | BSD-3-Clause |
| path_parsing | 1.1.0 | MIT |
| path_provider | 2.1.6 | BSD-3-Clause |
| path_provider_android | 2.3.1 | BSD-3-Clause |
| path_provider_foundation | 2.6.0 | BSD-3-Clause |
| path_provider_linux | 2.2.2 | BSD-3-Clause |
| path_provider_platform_interface | 2.1.3 | BSD-3-Clause |
| path_provider_windows | 2.3.0 | BSD-3-Clause |
| pdf | 3.13.1 | Apache-2.0 |
| pdf_widget_wrapper | 1.0.4 | Apache-2.0 |
| petitparser | 7.3.0 | MIT |
| platform | 3.2.0 | BSD-3-Clause |
| plugin_platform_interface | 2.1.8 | BSD-3-Clause |
| posix | 6.5.4 | MIT |
| printing | 5.15.1 | Apache-2.0 |
| process | 5.0.6 | BSD-3-Clause |
| pub_semver | 2.2.1 | BSD-3-Clause |
| qr | 3.0.3 | BSD-3-Clause |
| record_use | 1.1.1 | BSD-3-Clause |
| screen_retriever | 0.2.2 | MIT |
| screen_retriever_linux | 0.2.2 | MIT |
| screen_retriever_macos | 0.2.2 | MIT |
| screen_retriever_platform_interface | 0.2.2 | MIT |
| screen_retriever_windows | 0.2.2 | MIT |
| shared_preferences | 2.5.6 | BSD-3-Clause |
| shared_preferences_android | 2.5.5 | BSD-3-Clause |
| shared_preferences_foundation | 2.6.2 | BSD-3-Clause |
| shared_preferences_linux | 2.4.1 | BSD-3-Clause |
| shared_preferences_platform_interface | 2.4.2 | BSD-3-Clause |
| shared_preferences_web | 2.4.3 | BSD-3-Clause |
| shared_preferences_windows | 2.4.1 | BSD-3-Clause |
| sky_engine | 0.0.0 | BSD-3 (Flutter SDK) |
| source_span | 1.10.2 | BSD-3-Clause |
| stack_trace | 1.12.2 | BSD-3-Clause |
| stream_channel | 2.1.4 | BSD-3-Clause |
| string_scanner | 1.4.1 | BSD-3-Clause |
| sync_http | 0.3.2 | BSD-3-Clause |
| term_glyph | 1.2.2 | BSD-3-Clause |
| test_api | 0.7.14 | BSD-3-Clause |
| typed_data | 1.4.0 | BSD-3-Clause |
| url_launcher | 6.3.3 | BSD-3-Clause |
| url_launcher_android | 6.3.35 | BSD-3-Clause |
| url_launcher_ios | 6.4.2 | BSD-3-Clause |
| url_launcher_linux | 3.2.3 | BSD-3-Clause |
| url_launcher_macos | 3.2.6 | BSD-3-Clause |
| url_launcher_platform_interface | 2.3.2 | BSD-3-Clause |
| url_launcher_web | 2.4.3 | BSD-3-Clause |
| url_launcher_windows | 3.1.7 | BSD-3-Clause |
| vector_math | 2.4.3 | BSD-3-Clause |
| vm_service | 15.4.0 | BSD-3-Clause |
| web | 1.1.2 | BSD-3-Clause |
| webdriver | 3.2.0 | Apache-2.0 |
| win32 | 6.4.0 | BSD-3-Clause |
| window_manager | 0.4.3 | MIT |
| windows_file_picker | 2.2.0 | MIT |
| xdg_directories | 1.1.0 | BSD-3-Clause |
| xml | 7.2.0 | MIT |
| yaml | 3.1.4 | MIT |

## Шрифты

Noto Sans (Regular/Bold) — SIL Open Font License 1.1
(`assets/fonts/OFL.txt`).
