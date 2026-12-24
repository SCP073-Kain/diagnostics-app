# Статус проекта «Диагностика» — багфикс UI (24.12.2026)

## Итог
Все 6 критериев приёмки выполнены. Коммит НЕ сделан — ожидается подтверждение человека.

## Исходное состояние
- Большая часть багфикса уже лежала в рабочем дереве незакоммиченной (23.12): lib/widgets/device/ (DeviceCard, BatteryRing, InfoRow, UnavailableTile, StatusBanner), lib/theme/app_theme_colors.dart (ThemeExtension-токены), merge снимков в lib/models/device.dart, breakpoints экрана «Устройство», режимы рельсы, мобильная NavigationBar/Rail, golden- и widget-тесты.
- На телефоне стояла устаревшая сборка 2.4.3-beta.4 (34); поставлена 2.4.3-beta.5 (35) обновлением, без удаления.

## Проверка по группам багов
| Группа | Статус | Доказательства |
|---|---|---|
| 1. Экран «Устройство»: дубли, пустые значения, статусы зонда | принято | mergeDeviceStats на каждом раунде (lib/models/device.dart), плейсхолдер имени вместо UDID, skeleton «Определение модели…»; кадры artifacts/desk/device-800x600-{light,dark}.png, device-1280x800-light.png |
| 2. Адаптивность desktop (<900 / 900–1280 / >1280), шапка «Подключено устройств: N» | принято | одна колонка на 800×600, основная колонка + правая панель на 1280×800; cadры artifacts/desk/, тесты test/device_layout_golden_test.dart, test/ui/device_matrix_test.dart |
| 3. Навигация: expanded/collapsed, токены темы активного пункта | принято | lib/widgets/glass_sidebar.dart (navActiveBackground/Foreground), кадры sidebar-collapsed-800x600-*.png |
| 4. Темы: контраст WCAG AA, ThemeExtension, кнопка темы, непрозрачный фон | принято | lib/theme/app_theme_colors.dart, контракт контраста test/theme_tokens_test.dart; отчёт docs/regression/current/REPORT.md — 0 нарушений |
| 5. Мобильная версия (портрет/ландшафт) | принято | кадры artifacts/m35/ (сборка 35): рельса без обрезки, плитки статистики компактные, logcat без overflow |
| 6. Общие виджеты, анимации, polling | принято | AnimatedSwitcher по значению в InfoRow, ValueKey(deviceId) в списках |

## Найденный и исправленный дефект в этой сессии
- Дефект: пока раздел «Устройство» открыт, снимки статистики не обновлялись сами (детектор опрашивал только список устройств каждые 4 с) — через 30 с все устройства навсегда показывали «данные устарели».
- Причина: DeviceInfoCards делал снимок один раз при подключении и дальше только по кнопке «Обновить».
- Правка (lib/widgets/device_section.dart): тихий периодический опрос каждые 15 с, пока раздел смонтирован (refreshInterval, Duration.zero отключает). Фоновый раунд не публикует статус «Получение данных…», не дублирует раунд в полёте, не запускает живой цикл зонда (берёт только кэшированный отчёт).
- Тесты (test/widgets/device_section_test.dart): «background refresh keeps the snapshot fresh without flashing», «background round never starts a live probe cycle».
- Доказательство: серия artifacts/desk/poll-01.png … poll-06.png (интервал 10 с, без «Обновить»): «обновлено 14 с назад» → «5 с назад», «данные устарели» не появилось, значения стабильны (80 %, 98 циклов, 31.8 °C).

## Результаты проверок
- flutter analyze: No issues found (logs/final-analyze.log).
- flutter test: 684 passed, 1 skipped (logs/final-test.log).
- Android logcat (портрет + ландшафт): 0 совпадений RenderFlex/overflow/Exception (artifacts/m35/logcat-errors.txt).

## Не исправлено / ограничения
- 1920×1080 на живом окне не снят: экран Mac вмещает максимум 1680×942; размер 1920×1080 покрыт widget-тестами (test/ui/device_matrix_test.dart, width_matrix_test.dart).
- В портрете пилюля активного пункта нижней панели на Android уже подписи «Статистика»; подпись читаема. Компонент входит в эталон дизайна 2.3.0 и не менялся без согласия пользователя.
- Поиск с клавиатурой на телефоне не снят: в пустом журнале поле поиска не отображается (штатное поведение).
- Вердиктов «unsure» от субагентов нет. Субагент ultra недоступен (HTTP 404) — аудит и ревью выполнены super_vl.

## Использование субагентов
ultra: 2 вызова (оба упали, 404). super_vl: 3 (аудит навигации/тем/мобильной версии; ревью правки — 1 таймаут, повтор успешен). hands: 5 (baseline desktop+Android, мобильные кадры сборки 35, desktop кадры и серии, живая проверка опроса, запись статуса не входит). lite: 1 (этот файл).