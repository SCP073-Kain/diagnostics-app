# Стек устройств («Устройство», «Прошивка»)

Архитектура чтения данных с подключённых Android/iPhone (этапы C–F).
Код: `lib/services/device/`, модель: `lib/models/device.dart`.

## Единая модель

UI получает `DeviceIdentity` {platform, mode, state, model, osVersion, id,
connection, issue} и `DeviceStats` (батарея, ОЗУ, хранилище, Wi-Fi, аптайм…).
Иконки, цвета и доступные разделы выбираются только по этой модели;
недоступное поле = `null` («недоступно»), никогда не ноль.

## Каналы обнаружения (событийные, без постоянного опроса)

| Платформа | Канал | Что даёт |
|---|---|---|
| Android | `adb track-devices` (TCP 127.0.0.1:5037) | события подключения/отключения, статусы device / unauthorized / offline / no permissions |
| iPhone (normal) | usbmuxd `Listen` (Unix-сокет / TCP 27015) | Attached/Detached, UDID, USB vs Wi-Fi |
| iPhone (Recovery/DFU) | USB PID + `irecovery -q` | режим, модель, ECID |

Опрос раз в 4 секунды — **только запасной канал** (USB-перечисление
system_profiler/lsusb/PowerShell + irecovery), и он работает лишь пока
открыт раздел «Устройство» (`DeviceSectionScope`).

## Правила классификации

- «Не Apple» ≠ «Android»: каждый вендор — свой VID (`usb_ids.dart`).
- Apple VID сам по себе не делает устройство iPhone: клавиатуры/Mac в DFU
  отфильтровываются; нужно подтверждение usbmuxd, Recovery/DFU PID
  (0x1227 DFU, 0x1281–1283 Recovery) или ответ irecovery.
- Серийники/UDID/ECID маскируются в логах (`DeviceIdentity.maskId`).

## Провайдеры данных

- `AndroidDeviceProvider`: getprop, dumpsys battery, /proc/meminfo, df -h,
  dumpsys wifi, /proc/uptime — парсеры устойчивы к вендорам, тесты на
  сохранённых образцах (`test/device/fixtures/`).
- `IosDeviceProvider`: lockdown через внешние `ideviceinfo`
  (LGPL-2.1, отдельные процессы — `THIRD_PARTY.md`); батарея из домена
  `com.apple.mobile.battery`; ProductType гуманизируется. Поля, которых
  нет в базовом lockdown (циклы, температура, ОЗУ, хранилище, аптайм) —
  «недоступно»; iOS 17+ туннель не требуется.

## Прошивка iPhone

`RestoreController` + внешний `idevicerestore`: запрос подписанной версии
(`--latest`), «обновить/стереть» (стирание — только после явного
подтверждения), монотонный прогресс по этапам, раскрываемый журнал,
отмена — только до начала записи в устройство, при критическом этапе —
предупреждение при закрытии (`WindowCloseGuard`, десктоп). Ошибки
маппируются на понятные сообщения (отказ подписания, потеря USB, сеть).

## Бинари в bundle

Решение 2026-12-18: adb и idevice-утилиты **встраиваются** в приложение
(запуск бинарей из bundle надёжнее: путь не зависит от установленных
в системе инструментов, а раньше ещё и sandbox macOS запрещал spawn
извне контейнера — песочница снята 2026-12-22, см. entitlements).
`scripts/collect-device-tools.sh` собирает их в
`build/device-tools/<os>/bin` c SHA256SUMS; `scripts/build-macos.sh`
кладёт их в `Contents/Resources/bin` + лицензии в
`Contents/Resources/licenses`. Резолвер ищет bundle-first
(`binary_lookup.dart`), PATH — fallback для dev-запусков.

На Linux резолвер ищет `<каталог исполняемого файла>/bin/<имя>`
(`binary_lookup.dart:23`, `candidates.add('$exeDir/bin/$name')`), поэтому
`scripts/build-linux.sh` кладёт инструменты в `bundle/bin/` рядом с
`phone_intake_flutter`. Раскладка в собранных форматах:

* tar.gz / bundle: `bundle/phone_intake_flutter`, `bundle/bin/adb`,
  `bundle/bin/ideviceinfo`, … лицензии — `bundle/licenses/`;
* AppImage (AppDir): `usr/bin/phone_intake_flutter`,
  `usr/bin/bin/adb` — то же правило `<exeDir>/bin/`;
* .deb: `/opt/diagnostics-app/phone_intake_flutter`,
  `/opt/diagnostics-app/bin/`, симлинк `/usr/bin/diagnostics-app`.

## Контроль качества

- Парсеры и детектор: тесты на сохранённых образцах вывода и
  эмулированных USB-событиях (`test/device/`).
- Восстановление: контроллер покрыт скриптованными потоками вывода;
  живой прогон прошивки — см. `docs/MANUAL-QA-CHECKLIST.md`.
