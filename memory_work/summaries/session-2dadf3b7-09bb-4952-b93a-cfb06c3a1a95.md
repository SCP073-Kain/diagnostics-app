# session-2dadf3b7-09bb-4952-b93a-cfb06c3a1a95 — 2026-12-21

## Тема/проект
diagnostics-app (Flutter/Dart, «Диагностика приёмки»): приватизация бета-канала, релиз 2.4.2, кнопка Boosty, починка iPhone-детекции на macOS, модуль device-info и Android-зонд батареи.

## Цель
Сначала — закрыть бета-версии приложения от публичного доступа (приватное распространение через Boosty/TG, публичный updater видит только stable). В ходе одной длинной сессии последовательно добавлялись смежные задачи: кнопка «Поддержать на Boosty», определение iPhone, чтение статистики Android/iPhone, удалённый Android-зонд батареи и доработка экрана «Устройство».

## Что сделано (по этапам/хронологии, кратко)
1. Аудит updater и GitHub (ветки/теги/релизы/ассеты/latest.json) обоих репозиториев (SCP073-Kain/diagnostics-app и зеркало diagnostics-app-releases); отчёт и план через Timeline-дерево «Приватизация бета-канала».
2. По подтверждению пользователя («убрать выбор — оставить только Стабильная»): из публичной сборки удалён выбор канала beta; updater ходит только за stable, игнорирует prerelease=true и суффиксы -beta/-rc; скрытый флаг `--dart-define=UPDATE_CHANNEL=beta` (по умолчанию выключен); сохранённый канал beta молча мигрирует на stable; тесты updater обновлены; flutter analyze/test зелёные.
3. Репозитории: бета-ветки не удалялись (страховка-бандл `~/diagnostics-app-beta-backup.bundle`), бета-релизы и теги убраны из публичных Releases обоих репо; список команд пользователю передан, затем он попросил выполнить самому — выполнено агентом.
4. Релиз 2.4.2 (APK 63.7 МБ, DMG 38.9 МБ) собран, preflight passed, latest.json корректен, черновики созданы и опубликованы через CI (gh run watch).
5. Кнопка «Поддержать на Boosty»: секция «Поддержать проект» в «О тестере», `kBoostyUrl` в `lib/core/support_link.dart`, url_launcher 6.3.3, l10n ru/en, тест, README и site/, gh-pages обновлены.
6. «iPhone не определяется»: диагностика песочницы — App Sandbox снят в macos entitlements (коммит f6f3869); XML-plist декодер `bplist.dart` (macOS usbmuxd отвечает XML); опрос `idevice_id -l/-n` + `ideviceinfo -n` для Wi-Fi. Проверено через cua на живом приложении.
7. Device-info модуль (этапы 2f74f5e…0fd4df1): единая модель DeviceInfo с FieldProvenance, провайдеры Android (adb: getprop/dumpsys/sysfs/healthd) и iOS (libimobiledevice, ioreg/GasGauge/Analytics-цепочка mAh); pymobiledevice3 отклонён (GPL-3.0), FFI признан неоправданным; docs/LICENSES.md и docs/DEVICE-INFO-README.md; план сохранён в Mnemon.
8. Доработка экрана «Устройство» по скриншотам (коммит f879405): «Состояние батареи (макс. ёмкость)» + отдельный «Износ» = 100−значение; «Ёмкость (счётчик)» → «Текущий заряд»; fallback dumpsys battery → sysfs для напряжения/тока; «ограничено Android 10+» (SDK≥29); iOS-хранилище из com.apple.disk_usage (проверено на живом iPhone), температура из AppleSmartBattery (centi-degrees; на iPhone 16 Pro Max iOS 27.3 ключ отсутствует → честно «недоступно»), ОЗУ — справочник `referenceRamKb`; пустые строки — сворачиваемый блок «Недоступно (N)»; сводные карточки с кольцом (`_BatteryHealthRing`, TweenAnimationBuilder), группы-карточки, моноширинные значения с копированием, чипы «недоступно/≈ оценка/ошибка чтения», каскад `_StaggeredEntrance`, AnimatedSwitcher, shimmer; «Как войти в Recovery» — сворачиваемый блок; regression-скриншоты device-pane-before/after.
9. Android-зонд батареи (дерево «Android battery probe», подагент probe-apk): минимальный Kotlin-модуль `probe/android-battery-probe`, applicationId `com.diagnostics.batteryprobe`, 0 разрешений, без сети, APK в `assets/probe/battery-probe.apk` (959 КБ, v1.0.0); сборка `scripts/build-probe-apk.sh`; десктоп-сервис `battery_probe_service.dart`: install → broadcast `--include-stopped-packages` + `am start` → поллинг logcat и файла `/sdcard/Android/data/<pkg>/files/battery_probe.json` (15 с) → uninstall в finally ×3 с проверкой `pm list packages`, зачистка файлов; остатки трекаются по серийнику персистентно, авто-очистка при старте/реконнекте. Компоненты экспортированы (exported=true) с ShellGuard по UID (root/shell/uid=-1).
10. Живой тест зонда на Honor LNA-NX1 (AE3UVB6311002931, Android 17/API 37): broadcast не доставляется (заморозка приложения), logcat задушен — работает связка «activity + файл», полный цикл ~2.4 с; живой автосбор через приложение подтверждён (JSON прочитан, зонд удалён, residue-флагов нет). Пользователь: «пересобирай» → пересобрано и переустановлено macOS-приложение.
11. UI: кольцо сводной карточки при недоступном износе показывает текущий заряд АКБ (tertiary-цвет, подпись «текущий заряд», l10n `deviceRingCharge`); чип «ошибка чтения» скрывается, когда данные батареи покрыты зондом; тесты 489 passed, 1 skipped. Правки в конце сессии ещё не были закоммичены, macOS-приложение не пересобрано с этой правкой.
12. Начата задача компоновки «Устройство» для широких окон (перешла в отдельную сессию, ветка feat/device-layout-wide); CI опубликовал тег как stable 2.4.3 — пользователь: «ОТМЕНИ ПУБЛИКАЦИЮ СТАБИЛЬНОЙ 2.4.3, пока что это бета».

