# Модуль информации об устройствах (Android / iPhone) — установка и данные

Модуль раздела «Устройство» приложения «Диагностика приёмки»: чтение
информации о подключённых телефонах по USB и Wi-Fi в духе iMazing/3uTools.
Только чтение: ни одна команда не меняет состояние устройства (сборка
аналитики всегда с `-k` — копия без удаления на iPhone).

## Установка зависимостей

### macOS

- usbmuxd встроен в систему — дополнительно ничего не требуется.
- Не устанавливайте сторонние usbmuxd-демоны — они конфликтуют с системным.
- iPhone: при первом подключении подтвердите «Доверять» на телефоне
  (приложение покажет подсказку, если доверие ещё не выдано).

### Windows

- **Android**: достаточно adb (идёт в бандле приложения); драйверы
  производителя — при проблемах поставить «USB-драйвер» из Google USB Driver
  или пакета производителя.
- **iPhone/iPad**: нужен сервис Apple (usbmuxd):
  1. установите **Apple Devices** (Microsoft Store) или
     **iTunes** (apple.com/itunes) — он ставит Apple Mobile Device Service;
  2. если карточка не появляется — проверьте службу
     `Apple Mobile Device Service` (services.msc) и Apple USB Driver в
     диспетчере устройств.
- Приложение само подскажет, если usbmuxd недоступен.

### Linux

- **Android**: adb в бандле; правила udev для vendor-ID телефона
  (`/etc/udev/rules.d/51-android.rules`, пакет `android-udev` в большинстве
  дистрибутивов) — иначе состояние устройства будет `no permissions`.
- **iPhone**: `sudo apt install usbmuxd` (или эквивалент дистрибутива);
  пользователь должен быть в группе `plugdev`. Без usbmuxd iPhone не
  определяется — карточка подскажет.

## Как приложение находит инструменты

Bundle-first: сначала `Contents/Resources/bin` (macOS) / `Resources\bin`
(Windows) / эквивалент (Linux), затем PATH и ANDROID_HOME. Состав бандла и
контрольные суммы собирает `scripts/collect-device-tools.sh` (см.
docs/DEVICE-STACK.md).

## Что читается

| Данные | iPhone (USB/Wi-Fi) | Android (USB) |
|---|---|---|
| Модель, производитель, ОС | ✅ lockdown + ProductType-справочник | ✅ getprop |
| Серийный номер | ✅ lockdown | ✅ getprop/adb |
| IMEI / MEID | ✅ lockdown (IMEI, второй IMEI) | ⚠️ только vendor-свойства (`ro.ril.oem.imei`), обычно недоступно |
| MAC Wi-Fi / Bluetooth | ✅ lockdown (WiFiAddress/BluetoothAddress) | ✅ sysfs (`wlan0/address`, `hci0/address`); getprop часто отдаёт плейсхолдер |
| Уровень заряда, статус | ✅ lockdown battery + ioreg | ✅ dumpsys battery |
| Циклы заряда | ✅ ioreg AppleSmartBattery / GasGauge | ⚠️ sysfs `cycle_count` (зависит от ROM; Pixel/Android 14+ — TODO EXTRA_CYCLE_COUNT) |
| Ёмкость (мАч), износ | ⚠️ цепочка: ключи ioreg → Analytics-логи (`maximumCapacityPercent` — оценка Apple) → справочник по ProductType (помечен «справочное значение»); mAh Apple на iOS 17+ не отдаёт | ✅ sysfs `charge_full`/`charge_full_design` (когда ROM отдаёт), износ = full/design |
| Напряжение, ток | ✅ ioreg (AppleRawBatteryVoltage, InstantAmperage) | ✅ sysfs `voltage_now`, `current_now` |
| Температура | ⚠️ не отдаётся на iOS 27 через доступные каналы (TODO RSD-туннель) | ✅ dumpsys/sysfs |
| Память (RAM/хранилище) | ⚠️ недоступно через lockdown-каналы | ✅ /proc/meminfo, df |
| Wi-Fi (SSID/IP) | ⚠️ недоступно | ✅ dumpsys wifi |
| П două устройства одновременно | ✅ | ✅ |

Легенда: ✅ — работает; ⚠️ — частично/зависит от модели и версии ОС; каждая
строка в UI показывает источник значения (`провенанс`) и причину
«недоступно», выдуманных значений нет.

## Доверие и состояния iPhone

- Не подтверждён «Доверять» → карточка с подсказкой (вердикт по коду
  возврата ideviceinfo).
- Wi-Fi-подключение: `idevice_id -n` + флаг `-n` во всех вызовах.
- Recovery/DFU: через irecovery/PID-детект; прошивка — только из этих
  режимов по USB.

## Экспорт

- «Экспорт диагностики» — текстовый отчёт поддержки (идентификаторы
  маскируются).
- «Экспорт в JSON» — полные данные устройства (general/battery/memory/
  network) с `provenance` (source/measuredAt/reference) и причинами
  недоступности.

## Известные ограничения

- mAh-ёмкость iPhone на iOS 17+ недоступна через libimobiledevice; RSD-туннель
  (iOS 17+ developer services) — TODO.
- Xiaomi: циклы из healthd-логов (`cc=fc=t=`) — парсер реализован, требует
  проверки на живом MIUI (TODO).
- Samsung: используются общие каналы (dumpsys/sysfs); сервисные коды не
  применяются.
- Политика лицензий: libimobiledevice — LGPL-2.1 (отдельные процессы), adb —
  Apache-2.0; pymobiledevice3 (GPL-3.0) не используется — docs/LICENSES.md.
