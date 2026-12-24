# Статус проекта «Диагностика» — рефакторинг навигации (24.12.2026)

## Итог
Все 6 критериев приёмки выполнены. Коммит НЕ сделан — ожидается подтверждение человека.

## Допущения
- Нижний бар только на мобильных в портрете при ширине <600 dp; в остальных случаях боковое меню (рельса). Граница desktop-сайдбара — 1000 dp (AppDimens.shellDesktopBreakpoint).
- Нажатие на бабл закрывает боковое меню и разворачивает бар.
- Ручного сворачивания/разворачивания бара нет ни в каком режиме.

## Что сделано
- Единый резолвер навигации: lib/navigation/nav_resolver.dart (NavResolver.resolve → desktopSidebar / landscapeRail / bottomBar; showHamburger; список пунктов бара [Приёмка, Журнал, Статистика, О тестере]; отсечка системного жеста «назад» — системный отступ + 24 dp; labelsFit — измерение подписей).
- Жест свайпа: lib/navigation/bar_gesture.dart (BarDragController — индикатор следует за пальцем, хаптика на смене ближайшего пункта, примагничивание, один жест — максимум один раздел).
- R1: на desktop и в ландшафте — рельса со всеми 5 разделами, гамбургера в шапке нет; expanded/collapsed автоматически по ширине.
- R2: в портрете <600 dp бар из 4 пунктов, «Устройство» только через drawer (5 пунктов), гамбургер только в этом режиме; при активном «Устройстве» ни один пункт бара не выделен.
- R3: ручное сворачивание (вертикальный drag и ручка) удалено; бар сворачивается в бабл только при открытом drawer; сворачивание 360 мс, разворот 300 мс (токены MotionDurations).
- R4: свайп по бару в стиле iPhone, «линза» 1.12 во время drag, Reduce Motion упрощает анимацию.
- R5: подсветка-пилюля вынесена в отдельный AnimatedBuilder — поверхность с blur не пересоздаётся на каждом кадре drag; фолбэк при Reduce Transparency — уплотнённая заливка той же геометрии.

## Изменённые файлы
Код: lib/navigation/nav_resolver.dart (новый), lib/navigation/bar_gesture.dart (новый), lib/app.dart, lib/widgets/app_controls.dart, lib/ui/motion/motion.dart.
Тесты: test/ui/nav_resolver_test.dart (новый, 18 кейсов), test/ui/adaptive_shell_test.dart, test/ui/device_matrix_test.dart, test/ui/header_capsule_test.dart, test/widgets/mobile_bottom_panel_test.dart, test/glass_structure_test.dart; перегенерированы goldens test/goldens/ (нижний бар стал 4-табовым).
Проверочный файл для ресайза окна macOS: integration_test/n11c_resize_shots_test.dart (не отслёжен в git; нужен ли он в репозитории — решает человек).

## Доказательства (artifacts/N-11/)
- macos-800x600.png, macos-1280x800.png — рельса, без гамбургера.
- 01-portrait-bottom-bar.png, 03-portrait-bar-back.png — бар из 4 пунктов + гамбургер.
- 02-portrait-drawer.png — drawer с 5 пунктами, бар свёрнут в бабл.
- 04-portrait-device.png — «Устройство» открыт, ни один пункт бара не выделен.
- swipe.mp4 и swipe-frames/f0002-bar.png, f0004-bar.png, f0009-bar.png, f0035-bar.png — индикатор за пальцем и примагничивание.
- 06-landscape.png — рельса из иконок, без гамбургера, раздел сохранился; 07-portrait-back.png — возврат в портрет.
- 05-portrait-dark.png — тёмная тема.
- logcat-errors.txt — 0 совпадений RenderFlex/overflow/Exception.
- Baseline «до»: artifacts/N-01/ (8 скриншотов + README.md).

## Результаты проверок
- flutter analyze: No issues found (logs/nav-analyze4.log).
- flutter test: 701 passed, 1 skipped, 0 failed (logs/nav-test5.log).

## Спорные места и ограничения
- Нижний бар теперь из 4 пунктов (раньше 5) и на desktop нет гамбургера — расходится с эталоном 2.3.0 (b991550, docs/regression/); сделано по явному требованию задачи, требует согласия пользователя.
- Рельса в ландшафте телефона остаётся только с иконками: подписи не помещаются в её ширину ни при каком масштабе.
- Вид нижнего бара в остальных режимах стекла (simplified, frosted, off) подтверждён golden-тестами, на устройстве снят только режим full.
- textScaleFactor 1.3 и размер 1920×1080 покрыты виджет-тестами, на устройстве не снимались.

## Использование субагентов
ultra: 5 вызовов (аудит, реализация, 2 исправления). super_vl: 4 вызова (README baseline — 3 с обрывом связи, аудит стекла). hands: 14 вызовов, из них 9 оборвались по ошибке сервера (HTTP 524). lite: 1 вызов (этот файл).