## Итог
Бета-канал полностью выведен из публичного доступа (2.4.2 — стабильный релиз без беты в UI); iPhone определяется по USB/Wi-Fi; device-info читает реальные значения батареи Android через зонд и iOS через ioreg/Analytics; кольцо показывает текущий заряд как фолбэк. Работа продолжена в ветке feat/device-layout-wide (см. session-5b6d5012).

## Решения (каждое с причиной)
- Публичные Releases — только stable; беты публикуются только приватно (Boosty/TG). Причина: пользователь не хочет публичного доступа к бета-версиям; updater клиентов 1.1.x/1.2.0-beta.1 читает зеркало, поэтому stable-релизы зеркала сохранены.
- Updater игнорирует prerelease=true и версии -beta/-rc; флаг `UPDATE_CHANNEL=beta` скрытый и вырезается из обычных сборок; сохранённый beta-канал молча переводится на stable. Причина: обратная совместимость настроек без UI-выбора канала.
- Бета-ветки не удалять, история не переписывается; перед удалениями — бэкап-бандл. Причина: необратимость и требование пользователя не трогать историю без явного ответа.
- pymobiledevice3 (GPL-3.0) не используется, FFI не оправдан; только libimobiledevice и adb; приложение — только чтение устройств, root опционален. Причина: лицензионная чистота и минимум зависимостей (фиксация в THIRD_PARTY.md).
- App Sandbox снят в macOS entitlements. Причина: sandbox рвал доступ к /var/run/usbmuxd и mDNS — iPhone не определялся; после снятия usbmuxd-сокет и spawn бандл-инструментов работают.
- Зонд: без разрешений, без сети, без BOOT_COMPLETED/сервисов, компоненты exported=true с ShellGuard-проверкой UID, удаление в finally ×3 с проверкой `pm list packages`, отслеживание остатков по серийнику. Причина: требование пользователя — зонд не должен оставаться на устройстве клиента ни при каких сценариях.
- Результат зонда приоритетнее dumpsys/sysfs; в UI показывается источник значения. Причина: зонда данные точнее (EXTRA_CYCLE_COUNT, CHARGE_COUNTER), но он временный.
- Кольцо батареи: если износ недоступен, но есть заряд — кольцо показывает текущий заряд с явной подписью. Причина: пользователь явно попросил этот фолбэк (вторая формулировка уточнила условие «если НЕ получается прочитать износ»).
- 2.4.3 — бета, а не stable: публикация стабильной 2.4.3 отменяется. Причина: CI опубликовал тег автоматически, а пользователь считает сборку бета-версией.

