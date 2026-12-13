# Дизайн-система

Единая система для приложения «Приёмка». Основа — Apple HIG (размеры зон
нажатия, иерархия, характер движения), Material 3 (семантические роли цвета,
слои состояний) и WCAG 2.2 (контраст, доступность). Стиль собственный:
«жидкое стекло» на iOS-подобной геометрии.

## Токены

Все значения — в `lib/theme/design_tokens.dart` (`AppTokens`) и
`lib/theme/glass_tokens.dart` (`GlassTokens`). Хардкод в компонентах
запрещён: если значения нет, добавьте токен.

### Отступы (сетка 4 pt)

| Токен | Значение |
|---|---|
| `space1` | 4 |
| `space2` | 8 |
| `space3` | 12 |
| `space4` | 16 |
| `space5` | 20 |
| `space6` | 24 |
| `space8` | 32 |
| `space10` | 40 |

### Радиусы

`radiusXs 8`, `radiusSm 12`, `radiusMd 16`, `radiusLg 20`, `radiusXl 28`,
`radiusCapsule 999`.

### Обводки

`strokeHairline 0.75`, `strokeThin 1`, `strokeMedium 1.5`, `strokeThick 2`.

### Иконки

`iconSm 16`, `iconMd 18`, `iconLg 20`, `iconXl 24`.
Нижняя панель: `GlassTokens.barIconSize 27.5` (эталон iOS 26/27).

### Типографика

Шкала: `fontCaption 11`, `fontLabel 12`, `fontBodySm 13`, `fontBody 14`,
`fontBodyLg 15`, `fontTitle 18`, `fontHeadline 22`, `fontDisplay 28`.
Начертания: 400 / 500 / 600 / 700. Межстрочные: 1.2 / 1.35 / 1.5.
`AppTokens.textTheme(scheme)` собирает `TextTheme`; размеры масштабируются
системным Dynamic Type автоматически.

### Цвет

Семантика берётся из `ColorScheme` (Material 3). Дополнительно:

| Токен | Назначение |
|---|---|
| `danger` / `dangerContainer` | удаление и опасные действия |
| `warning` | предупреждения (влага, вздутие) |
| `success` | подтверждённые результаты |
| `onColor(background)` | контрастный текст поверх произвольного фона |
| `scrim` | подложка модальных окон |

Контраст: текст ≥ 4.5:1, крупный ≥ 3:1, значимые элементы ≥ 3:1.
Проверяется тестами `test/liquid_glass_theme_test.dart`.

### Материалы стекла

| Режим | Материал |
|---|---|
| Полное | шейдерное стекло пакета: преломление, блик, кромка, stretch |
| Упрощённое | `BackdropFilter` (sigma 6) + блик и кромка; без шейдера |
| Матовое | `BackdropFilter` (sigma 16) под плотной заливкой; без блика |
| Выключено | плотная заливка + обводка |

Параметры всех четырёх режимов — одна таблица `GlassTokens.styleOf`
(`lib/theme/glass_tokens.dart`): размытие, плотность заливки, преломление,
хроматика, блик, кромка. Режим разрешается в `GlassSurface`, поэтому панель,
кнопки, сайдбар и диалоги не расходятся.

`shadowPanel` — тень плавающих панелей, `shadowOverlay` — тень оверлеев.

### Движение

| Токен | Значение | Где |
|---|---|---|
| `motionInstant` | 90 мс | отклик на нажатие |
| `motionFast` | 160 мс | чипы, тосты |
| `motionNormal` | 260 мс | вкладки, оверлеи |
| `motionSlow` | 340 мс | экраны, шторки |
| `undoWindow` | 5 с | тост с отменой |

Кривые: `easeEnter` (easeOutCubic), `easeExit`, `easeMove`
(easeInOutCubic), `easeEmphasised`. Пружины: `springIndicator`
(stiffness 420, damping 34), `springOverlay` (300 / 32).
Линейные анимации в интерфейсе не используются.

`AppTokens.duration(context, value)` и `AppTokens.curve(context, value)`
обнуляют движение при «Уменьшить движение».

## Размеры зон нажатия

`minTouchTargetIos 44`, `minTouchTargetAndroid 48`, `touchTarget 48`,
`touchTargetGap 8`. Все интерактивные элементы — не меньше 48 dp и с зазором
8 dp.

## Компоненты

| Компонент | Файл | Назначение |
|---|---|---|
| `GlassSurface` | `widgets/glass_surface.dart` | материал по режиму |
| `GlassSurfaceButton` | там же | кнопка с откликом на нажатие |
| `GlassSurfaceCard` | там же | стеклянная карточка |
| `AppSurfaceButton`, `AppPillButton`, `AppHeaderIconButton` | `widgets/app_controls.dart` | кнопки-капсулы и действия шапки |
| `AppSegmentedControl` | там же | сегменты со свайпом |
| `AppBottomNavigationBar` | там же | нижняя панель (единая для всех режимов) |
| `OverlaySurface`, `OverlayHeader`, `OverlayActions` | `widgets/overlays/overlay_library.dart` | база оверлеев |
| `showAppConfirm` | там же | подтверждение, в том числе опасное |
| `showAppSelect`, `AppSelectField` | там же | выбор вместо системного списка |
| `AppExpansionSection` | там же | раскрывающаяся секция |
| `AppToast` | там же | тост с действием «Отменить» |
| `showAppDatePicker` | там же | календарь |
| `AppEntrance`, `AppAnimatedCollapse` | `widgets/app_motion.dart` | появление и сворачивание |

## Правила

1. Любой новый оверлей строится на `OverlaySurface` + `showAppModal` /
   `showAppSheet`. Системные `AlertDialog`, `DropdownButton`, `SnackBar`,
   `ExpansionTile`, `showDatePicker` не используются.
2. Новый стеклянный элемент обязан работать во всех четырёх режимах с
   одинаковой геометрией.
3. Одно очевидное главное действие на экране; второстепенные — текстовые
   кнопки.
4. У каждого интерактивного элемента есть состояния: обычное, нажатие,
   фокус, неактивное; действие даёт видимый отклик.
5. Пустые состояния объясняют, что делать дальше; ошибки — с путём
   исправления.
6. Тексты интерфейса — из системы локализации, без строк в виджетах
   (см. раздел «Ограничения» в отчёте о локализации).