## Команды/конфиги (рабочие команды, скрипты, конфигурации)
- Сборка зонда: `scripts/build-probe-apk.sh` (аргументы `[version] [versionCode]` для manifest.json; bump версии — правкой build.gradle.kts зонда); APK: `assets/probe/battery-probe.apk`.
- Зонд в gradle.properties: `android.builtInKotlin=false` + `android.newDsl=false` (та же комбинация, что в android/gradle.properties основного проекта).
- Чтение зонда десктопом: `adb logcat -d -s BATTERY_PROBE` или pull файла `/sdcard/Android/data/com.diagnostics.batteryprobe/files/battery_probe.json`.
- Контракт JSON зонда: 16 ключей `values` в заданном порядке, ручной StringBuilder-энкод, отсутствующие значения `null` + причина (`EXTRA_MISSING`/`PROPERTY_UNSUPPORTED`/`REFLECTION_UNAVAILABLE`/`READ_FAILED`); `estimatedFullChargeMah = charge/cap*100/1000` (оценка); лог ≤3000 символов одной строкой, иначе куски `#i/n#` по 2900.
- Ключевые пути: `lib/services/device/battery_probe_service.dart` и `battery_probe.dart`; `lib/core/support_link.dart` (`kBoostyUrl`); `lib/widgets/device_section.dart`; логи приложения `~/Library/Application Support/com.example.phoneIntakeFlutter/logs/device.log`.
- Релизы: тег → release.yml сам собирает артефакты и публикует в оба репозитория; SHA256SUMS пересобирается из digest GitHub через `gh release upload --clobber`.

## Ошибки и их исправления (повторяющиеся особенно)
- App Sandbox блокировал usbmuxd → iPhone не определялся; снятие Sandbox в entitlements (повторяющаяся тема macOS-сборки).
- macOS usbmuxd не шлёт стартовый список устройств по Listen (только события) и отвечает XML-plist → собственный декодер bplist.dart, опрос idevice_id -l/-n.
- AGP 9.3.1 отказывается применять плагин org.jetbrains.kotlin.android → gradle.properties зонда с android.builtInKotlin=false/android.newDsl=false.
- Honor: broadcast к зонду не доставляется (заморозка приложения) и logcat задушен → запуск через activity + чтение файла как основной канал.
- «Ёмкость/износ» на живых устройствах часто недоступны (sysfs закрыт ROM'ом, ключ AppleSmartBattery отсутствует) → честные «недоступно/ограничено» с причинами вместо выдуманных значений.
- CI опубликовал тег 2.4.3 как stable, хотя это бета → отмена публикации; впоследствии версия оформлена как 2.4.3-beta.2+32.

## Открытые вопросы
- Правки кольца/чипа/l10n на момент конца сессии не закоммичены и не пересобраны в macOS-приложение (завершены в следующей сессии).
- Отмена публикации stable 2.4.3 в конце сессии — статус на момент окончания дижеста не показан; продолжение в session-5b6d5012.

## Предпочтения пользователя
- Все ответы на русском; перед каждым необратимым действием — подтверждение; пушить можно, force-push/переписывание истории — нет.
- Беты — приватно (Boosty/TG), публичные Releases — только stable.
- Только чтение устройств; полное удаление приложений — с подтверждением (зонд — исключение по задаче, всегда удаляется).
- Бета-версии, а не стабильные, пока фича не согласована.
- Ответы «сделай сам то, что требуется от меня» — пользователь готов делегировать выполнение своих команд агенту.
