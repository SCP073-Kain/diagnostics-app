import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'act/intake_act_writer.dart';
import 'engine/scoring_engine.dart';
import 'models/diagnostics.dart';
import 'models/intake_case.dart';
import 'theme/app_dimens.dart';
import 'services/display_mode_controller.dart';
import 'services/updater/update_bootstrap.dart';
import 'services/updater/update_controller.dart';
import 'theme/design_tokens.dart';
import 'theme/liquid_glass_theme.dart';
import 'widgets/app_controls.dart';
import 'widgets/app_motion.dart';
import 'widgets/glass_surface.dart';
import 'widgets/overlays/overlay_library.dart';
import 'widgets/update_ui.dart';
import 'widgets/glass_sidebar.dart';

double? _parseFiniteNumber(String value) {
  final number = double.tryParse(value.replaceAll(',', '.'));
  return number != null && number.isFinite ? number : null;
}

class DiagnosticApp extends StatefulWidget {
  const DiagnosticApp({required this.dataset, super.key});

  final DiagnosticDataset dataset;

  @override
  State<DiagnosticApp> createState() => _DiagnosticAppState();
}

class _DiagnosticAppState extends State<DiagnosticApp>
    with WidgetsBindingObserver {
  static const _storeKey = 'diag_tester_v5';
  static const _themeKey = 'diag_theme_v6';
  static const _glassModeKey = 'diag_liquid_glass_mode_v1';
  static const _refreshKey = 'display.refresh';

  late final ScoringEngine _engine = ScoringEngine(widget.dataset);
  SharedPreferences? _preferences;
  Future<void> _saveQueue = Future<void>.value();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _navigatorKey = GlobalKey<NavigatorState>();
  IntakeCase _draft = IntakeCase();
  final List<IntakeCase> _cases = [];
  int? _lastExport;
  bool _dark = false;
  LiquidGlassMode _glassMode = LiquidGlassMode.full;
  bool _ready = false;
  String? _pendingMessage;
  int _tab = 0;
  int _formRevision = 0;
  int _questionFilter = 0;
  String _journalSearch = '';
  String _journalStatus = 'Все';
  String _journalComplaint = '';
  final _actController = TextEditingController();
  final _actFocus = FocusNode();
  final _journalSearchController = TextEditingController();
  final Map<String, GlobalKey> _questionKeys = {};

  /// Cached act text for the current draft.
  ///
  /// Building the act means walking every scenario question and formatting the
  /// answer list. It used to run twice per rebuild; now it runs once per draft
  /// edit.
  String? _actTextCache;

  /// Cached per-scenario statistics, dropped whenever the journal or draft
  /// changes.
  Map<String, _ScenarioStats>? _scenarioStatsCache;

  /// Last effective glass quality reported by [GlassAdaptiveScope], so the
  /// settings sheet can explain automatic degradation.
  GlassQuality? _effectiveGlassQuality;

  /// Keeps the app on the highest refresh rate the display supports.
  final DisplayModeController _displayMode = DisplayModeController();

  /// Multiple-selection state for the journal.
  bool _selectionMode = false;
  final Set<String> _selectedCaseIds = {};

  /// Background update checker; null until preferences are loaded.
  UpdateController? _updater;
  bool _updateDialogOpen = false;

  GlassQuality get _glassQuality =>
      LiquidGlassTheme.maxQuality(_glassMode, defaultTargetPlatform);

  final _extraFields = const [
    ('client', 'Клиент'),
    ('phone', 'Телефон'),
    ('imei', 'IMEI / серийный номер'),
    ('lock', 'Блокировка (Find My / FRP / код)'),
    ('kit', 'Комплектация'),
    ('look', 'Внешний вид'),
    ('prepay', 'Предоплата'),
    ('consent', 'Согласие на вскрытие'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restore());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Power-save can be toggled while the app is in the background.
    if (state == AppLifecycleState.resumed) unawaited(_applyDisplayMode());
  }

  /// Applies the refresh-rate policy and refreshes the diagnostics.
  Future<void> _applyDisplayMode() async {
    final powerSave = await DisplayModeController.readPowerSave();
    await _displayMode.apply(systemPowerSave: powerSave);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _displayMode.dispose();
    _updater?.dispose();
    _actController.dispose();
    _actFocus.dispose();
    _journalSearchController.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_storeKey);
      if (raw != null) {
        try {
          final saved = jsonDecode(raw) as Map<String, dynamic>;
          final rawCases = saved['cases'];
          if (rawCases is List) {
            for (final item in rawCases) {
              if (item is Map<String, dynamic> &&
                  widget.dataset.scenarios.containsKey(item['complaint'])) {
                _cases.add(IntakeCase.fromJson(item));
              }
            }
          }
          if (saved['draft'] is Map<String, dynamic>) {
            final draft = IntakeCase.fromJson(
              Map<String, dynamic>.from(saved['draft'] as Map),
            );
            if (draft.complaint.isEmpty ||
                widget.dataset.scenarios.containsKey(draft.complaint)) {
              _draft = draft;
            } else {
              _showMessage('В черновике найдено неизвестное обращение.');
            }
          }
          _lastExport = (saved['lastExport'] as num?)?.toInt();
        } on FormatException {
          _showMessage('Не удалось прочитать сохранённые данные.');
        } on TypeError {
          _showMessage('Формат сохранённых данных повреждён.');
        }
      }
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        _dark = preferences.getBool(_themeKey) ?? false;
        _displayMode.policy = RefreshPolicy.fromName(
          preferences.getString(_refreshKey),
          legacyForce60: preferences.getBool('display.force60') ?? false,
        );
        _glassMode = LiquidGlassTheme.fromName(
          preferences.getString(_glassModeKey),
          platform: defaultTargetPlatform,
        );
        _ready = true;
      });
      await _startUpdater(preferences);
    } on PlatformException {
      if (!mounted) return;
      setState(() => _ready = true);
      _showMessage('Не удалось открыть локальное хранилище.');
    } on MissingPluginException {
      if (!mounted) return;
      setState(() => _ready = true);
      _showMessage('Локальное хранилище недоступно на этой платформе.');
    }
    // The saved policy is only known after the preferences are read, so the
    // refresh rate is requested here and not in `initState`.
    unawaited(_applyDisplayMode());
  }

  /// Creates the updater and schedules the first background check.
  ///
  /// Runs after the first frame so the window is painted before any network
  /// request starts; failures are only logged and never block the app.
  Future<void> _startUpdater(SharedPreferences preferences) async {
    try {
      final controller = await UpdateBootstrap.create(
        preferences: preferences,
      );
      if (!mounted) {
        controller.dispose();
        return;
      }
      controller.addListener(_onUpdaterChanged);
      controller.onChannelChanged = (channel) {
        unawaited(
          preferences.setString('updater.channel', channel.name),
        );
      };
      setState(() => _updater = controller);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.start();
      });
    } on Object {
      // An unavailable updater must not prevent the app from starting.
    }
  }

  void _onUpdaterChanged() {
    final controller = _updater;
    if (controller == null || !mounted) return;
    if (controller.phase != UpdatePhase.available) {
      _updateDialogOpen = false;
      return;
    }
    if (_updateDialogOpen) return;
    _updateDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showUpdateDialog(controller);
    });
  }

  Future<void> _showUpdateDialog(UpdateController controller) async {
    final context = _navigatorKey.currentContext;
    if (context == null) {
      _updateDialogOpen = false;
      return;
    }
    await showAppModal<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => UpdateDialog(controller: controller),
    );
    _updateDialogOpen = false;
  }

  Future<void> _showUpdateSettings() async {
    final controller = _updater;
    final context = _navigatorKey.currentContext;
    if (controller == null || context == null) {
      _showMessage('Настройки обновлений ещё загружаются.');
      return;
    }
    await showAppModal<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(AppTokens.space5),
        child: OverlaySurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OverlayHeader(title: 'Обновления'),
              const SizedBox(height: AppTokens.space3),
              Flexible(
                child: SingleChildScrollView(
                  child: UpdateSettingsTile(controller: controller),
                ),
              ),
              OverlayActions(
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Закрыть'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _persist() {
    final preferences = _preferences;
    if (preferences == null) return Future<void>.value();
    final snapshot = jsonEncode({
      'v': 7,
      'cases': _cases.map((item) => item.toJson()).toList(),
      'draft': _draft.toJson(),
      'lastExport': _lastExport,
    });
    _saveQueue = _saveQueue.then((_) async {
      try {
        final success = await preferences.setString(_storeKey, snapshot);
        if (!success && mounted) {
          _showMessage('Не удалось сохранить данные на устройстве.');
        }
      } on PlatformException {
        _showMessage('Ошибка при записи данных на устройство.');
      } on MissingPluginException {
        _showMessage('Локальное хранилище недоступно на этой платформе.');
      }
    });
    return _saveQueue;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = _messengerKey.currentState;
    if (messenger == null) {
      _pendingMessage = message;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final pending = _pendingMessage;
        final currentMessenger = _messengerKey.currentState;
        if (!mounted || pending == null || currentMessenger == null) return;
        _pendingMessage = null;
        _displayMessage(currentMessenger, pending);
      });
      return;
    }
    _displayMessage(messenger, message);
  }

  void _displayMessage(ScaffoldMessengerState messenger, String message) {
    // Custom toast so the feedback matches the app on every platform.
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    AppToast.show(context, message);
  }

  void _edit(VoidCallback change, {bool invalidateActText = true}) {
    setState(() {
      if (invalidateActText) {
        _draft.actText = '';
        _actTextCache = null;
      }
      _scenarioStatsCache = null;
      change();
    });
    unawaited(_persist());
  }

  Future<void> _toggleTheme() async {
    final next = !_dark;
    setState(() => _dark = next);
    try {
      final saved = await _preferences?.setBool(_themeKey, next);
      if (saved == false) _showMessage('Не удалось сохранить настройку темы.');
    } on PlatformException {
      _showMessage('Ошибка при сохранении настройки темы.');
    } on MissingPluginException {
      _showMessage('Локальное хранилище недоступно на этой платформе.');
    }
  }

  Future<void> _setGlassMode(LiquidGlassMode mode) async {
    setState(() => _glassMode = mode);
    try {
      final saved = await _preferences?.setString(_glassModeKey, mode.name);
      if (saved == false) {
        _showMessage('Не удалось сохранить настройку стекла.');
      }
    } on PlatformException {
      _showMessage('Ошибка при сохранении настройки стекла.');
    } on MissingPluginException {
      _showMessage('Локальное хранилище недоступно на этой платформе.');
    }
  }

  /// Applies and stores the refresh-rate policy.
  Future<void> _setRefreshPolicy(RefreshPolicy policy) async {
    if (_displayMode.policy == policy) return;
    setState(() => _displayMode.policy = policy);
    await _applyDisplayMode();
    try {
      final saved = await _preferences?.setString(_refreshKey, policy.name);
      if (saved == false) {
        _showMessage('Не удалось сохранить настройку частоты.');
      }
    } on PlatformException {
      _showMessage('Ошибка при сохранении настройки частоты.');
    } on MissingPluginException {
      _showMessage('Локальное хранилище недоступно на этой платформе.');
    }
  }

  Future<void> _showGlassSettings() async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage('Экран ещё загружается. Попробуйте снова.');
      return;
    }
    Widget choices(BuildContext context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...LiquidGlassMode.values.map(
          (mode) => ListTile(
            selected: mode == _glassMode,
            leading: Icon(
              mode == _glassMode
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
            title: Text(mode.label),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mode.description),
                const SizedBox(height: 2),
                Text(
                  'нагрузка: ${mode.load}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            onTap: () => Navigator.pop(context, mode),
          ),
        ),
        if (!LiquidGlassTheme.supportsFullGlass(defaultTargetPlatform))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'На этой платформе полное стекло недоступно — выбрано «Матовое». '
              'Полное можно включить вручную, но шейдер преломления здесь '
              'может работать нестабильно.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (_glassMode.usesShader)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Фактическое качество отрисовки: '
              '${_glassQualityLabel(_effectiveGlassQuality ?? _glassQuality)}. '
              'Понижается автоматически, если кадры перестают укладываться '
              'в бюджет; настройка сохраняется на устройстве.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
    final mode = await showAppModal<LiquidGlassMode>(
      context: navigatorContext,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(AppTokens.space5),
        child: OverlaySurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OverlayHeader(title: 'Жидкое стекло'),
              const SizedBox(height: AppTokens.space2),
              Flexible(
                child: SingleChildScrollView(child: choices(dialogContext)),
              ),
              OverlayActions(
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Закрыть'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (mode != null) await _setGlassMode(mode);
  }

  Future<bool?> _confirmAction({
    required BuildContext context,
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) {
    // One dialog implementation for every glass mode.
    return showAppConfirm(
      context: context,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      destructive: destructive,
    );
  }

  void _setAnswer(String key, Object? value) {
    _edit(() {
      if (value == null || value == '') {
        _draft.answers.remove(key);
      } else {
        _draft.answers[key] = value;
      }
    });
  }

  void _selectComplaint(String name) {
    final scenario = widget.dataset.scenarios[name]!;
    final allowed = {
      ...widget.dataset.shared,
      ...scenario.questions.map((question) => question.label),
    };
    _edit(() {
      _draft.complaint = name;
      _draft.answers.removeWhere((key, _) => !allowed.contains(key));
      _questionFilter = 0;
    });
  }

  void _autoPlatform() {
    if (_draft.platform.isNotEmpty) return;
    final model = _draft.model.toLowerCase();
    if (RegExp(r'iphone|ipad').hasMatch(model)) {
      _draft.platform = 'iOS';
    } else if (RegExp(
      r'galaxy|redmi|poco|xiaomi|honor|realme|tecno|infinix|pixel|huawei|oneplus|vivo|oppo',
    ).hasMatch(model)) {
      _draft.platform = 'Android';
    }
  }

  void _loadExample() {
    _edit(() {
      _draft = IntakeCase(
        complaint: 'Не заряжается',
        model: 'Redmi 9',
        description: 'заряжает, если пошевелить кабель',
        answers: {
          'Мусор или окисление в разъёме': 'да',
          'Штекер не садится до конца': 'да',
          'Зависит от положения кабеля': 'да',
          'Работает в одной ориентации штекера': 'да',
          'С другим кабелем и БП то же': 'да',
          'Беспроводная зарядка работает': 'да',
          'Определяется на ПК': 'нет',
          'Характер тока на тестере': 'скачет',
        },
      );
      _questionFilter = 0;
      _formRevision++;
    });
  }

  Future<void> _clearDraft() async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage('Экран ещё загружается. Попробуйте снова.');
      return;
    }
    final clear = await _confirmAction(
      context: navigatorContext,
      title: 'Очистить форму?',
      message: 'Все несохранённые отметки по текущему аппарату будут сброшены.',
      confirmLabel: 'Очистить',
      destructive: true,
    );
    if (clear == true) {
      _edit(() {
        _draft = IntakeCase();
        _questionFilter = 0;
        _formRevision++;
      });
    }
  }

  Future<void> _saveCase({IntakeCase? existing}) async {
    final target = existing ?? _draft;
    if (target.complaint.isEmpty) {
      _showMessage('Сначала выберите обращение клиента.');
      return;
    }
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage('Экран ещё загружается. Попробуйте снова.');
      return;
    }
    final confirmedController = TextEditingController(text: target.confirmed);
    final basisController = TextEditingController(text: target.basis);
    final costController = TextEditingController(text: target.cost);
    final hoursController = TextEditingController(text: target.hours);
    final hypothesisNames = widget
        .dataset
        .scenarios[target.complaint]!
        .hypotheses
        .map((hypothesis) => hypothesis.name)
        .toList();
    var confirmed = target.confirmed;
    if (confirmed.isNotEmpty &&
        confirmed != 'Другое' &&
        !hypothesisNames.contains(confirmed)) {
      confirmed = '';
    }
    final saved = await showAppModal<bool>(
      context: navigatorContext,
      builder: (context) => StatefulBuilder(
        builder: (context, updateDialog) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(AppTokens.space5),
          child: OverlaySurface(
            maxWidth: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const OverlayHeader(title: 'Сохранить и подтвердить причину'),
                const SizedBox(height: AppTokens.space3),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${target.model.isEmpty ? 'без модели' : target.model} · ${target.complaint}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppSelectField(
                    label: 'Подтверждённая причина',
                    value: confirmed,
                    options: [
                      const OverlayOption(
                        value: '',
                        label: '— ещё не подтверждена —',
                      ),
                      ...hypothesisNames.map(
                        (name) => OverlayOption(value: name, label: name),
                      ),
                      const OverlayOption(value: 'Другое', label: 'Другое'),
                    ],
                    onChanged: (value) => updateDialog(() {
                      confirmed = value ?? '';
                      confirmedController.text = confirmed;
                    }),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: basisController,
                    decoration: const InputDecoration(
                      labelText: 'Чем подтверждено',
                      hintText: 'Например: замена разъёма, тест заряда 1.8 А',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: costController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Стоимость, ₽',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: hoursController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Часов работы',
                          ),
                        ),
                      ),
                    ],
                  ),
                      ],
                    ),
                  ),
                ),
                OverlayActions(
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Отмена'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Сохранить'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final basis = basisController.text;
    final cost = costController.text;
    final hours = hoursController.text;
    final actText = existing == null
        ? _actController.text
        : _caseActText(target);
    confirmedController.dispose();
    basisController.dispose();
    costController.dispose();
    hoursController.dispose();
    if (saved != true) return;
    _edit(() {
      target
        ..confirmed = confirmed
        ..basis = basis
        ..cost = cost
        ..hours = hours
        ..actText = actText;
      if (existing == null) {
        target
          ..id ??= 'c${DateTime.now().millisecondsSinceEpoch}'
          ..timestamp = DateTime.now().millisecondsSinceEpoch;
        final index = _cases.indexWhere((item) => item.id == target.id);
        if (index < 0) {
          _cases.add(target);
        } else {
          _cases[index] = target;
        }
        _draft = IntakeCase();
        _questionFilter = 0;
        _formRevision++;
      }
    });
    _showMessage(
      existing == null ? 'Случай сохранён в журнал.' : 'Случай обновлён.',
    );
  }

  /// Deletes [items] and offers an undo toast for a few seconds.
  ///
  /// The journal, statistics cache and the "N в журнале" counter are derived
  /// from [_cases], so removing here updates all of them at once, and the
  /// change is persisted immediately.
  Future<void> _deleteCases(Iterable<IntakeCase> items) async {
    final removed = items.toList(growable: false);
    if (removed.isEmpty) return;
    final snapshot = List<IntakeCase>.of(_cases);
    _edit(() {
      _cases.removeWhere((item) => removed.any((r) => identical(r, item) ||
          (r.id != null && r.id == item.id)));
      _selectedCaseIds.clear();
      _selectionMode = false;
    }, invalidateActText: false);
    _announce('${removed.length} записей удалено');
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    AppToast.show(
      context,
      removed.length == 1
          ? 'Запись удалена'
          : 'Удалено записей: ${removed.length}',
      actionLabel: 'Отменить',
      onAction: () {
        _edit(() {
          _cases
            ..clear()
            ..addAll(snapshot);
        }, invalidateActText: false);
        _announce('Удаление отменено');
      },
    );
  }

  /// Confirms and deletes a single case (used by swipe and by the row menu).
  Future<void> _removeCase(IntakeCase item) async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage('Экран ещё загружается. Попробуйте снова.');
      return;
    }
    final remove = await _confirmAction(
      context: navigatorContext,
      title: 'Удалить обращение?',
      message:
          '${item.date} · ${item.model.isEmpty ? 'без модели' : item.model}. '
          'Запись будет удалена из журнала и статистики.',
      confirmLabel: 'Удалить',
      destructive: true,
    );
    if (remove == true) await _deleteCases([item]);
  }

  /// Confirms and clears the whole journal.
  Future<void> _clearJournal() async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage('Экран ещё загружается. Попробуйте снова.');
      return;
    }
    if (_cases.isEmpty) {
      _showMessage('Журнал уже пуст.');
      return;
    }
    final count = _cases.length;
    final confirmed = await _confirmAction(
      context: navigatorContext,
      title: 'Очистить журнал?',
      message:
          'Будет удалено записей: $count. Это действие необратимо: журнал, '
          'статистика и связанные данные будут стёрты.',
      confirmLabel: 'Очистить',
      destructive: true,
    );
    if (confirmed != true) return;
    await _deleteCases(List<IntakeCase>.of(_cases));
  }

  /// Screen-reader announcement for destructive actions.
  void _announce(String message) {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      TextDirection.ltr,
    );
  }

  void _toggleSelection(IntakeCase item) {
    final id = _caseKey(item);
    setState(() {
      if (!_selectedCaseIds.add(id)) _selectedCaseIds.remove(id);
      _selectionMode = _selectedCaseIds.isNotEmpty;
    });
  }

  void _startSelection(IntakeCase item) {
    setState(() {
      _selectionMode = true;
      _selectedCaseIds.add(_caseKey(item));
    });
    HapticFeedback.mediumImpact();
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selectedCaseIds.clear();
    });
  }

  String _caseKey(IntakeCase item) =>
      item.id ?? '${item.date}-${item.model}-${item.timestamp}';

  void _openCase(IntakeCase item) {
    _edit(() {
      _draft = IntakeCase.fromJson(item.toJson());
      _tab = 0;
      _questionFilter = 0;
      _formRevision++;
    });
  }

  String _actText(Evaluation? evaluation) {
    if (_draft.actText.isNotEmpty) return _draft.actText;
    return _actTextCache ??= generateIntakeAct(
      intakeCase: _draft,
      dataset: widget.dataset,
      evaluation: evaluation,
    );
  }

  String _caseActText(IntakeCase item) {
    if (item.actText.isNotEmpty) return item.actText;
    final calibration = _engine.calibFor(
      item.complaint,
      item.model,
      _cases,
      excludeId: item.id,
    );
    final evaluation = _engine.evaluate(
      item.complaint,
      item.answers,
      calibration,
    );
    return generateIntakeAct(
      intakeCase: item,
      dataset: widget.dataset,
      evaluation: evaluation,
    );
  }

  Future<void> _copyAct(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      _showMessage('Текст акта скопирован.');
    } on PlatformException {
      _showMessage('Не удалось скопировать текст акта.');
    } on MissingPluginException {
      _showMessage('Копирование недоступно на этой платформе.');
    }
  }

  Future<void> _printAct(String text) async {
    try {
      final document = pw.Document();
      final regularFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      );
      final boldFont = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
      );
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
          build: (context) => [
            pw.Text(text, style: const pw.TextStyle(fontSize: 10)),
          ],
        ),
      );
      await Printing.layoutPdf(
        onLayout: (_) async => document.save(),
        name: 'akt-priemki.pdf',
      );
    } on PlatformException {
      _showMessage('Не удалось открыть окно печати.');
    } on MissingPluginException {
      _showMessage('Печать недоступна на этой платформе.');
    }
  }

  Future<void> _exportJson() async {
    try {
      final records = _cases.map((item) {
        final record = item.toJson();
        record['act'] = _caseActText(item);
        return record;
      }).toList();
      final content = jsonEncode(records);
      final path = await FilePicker.saveFile(
        dialogTitle: 'Сохранить резервную копию журнала',
        fileName: 'diag-journal.json',
        bytes: Uint8List.fromList(utf8.encode(content)),
        mimeType: 'application/json',
        darwinOptions: const DarwinOptions(saveExtensions: ['json']),
        windowsOptions: const WindowsOptions(saveExtensions: ['json']),
        linuxOptions: const LinuxOptions(saveExtensions: ['json']),
      );
      if (path == null) return;
      _edit(
        () => _lastExport = DateTime.now().millisecondsSinceEpoch,
        invalidateActText: false,
      );
      _showMessage('JSON экспортирован.');
    } on PlatformException {
      _showMessage('Не удалось сохранить файл JSON.');
    } on MissingPluginException {
      _showMessage('Сохранение файлов недоступно на этой платформе.');
    }
  }

  Future<void> _exportCsv() async {
    String quote(Object? value) =>
        '"${(value ?? '').toString().replaceAll('"', '""')}"';
    final rows = <List<Object?>>[
      [
        'дата',
        'модель',
        'платформа',
        'обращение',
        'жалоба',
        'подтверждено',
        'основание',
        'стоимость',
        'часы',
        'акт',
      ],
      ..._cases.map(
        (item) => [
          item.date,
          item.model,
          item.platform,
          item.complaint,
          item.description,
          item.confirmed,
          item.basis,
          item.cost,
          item.hours,
          _caseActText(item),
        ],
      ),
    ];
    final csv =
        '\ufeff${rows.map((row) => row.map(quote).join(';')).join('\n')}';
    try {
      final path = await FilePicker.saveFile(
        dialogTitle: 'Экспортировать журнал в CSV',
        fileName: 'diag-journal.csv',
        bytes: Uint8List.fromList(utf8.encode(csv)),
        mimeType: 'text/csv',
        darwinOptions: const DarwinOptions(saveExtensions: ['csv']),
        windowsOptions: const WindowsOptions(saveExtensions: ['csv']),
        linuxOptions: const LinuxOptions(saveExtensions: ['csv']),
      );
      if (path != null) {
        _edit(
          () => _lastExport = DateTime.now().millisecondsSinceEpoch,
          invalidateActText: false,
        );
        _showMessage('CSV экспортирован.');
      }
    } on PlatformException {
      _showMessage('Не удалось сохранить CSV-файл.');
    } on MissingPluginException {
      _showMessage('Сохранение файлов недоступно на этой платформе.');
    }
  }

  Future<void> _importJson() async {
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Выберите резервную копию журнала',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final decoded = jsonDecode(utf8.decode(await file.readAsBytes()));
      if (decoded is! List) {
        _showMessage('В JSON ожидался список случаев.');
        return;
      }
      var added = 0;
      _edit(() {
        final ids = _cases.map((item) => item.id).whereType<String>().toSet();
        for (final item in decoded) {
          if (item is! Map) continue;
          final record = Map<String, dynamic>.from(item);
          final complaint = record['complaint'];
          final id = record['id'];
          if (complaint is! String ||
              !widget.dataset.scenarios.containsKey(complaint) ||
              id is! String ||
              !RegExp(r'^[\w-]+$').hasMatch(id) ||
              ids.contains(id) ||
              record['st'] is! Map) {
            continue;
          }
          _cases.add(IntakeCase.fromJson(record));
          ids.add(id);
          added++;
        }
      });
      _showMessage('Импортировано случаев: $added.');
    } on FormatException {
      _showMessage('Не удалось прочитать JSON-файл.');
    } on TypeError {
      _showMessage('В JSON найдена запись с неподдерживаемым форматом.');
    } on PlatformException {
      _showMessage('Не удалось открыть выбранный JSON-файл.');
    } on MissingPluginException {
      _showMessage('Импорт файлов недоступен на этой платформе.');
    }
  }

  ThemeData _theme(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: LiquidGlassTheme.seedColor,
      brightness: brightness,
    );
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppDimens.controlRadius),
    );
    final controlStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
        Size(0, AppDimens.controlHeight),
      ),
      padding: const WidgetStatePropertyAll(AppDimens.controlPadding),
      textStyle: const WidgetStatePropertyAll(
        TextStyle(
          fontSize: AppDimens.controlFontSize,
          fontWeight: AppDimens.controlFontWeight,
        ),
      ),
      iconSize: const WidgetStatePropertyAll(AppDimens.iconSize),
      shape: WidgetStatePropertyAll(controlShape),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return ThemeData(
      colorScheme: scheme,
      fontFamily: LiquidGlassTheme.fontFamily,
      useMaterial3: true,
      visualDensity: VisualDensity.standard,
      filledButtonTheme: FilledButtonThemeData(style: controlStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: controlStyle),
      textButtonTheme: TextButtonThemeData(style: controlStyle),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        indicatorColor: scheme.secondaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? LiquidGlassTheme.foreground(brightness)
                : LiquidGlassTheme.mutedForeground(brightness),
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? LiquidGlassTheme.foreground(brightness)
                : LiquidGlassTheme.mutedForeground(brightness),
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: scheme.secondaryContainer,
        selectedIconTheme: IconThemeData(
          color: LiquidGlassTheme.foreground(brightness),
        ),
        unselectedIconTheme: IconThemeData(
          color: LiquidGlassTheme.mutedForeground(brightness),
        ),
        selectedLabelTextStyle: TextStyle(
          color: LiquidGlassTheme.foreground(brightness),
        ),
        unselectedLabelTextStyle: TextStyle(
          color: LiquidGlassTheme.mutedForeground(brightness),
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        filled: true,
        isDense: true,
      ),
    );
  }

  Widget _barAction({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) => AppHeaderIconButton(
    icon: icon,
    label: label,
    mode: _glassMode,
    quality: LiquidGlassTheme.maxQuality(_glassMode, defaultTargetPlatform),
    onPressed: onPressed,
  );

  PreferredSizeWidget _appBar({required bool wide}) {
    final title = Text(
      '🔧 Диагностика приёмки  v7',
      style: TextStyle(
        color: LiquidGlassTheme.foreground(
          _dark ? Brightness.dark : Brightness.light,
        ),
      ),
    );
    final actions = <Widget>[
      // The counter is informative only; with three header actions it no
      // longer fits a phone width, so it is shown on wide layouts.
      if (wide)
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Center(child: Text('${_cases.length} в журнале')),
        ),
      _barAction(
        icon: _dark ? Icons.light_mode : Icons.dark_mode,
        label: _dark ? 'Светлая тема' : 'Тёмная тема',
        onPressed: _toggleTheme,
      ),
      _barAction(
        icon: Icons.blur_on,
        label: 'Настройки жидкого стекла',
        onPressed: _showGlassSettings,
      ),
      _barAction(
        icon: Icons.system_update,
        label: 'Обновления',
        onPressed: _showUpdateSettings,
      ),
    ];
    if (_glassMode == LiquidGlassMode.off) {
      return AppBar(title: title, actions: actions, toolbarHeight: 56);
    }
    return GlassAppBar(
      title: title,
      actions: actions,
      toolbarHeight: 56,
      surfaceStyle: GlassAppBarSurfaceStyle.fullBlur,
      automaticSurfaceVisibility: false,
      backdropTint: _dark
          ? LiquidGlassTheme.darkSurfaceTint
          : LiquidGlassTheme.lightSurfaceTint,
      // The header blurs the whole width of the window on every scroll
      // frame; a smaller sigma keeps the look and costs much less.
      backdropBlurSigma: 12,
      bottomBorder: BorderSide(
        color: _dark ? LiquidGlassTheme.darkRim : LiquidGlassTheme.lightRim,
        width: 0.5,
      ),
    );
  }

  Widget _mobileNavigationBar() {
    return AppBottomNavigationBar(
      selectedIndex: _tab,
      onSelected: (index) => setState(() => _tab = index),
      mode: _glassMode,
      quality: LiquidGlassTheme.maxQuality(_glassMode, defaultTargetPlatform),
    );
  }

  Widget _wideNavigationBody(BuildContext context) {
    final glassEnabled = _glassMode != LiquidGlassMode.off;
    final quality = LiquidGlassTheme.maxQuality(
      _glassMode,
      defaultTargetPlatform,
    );
    final destinations = [
      (Icons.assignment_outlined, Icons.assignment, 'Приёмка'),
      (Icons.history, Icons.history, 'Журнал'),
      (Icons.bar_chart, Icons.bar_chart, 'Статистика'),
      (Icons.info_outline, Icons.info_outline, 'О тестере'),
    ];
    final navigationRail = SizedBox(
      width: LiquidGlassTheme.sidebarWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < destinations.length; index++)
            GlassSidebarDestination(
              key: ValueKey('navigation-${destinations[index].$3}'),
              icon: destinations[index].$1,
              selectedIcon: destinations[index].$2,
              label: destinations[index].$3,
              selected: index == _tab,
              mode: _glassMode,
              quality: quality,
              onPressed: () => setState(() => _tab = index),
            ),
        ],
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: _currentScreen(context, wide: true),
          ),
        ),
        Positioned(
          top: 12,
          left: LiquidGlassTheme.sidebarInset,
          bottom: 12,
          child: GlassSidebar(
            vertical: true,
            enabled: glassEnabled,
            quality: quality,
            child: navigationRail,
          ),
        ),
      ],
    );
  }

  Widget _ambientBackground(Widget? child) {
    final colors = _dark
        ? LiquidGlassTheme.darkBackdropBase
        : LiquidGlassTheme.lightBackdropBase;
    final blue = _dark
        ? LiquidGlassTheme.darkBackdropBlue
        : LiquidGlassTheme.lightBackdropBlue;
    final violet = _dark
        ? LiquidGlassTheme.darkBackdropViolet
        : LiquidGlassTheme.lightBackdropViolet;
    final rose = _dark
        ? LiquidGlassTheme.darkBackdropRose
        : LiquidGlassTheme.lightBackdropRose;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
        ),
        Positioned(top: -150, right: -90, child: _ambientGlow(blue, 420)),
        Positioned(top: 100, left: -180, child: _ambientGlow(violet, 420)),
        Positioned(bottom: -240, right: -180, child: _ambientGlow(rose, 460)),
        Positioned(
          bottom: -180,
          left: -150,
          child: _ambientGlow(
            (_dark
                    ? LiquidGlassTheme.darkBackdropCyan
                    : LiquidGlassTheme.lightBackdropCyan)
                .withValues(alpha: _dark ? 0.14 : 0.18),
            460,
          ),
        ),
        if (child != null)
          Material(type: MaterialType.transparency, child: child),
      ],
    );
  }

  Widget _ambientGlow(Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );

  @override
  Widget build(BuildContext context) => GlassAdaptiveScope(
    minQuality: GlassQuality.minimal,
    // The budget has to match the panel: a fixed 12 ms is below the 16.7 ms a
    // 60 Hz screen gives us, so the sustained check would degrade the shader
    // glass on every 60 Hz device and the "full" mode would look frosted.
    targetFrameMs: (1000 / (_displayMode.currentHz ?? 60)).round(),
    warmupPremiumThresholdMs: 16,
    warmupStandardThresholdMs: 24,
    maxQuality: LiquidGlassTheme.maxQuality(_glassMode, defaultTargetPlatform),
    // Frost is the most expensive part of premium glass. Dropping it first
    // keeps the lens, rim and highlight while restoring the frame budget on
    // weak devices, before stepping all the way down to standard.
    frostStep: true,
    onQualityChanged: (from, to) {
      _effectiveGlassQuality = to;
      if (to != from) {
        debugPrint('Жидкое стекло: качество $from → $to (автоматически).');
      }
    },
    child: MaterialApp(
      title: 'Диагностика приёмки',
      scaffoldMessengerKey: _messengerKey,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => _ambientBackground(child),
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      home: !_ready
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;
                return Scaffold(
                  backgroundColor: Colors.transparent,
                  extendBody: !wide,
                  appBar: _appBar(wide: wide),
                  body: wide
                      ? _wideNavigationBody(context)
                      : _currentScreen(context, wide: false),
                  bottomNavigationBar: wide ? null : _mobileNavigationBar(),
                );
              },
            ),
      navigatorKey: _navigatorKey,
    ),
  );

  Widget _currentScreen(BuildContext context, {required bool wide}) {
    final Widget page = switch (_tab) {
      0 => _intakeScreen(wide: wide),
      1 => _journalScreen(context, wide: wide),
      2 => _statsScreen(context, wide: wide),
      _ => _aboutScreen(context, wide: wide),
    };
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : LiquidGlassTheme.screenTransitionDuration,
      transitionBuilder: (child, animation) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.025),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(_tab), child: page),
    );
  }

  Widget _entrance(String id, int index, Widget child) =>
      AppEntrance(key: ValueKey('entrance-$id'), index: index, child: child);

  EdgeInsets _screenScrollPadding({required bool wide}) {
    return EdgeInsets.fromLTRB(
      wide
          ? LiquidGlassTheme.sidebarInset +
                LiquidGlassTheme.sidebarWidth +
                LiquidGlassTheme.sidebarContentGap
          : 16,
      16,
      16,
      wide ? 16 : LiquidGlassTheme.bottomBarScrollInset,
    );
  }

  Widget _intakeScreen({required bool wide}) => LayoutBuilder(
    builder: (context, constraints) {
      final twoColumns = constraints.maxWidth >= 880;
      final form = _formContent(context);
      final result = RepaintBoundary(child: _resultContent(context));
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: SingleChildScrollView(
            key: const ValueKey('intake-screen-scroll'),
            padding: _screenScrollPadding(wide: wide),
            child: twoColumns
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 11, child: form),
                      const SizedBox(width: 16),
                      Expanded(flex: 9, child: result),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [form, result],
                  ),
          ),
        ),
      );
    },
  );

  Widget _formContent(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _entrance('device', 0, _deviceCard(context)),
      _entrance('client', 1, _clientCard(context)),
      _entrance('shared', 2, _sharedCard(context)),
      _entrance('calculator', 3, _calculatorCard()),
      _entrance(
        'checks',
        4,
        AppAnimatedCollapse(
          expanded: _draft.complaint.isNotEmpty,
          child: _draft.complaint.isEmpty
              ? const SizedBox.shrink()
              : _checksCard(context),
        ),
      ),
      _entrance(
        'intake-actions',
        5,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _saveCase(),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Сохранить в журнал'),
            ),
            OutlinedButton(
              onPressed: _loadExample,
              child: const Text('Пример'),
            ),
            OutlinedButton.icon(
              onPressed: _clearDraft,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Очистить'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
    ],
  );

  Widget _deviceCard(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '1. Аппарат и обращение',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 300,
                child: Autocomplete<String>(
                  key: ValueKey(_formRevision),
                  initialValue: TextEditingValue(text: _draft.model),
                  optionsBuilder: (value) {
                    if (value.text.isEmpty) {
                      return widget.dataset.models;
                    }
                    return widget.dataset.models.where(
                      (model) => model.toLowerCase().contains(
                        value.text.toLowerCase(),
                      ),
                    );
                  },
                  onSelected: (value) => _edit(() {
                    _draft.model = value;
                    _autoPlatform();
                  }),
                  fieldViewBuilder:
                      (context, controller, focusNode, onFieldSubmitted) =>
                          TextField(
                            controller: controller,
                            focusNode: focusNode,
                            minLines: 1,
                            decoration: const InputDecoration(
                              labelText: 'Модель',
                              hintText: 'выберите или введите вручную',
                            ),
                            onChanged: (value) => _edit(() {
                              _draft.model = value;
                              _autoPlatform();
                            }),
                          ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final current =
                      DateTime.tryParse(_draft.date) ?? DateTime.now();
                  final navigatorContext = _navigatorKey.currentContext;
                  if (navigatorContext == null) {
                    _showMessage('Экран ещё загружается. Попробуйте снова.');
                    return;
                  }
                  final selected = await showAppDatePicker(
                    context: navigatorContext,
                    initialDate: current,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    title: 'Дата приёма',
                  );
                  if (selected != null) {
                    _edit(
                      () => _draft.date =
                          '${selected.year.toString().padLeft(4, '0')}-'
                          '${selected.month.toString().padLeft(2, '0')}-'
                          '${selected.day.toString().padLeft(2, '0')}',
                    );
                  }
                },
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(_draft.date),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: ValueKey('desc-$_formRevision'),
            initialValue: _draft.description,
            decoration: const InputDecoration(
              labelText: 'Жалоба клиента своими словами',
              hintText: 'например: заряжает, только если пошевелить кабель',
            ),
            onChanged: (value) => _edit(() => _draft.description = value),
          ),
          const SizedBox(height: 10),
          Text(
            'Обращение клиента',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: widget.dataset.scenarios.values.map((scenario) {
              final selected = _draft.complaint == scenario.name;
              return AppPillButton(
                label: scenario.name,
                leading: Text(scenario.icon),
                mode: _glassMode,
                quality: LiquidGlassTheme.maxQuality(
                  _glassMode,
                  defaultTargetPlatform,
                ),
                selected: selected,
                onPressed: () => _selectComplaint(scenario.name),
              );
            }).toList(),
          ),
        ],
      ),
    ),
  );

  Widget _clientCard(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Клиент и аппарат',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          AppSelectField(
            label: 'Платформа',
            icon: Icons.devices_outlined,
            value:
                const {'', 'iOS', 'Android', 'Другое'}.contains(_draft.platform)
                ? _draft.platform
                : '',
            options: const [
              OverlayOption(value: '', label: '—'),
              OverlayOption(value: 'iOS', label: 'iOS'),
              OverlayOption(value: 'Android', label: 'Android'),
              OverlayOption(value: 'Другое', label: 'Другое'),
            ],
            onChanged: (value) => _edit(() => _draft.platform = value ?? ''),
          ),
          const SizedBox(height: 8),
          ..._extraFields.map((field) {
            if (field.$1 == 'consent') {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppSelectField(
                  label: field.$2,
                  value:
                      const {
                        '',
                        'Согласие на вскрытие получено',
                        'Клиент отказался от вскрытия',
                      }.contains(_draft.extra[field.$1])
                      ? _draft.extra[field.$1] ?? ''
                      : '',
                  options: const [
                    OverlayOption(value: '', label: '—'),
                    OverlayOption(
                      value: 'Согласие на вскрытие получено',
                      label: 'Согласие на вскрытие получено',
                    ),
                    OverlayOption(
                      value: 'Клиент отказался от вскрытия',
                      label: 'Клиент отказался от вскрытия',
                    ),
                  ],
                  onChanged: (value) =>
                      _edit(() => _draft.extra[field.$1] = value ?? ''),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextFormField(
                key: ValueKey('${field.$1}-$_formRevision'),
                initialValue: _draft.extra[field.$1],
                decoration: InputDecoration(labelText: field.$2),
                onChanged: (value) =>
                    _edit(() => _draft.extra[field.$1] = value),
              ),
            );
          }),
        ],
      ),
    ),
  );

  Widget _sharedCard(BuildContext context) {
    final done = widget.dataset.shared
        .where((key) => _engine.isKnown(_draft.answers[key]))
        .length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '2. Осмотр при клиенте',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Chip(label: Text('$done / 8')),
              ],
            ),
            const Text('Только то, что видно и проверяется без вскрытия.'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _edit(() {
                  for (final key in widget.dataset.shared) {
                    if (!_engine.isKnown(_draft.answers[key])) {
                      _draft.answers[key] = 'нет';
                    }
                  }
                }),
                child: const Text('Всё из осмотра: «нет»'),
              ),
            ),
            ...widget.dataset.shared.map(
              (key) => _questionRow(key, const [
                'не проверено',
                'да',
                'нет',
              ], scrollTarget: false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _calculatorCard() => _CalculatorCard(
    onPut: (voltage, amps) {
      if (_draft.complaint.isEmpty) {
        _showMessage('Сначала выберите обращение клиента.');
        return;
      }
      final questions = widget.dataset.scenarios[_draft.complaint]!.questions;
      final voltageQuestion = _firstOrNull(
        questions.where((question) => question.kind == 'v'),
      );
      final currentQuestion = _firstOrNull(
        questions.where((question) => question.kind == 'a'),
      );
      if (voltageQuestion == null && currentQuestion == null) {
        _showMessage('В этом обращении нет полей для В и А.');
        return;
      }
      if (voltage == null && amps == null) {
        _showMessage('Введите напряжение или ток в калькулятор.');
        return;
      }
      _edit(() {
        if (voltageQuestion != null && voltage != null) {
          _draft.answers[voltageQuestion.label] = voltage;
        }
        if (currentQuestion != null && amps != null) {
          _draft.answers[currentQuestion.label] = amps;
        }
        _formRevision++;
      });
      _showMessage('Значения подставлены в проверки.');
    },
  );

  Widget _checksCard(BuildContext context) {
    if (_draft.complaint.isEmpty) return const SizedBox.shrink();
    final questions = widget.dataset.scenarios[_draft.complaint]!.questions;
    final answered = questions
        .where((item) => _engine.isKnown(_draft.answers[item.label]))
        .length;
    final filtered = questions.where((item) {
      final known = _engine.isKnown(_draft.answers[item.label]);
      return _questionFilter == 0 ||
          (_questionFilter == 1 && !known) ||
          (_questionFilter == 2 && known);
    }).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '3. Проверки: ${_draft.complaint}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Chip(label: Text('$answered / ${questions.length}')),
              ],
            ),
            const SizedBox(height: 8),
            AppSegmentedControl(
              key: const ValueKey('question-filter'),
              options: const ['Все', 'Не проверено', 'Отмеченные'],
              selectedIndex: _questionFilter,
              onSelected: (index) => setState(() => _questionFilter = index),
              mode: _glassMode,
              quality: LiquidGlassTheme.maxQuality(
                _glassMode,
                defaultTargetPlatform,
              ),
            ),
            const SizedBox(height: 8),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Нет проверок по выбранному фильтру.'),
              ),
            ...filtered.map((question) {
              return _questionRow(
                question.label,
                question.isBoolean
                    ? const ['не проверено', 'да', 'нет']
                    : question.isNumeric
                    ? null
                    : question.choices,
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _questionRow(
    String label,
    List<String>? choices, {
    bool scrollTarget = true,
  }) => Padding(
    key: scrollTarget
        ? _questionKeys.putIfAbsent(label, () => GlobalKey())
        : null,
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 560
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label),
                const SizedBox(height: 6),
                _questionControl(label, choices),
              ],
            )
          : Row(
              children: [
                Expanded(child: Text(label)),
                const SizedBox(width: 8),
                Flexible(child: _questionControl(label, choices)),
              ],
            ),
    ),
  );

  Widget _questionControl(String label, List<String>? choices) {
    final question = _draft.complaint.isEmpty
        ? null
        : _firstOrNull(
            widget.dataset.scenarios[_draft.complaint]!.questions.where(
              (item) => item.label == label,
            ),
          );
    if (choices == null || (question?.isNumeric ?? false)) {
      final value = _draft.answers[label]?.toString() ?? '';
      return SizedBox(
        width: 132,
        child: TextFormField(
          key: ValueKey('question-$label-$_formRevision'),
          initialValue: value,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d.,\-]')),
          ],
          decoration: InputDecoration(
            isDense: true,
            hintText: '—',
            suffixText: question?.kind == 'v'
                ? 'В'
                : question?.kind == 'a'
                ? 'А'
                : null,
          ),
          onChanged: (text) {
            final value = _parseFiniteNumber(text);
            _setAnswer(label, text.isEmpty ? null : value);
          },
        ),
      );
    }
    final storedValue = _draft.answers[label]?.toString();
    final selected = storedValue != null && choices.contains(storedValue)
        ? storedValue
        : choices.first;
    final isYesNo =
        choices.length == 3 &&
        choices.contains('да') &&
        choices.contains('нет');
    if (!isYesNo) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<String>(
          key: ValueKey('answer-$label'),
          segments: choices
              .map(
                (value) => ButtonSegment<String>(
                  value: value,
                  label: Text(
                    value == 'не проверено' || value == 'не замерено'
                        ? '—'
                        : value,
                  ),
                ),
              )
              .toList(),
          selected: {selected},
          showSelectedIcon: false,
          onSelectionChanged: (values) => _setAnswer(label, values.first),
        ),
      );
    }
    return AppSegmentedControl(
      key: ValueKey('answer-$label'),
      options: choices
          .map(
            (value) =>
                value == 'не проверено' || value == 'не замерено' ? '—' : value,
          )
          .toList(),
      selectedIndex: choices.indexOf(selected),
      onSelected: (index) => _setAnswer(label, choices[index]),
      mode: _glassMode,
      quality: LiquidGlassTheme.maxQuality(_glassMode, defaultTargetPlatform),
      selectedValue: selected,
    );
  }

  Widget _resultContent(BuildContext context) {
    final theme = Theme.of(context);
    if (_draft.complaint.isEmpty) {
      return _entrance(
        'empty-result',
        0,
        const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Результат', style: TextStyle(fontSize: 18)),
                SizedBox(height: 8),
                Text(
                  'Выберите обращение клиента: появятся нужные проверки и наиболее вероятные причины.',
                ),
              ],
            ),
          ),
        ),
      );
    }
    final calibration = _engine.calibFor(
      _draft.complaint,
      _draft.model,
      _cases,
      excludeId: _draft.id,
    );
    final evaluation = _engine.evaluate(
      _draft.complaint,
      _draft.answers,
      calibration,
    );
    final actText = _actText(evaluation);
    if (!_actFocus.hasFocus && _actController.text != actText) {
      _actController.value = TextEditingValue(
        text: actText,
        selection: TextSelection.collapsed(offset: actText.length),
      );
    }
    final ranked = evaluation.ranked;
    final top = ranked.first;
    final alternative = ranked.length > 1 ? ranked[1] : null;
    final totalExp = ranked.fold<double>(
      0,
      (sum, item) => sum + math.exp(item.score / 2),
    );
    final nextChecks = _engine.suggestNextChecks(
      evaluation.scenario,
      _draft.answers,
      ranked,
    );
    final alerts = <Widget>[];
    if (_draft.answers['Корпус вздут или дисплей приподнят'] == 'да') {
      alerts.add(
        _notice(
          color: theme.colorScheme.error,
          text: '⚠️ Вздутие АКБ: не оставлять на зарядке; предупредить клиента о риске при разборке.',
        ),
      );
    }
    if (_draft.answers['Следы влаги'] == 'да' ||
        _draft.answers['Индикатор влаги сработал'] == 'да') {
      alerts.add(
        _notice(
          color: LiquidGlassTheme.warning(theme.brightness),
          text: '💧 Следы влаги: согласовать чистку после вскрытия и риск скрытых дефектов; предупредить о сохранности данных.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...alerts.asMap().entries.map(
          (entry) =>
              _entrance('result-alert-${entry.key}', entry.key, entry.value),
        ),
        if (evaluation.answered < evaluation.minimum)
          _resultCard(
            context,
            title: 'Результат',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Заполнено ${evaluation.answered} из ${evaluation.total}. Для вывода нужно минимум ${evaluation.minimum} отметки.',
                ),
                const SizedBox(height: 8),
                TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: 0,
                    end: (evaluation.answered / evaluation.minimum)
                        .clamp(0, 1)
                        .toDouble(),
                  ),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) =>
                      LinearProgressIndicator(value: value),
                ),
              ],
            ),
          )
        else if (top.score < 4)
          _resultCard(
            context,
            title: 'Пока не различить',
            child: Text(
              'Лучшая версия: ${top.name} (${_format(top.score)} б., порог — 4 б.). Отметьте ещё несколько проверок.',
            ),
            warning: true,
          )
        else ...[
          _hypothesisCard(
            context,
            title:
                alternative != null &&
                    top.score - alternative.score < 3 &&
                    alternative.score >= 4
                ? 'Две версии идут вровень'
                : 'Наиболее вероятная причина',
            hypothesis: top,
            next: evaluation.scenario.hypothesisByName[top.name]!.next,
            warning:
                alternative != null &&
                top.score - alternative.score < 3 &&
                alternative.score >= 4,
            hero: true,
          ),
          if (alternative != null &&
              top.score - alternative.score < 3 &&
              alternative.score >= 4)
            _hypothesisCard(
              context,
              title: 'Конкурирующая версия',
              hypothesis: alternative,
              next:
                  evaluation.scenario.hypothesisByName[alternative.name]!.next,
            )
          else if (alternative != null && alternative.score >= 3)
            _resultCard(
              context,
              title: 'Альтернатива',
              child: Text(
                '${alternative.name} · ${_format(alternative.score)} б.\n\n'
                '${evaluation.scenario.hypothesisByName[alternative.name]!.next}',
              ),
            ),
        ],
        if (nextChecks.isNotEmpty)
          _entrance(
            'result-next-checks',
            3,
            Card(
              color: theme.colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Что проверить следующим для уточнения:'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: nextChecks
                          .map(
                            (key) => ActionChip(
                              backgroundColor:
                                  theme.colorScheme.surfaceContainerHighest,
                              label: Text(
                                key,
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              onPressed: () => _jumpToCheck(key),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        _entrance(
          'result-all-hypotheses',
          4,
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Все версии',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Chip(
                        label: Text(
                          '${evaluation.answered} / ${evaluation.total} '
                          '(${(evaluation.answered / evaluation.total * 100).round()}%)',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...ranked.map((item) {
                    final share = math.exp(item.score / 2) / totalExp;
                    final barMax = ranked
                        .map((item) => item.score.abs())
                        .fold<double>(1, (a, b) => math.max(a, b).toDouble());
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(item.name)),
                              Text(
                                '${_format(item.score)} б. · ~${(share * 100).round()}%',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: (item.score / barMax).clamp(0, 1).toDouble(),
                            ),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 400),
                            builder: (context, value, _) =>
                                LinearProgressIndicator(
                                  value: value,
                                  minHeight: 8,
                                  color: item == top && item.score >= 4
                                      ? LiquidGlassTheme.success(
                                          theme.brightness,
                                        )
                                      : null,
                                ),
                          ),
                          AppExpansionSection(
                            title: 'Почему такой балл',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: item.reasons
                                  .map(
                                    (reason) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: AppTokens.space1,
                                      ),
                                      child: Text(
                                        '${reason.points > 0 ? '+' : ''}${_format(reason.points)} · ${reason.text}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodyMedium,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  Text(
                    'Баллы ранжируют версии; «~%» — относительная доля, не вероятность. '
                    'Калибровка: ${calibration.count} подтверждённых по обращению'
                    '${calibration.modelCount == 0 ? '' : ', по модели — ${calibration.modelCount}'}.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
        _entrance(
          'result-act',
          5,
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Запись для акта приёмки',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _actController,
                    focusNode: _actFocus,
                    minLines: 7,
                    maxLines: 12,
                    decoration: const InputDecoration(),
                    onChanged: (value) {
                      _draft.actText = value;
                      unawaited(_persist());
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _copyAct(_actController.text),
                        icon: const Icon(Icons.copy),
                        label: const Text('Копировать текст акта'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _printAct(_actController.text),
                        icon: const Icon(Icons.print_outlined),
                        label: const Text('Печать'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _journalScreen(BuildContext context, {required bool wide}) {
    final all = [..._cases]
      ..sort((a, b) => (b.timestamp ?? 0).compareTo(a.timestamp ?? 0));
    final confirmed = all.where((item) => item.confirmed.isNotEmpty).length;
    final models = all
        .map((item) => item.model.trim().toLowerCase())
        .where((item) => item.isNotEmpty)
        .toSet()
        .length;
    final query = _journalSearch.trim().toLowerCase();
    final filtered = all.where((item) {
      if (_journalComplaint.isNotEmpty && item.complaint != _journalComplaint) {
        return false;
      }
      if (_journalStatus == 'Открытые' && item.confirmed.isNotEmpty) {
        return false;
      }
      if (_journalStatus == 'Подтверждённые' && item.confirmed.isEmpty) {
        return false;
      }
      if (query.isNotEmpty &&
          ![
            item.model,
            item.complaint,
            item.description,
            item.confirmed,
            item.basis,
          ].join(' ').toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();
    final backupDays = _lastExport == null
        ? null
        : DateTime.now()
              .difference(DateTime.fromMillisecondsSinceEpoch(_lastExport!))
              .inDays;
    final showBackup =
        all.isNotEmpty && (backupDays == null || backupDays >= 7);
    const headerItems = 3;
    return RepaintBoundary(
      // A builder keeps the list lazy: with a large journal only the visible
      // cards build, so switching tabs no longer evaluates every saved case.
      child: ListView.builder(
        padding: _screenScrollPadding(wide: wide),
        itemCount: headerItems + filtered.length,
        itemBuilder: (context, index) {
          if (index == 0) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth < 680 ? 2 : 4;
                final metrics = [
                  ('Всего случаев', '${all.length}'),
                  ('Подтверждено', '$confirmed'),
                  ('Уникальных моделей', '$models'),
                ];
                return _metricGrid(
                  context,
                  columns: columns,
                  metrics: metrics,
                );
              },
            );
          }
          if (index == 1) {
            if (!showBackup) return const SizedBox.shrink();
            return _notice(
              color: LiquidGlassTheme.warning(Theme.of(context).brightness),
              text: backupDays == null
                  ? 'Напоминание: резервная копия журнала ещё не создавалась.'
                  : 'Напоминание: сделайте резервную копию — последний экспорт был $backupDays дн. назад.',
            );
          }
          if (index == 2) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Журнал',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(width: AppTokens.space1),
                            IconButton(
                              tooltip: 'Действия с журналом',
                              icon: const Icon(Icons.more_vert),
                              onPressed: _showJournalActions,
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            AppPillButton(
                              label: 'Экспорт JSON',
                              mode: _glassMode,
                              quality: LiquidGlassTheme.maxQuality(
                                _glassMode,
                                defaultTargetPlatform,
                              ),
                              onPressed: _exportJson,
                            ),
                            AppPillButton(
                              label: 'Экспорт CSV',
                              mode: _glassMode,
                              quality: LiquidGlassTheme.maxQuality(
                                _glassMode,
                                defaultTargetPlatform,
                              ),
                              onPressed: _exportCsv,
                            ),
                            AppPillButton(
                              label: 'Импорт JSON',
                              mode: _glassMode,
                              quality: LiquidGlassTheme.maxQuality(
                                _glassMode,
                                defaultTargetPlatform,
                              ),
                              onPressed: _importJson,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _journalSearchController,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Поиск по модели, обращению, жалобе...',
                      ),
                      onChanged: (value) =>
                          setState(() => _journalSearch = value),
                    ),
                    const SizedBox(height: 8),
                    AppSelectField(
                      label: 'Статус',
                      icon: Icons.filter_alt_outlined,
                      value: _journalStatus,
                      options: const [
                        OverlayOption(value: 'Все', label: 'Все'),
                        OverlayOption(value: 'Открытые', label: 'Открытые'),
                        OverlayOption(
                          value: 'Подтверждённые',
                          label: 'Подтверждённые',
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _journalStatus = value ?? 'Все'),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    AppSelectField(
                      label: 'Обращение',
                      icon: Icons.category_outlined,
                      value: _journalComplaint,
                      options: [
                        const OverlayOption(
                          value: '',
                          label: 'Все обращения',
                        ),
                        ...widget.dataset.scenarios.keys.map(
                          (name) => OverlayOption(value: name, label: name),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _journalComplaint = value ?? ''),
                    ),
                    const Divider(),
                    if (_selectionMode)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppTokens.space2,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Выбрано: ${_selectedCaseIds.length}',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            TextButton(
                              onPressed: _exitSelection,
                              child: const Text('Отмена'),
                            ),
                            const SizedBox(width: AppTokens.space2),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTokens.danger(
                                  Theme.of(context).brightness,
                                ),
                                foregroundColor: AppTokens.onColor(
                                  AppTokens.danger(
                                    Theme.of(context).brightness,
                                  ),
                                ),
                              ),
                              onPressed: _selectedCaseIds.isEmpty
                                  ? null
                                  : () async {
                                      final selected = _cases
                                          .where(
                                            (item) => _selectedCaseIds.contains(
                                              _caseKey(item),
                                            ),
                                          )
                                          .toList(growable: false);
                                      await _deleteCases(selected);
                                    },
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Удалить'),
                            ),
                          ],
                        ),
                      ),
                    if (filtered.isEmpty)
                      _emptyJournal(context, all.isEmpty),
                  ],
                ),
              ),
            );
          }
          final entryIndex = index - headerItems;
          final item = filtered[entryIndex];
          return _entrance(
            'journal-item-${item.id ?? entryIndex}',
            entryIndex,
            _journalItem(context, item),
          );
        },
      ),
    );
  }

  void _jumpToCheck(String key) {
    setState(() => _questionFilter = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _questionKeys[key]?.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          alignment: 0.35,
        );
      }
    });
  }

  Widget _emptyJournal(BuildContext context, bool journalIsEmpty) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            journalIsEmpty ? Icons.inbox_outlined : Icons.search_off,
            size: AppTokens.space10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            journalIsEmpty
                ? 'Журнал пока пуст'
                : 'По фильтрам ничего не найдено',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            journalIsEmpty
                ? 'Заполните приёмку и нажмите «Сохранить в журнал» — записи '
                      'появятся здесь, а статистика начнёт собираться.'
                : 'Измените поиск или сбросьте фильтры, чтобы увидеть записи.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          if (journalIsEmpty) ...[
            const SizedBox(height: AppTokens.space4),
            FilledButton.icon(
              onPressed: () => setState(() => _tab = 0),
              icon: const Icon(Icons.assignment_outlined),
              label: const Text('Перейти к приёмке'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showJournalActions() async {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    final action = await showAppSelect(
      context: context,
      title: 'Журнал',
      options: const [
        OverlayOption(
          value: 'select',
          label: 'Выбрать записи',
          icon: Icons.checklist,
        ),
        OverlayOption(
          value: 'clear',
          label: 'Очистить журнал',
          icon: Icons.delete_sweep_outlined,
        ),
      ],
    );
    if (!mounted) return;
    if (action == 'select') {
      setState(() => _selectionMode = true);
    } else if (action == 'clear') {
      await _clearJournal();
    }
  }

  Widget _journalItem(BuildContext context, IntakeCase item) {
    final evaluation = _engine.evaluate(item.complaint, item.answers);
    final actText = _caseActText(item);
    final forecast =
        evaluation.answered >= evaluation.minimum &&
            evaluation.ranked.first.score >= 4
        ? evaluation.ranked.first.name
        : '—';
    final theme = Theme.of(context);
    final key = _caseKey(item);
    final selected = _selectedCaseIds.contains(key);
    final panel = AppExpandablePanel(
      key: ValueKey('journal-expand-${item.id ?? item.date}-${item.model}'),
      title: Text(
        '${item.date} · ${item.model.isEmpty ? '—' : item.model}',
        style: theme.textTheme.titleSmall,
      ),
      subtitle: Text('${item.complaint} · прогноз: $forecast'),
      trailing: Chip(
        label: Text(item.confirmed.isEmpty ? 'открыт' : item.confirmed),
        backgroundColor: item.confirmed.isEmpty
            ? theme.colorScheme.tertiaryContainer
            : theme.colorScheme.secondaryContainer,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(actText),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _copyAct(actText),
                icon: const Icon(Icons.copy),
                label: const Text('Копировать акт'),
              ),
              OutlinedButton.icon(
                onPressed: () => _printAct(actText),
                icon: const Icon(Icons.print_outlined),
                label: const Text('Печать акта'),
              ),
              OutlinedButton(
                onPressed: () => _openCase(item),
                child: const Text('Открыть'),
              ),
              OutlinedButton(
                onPressed: () => _saveCase(existing: item),
                child: const Text('Подтвердить'),
              ),
              IconButton(
                tooltip: 'Удалить запись',
                onPressed: () => _removeCase(item),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    );

    // Long press starts multi-selection; a swipe deletes with confirmation.
    return Dismissible(
      key: ValueKey('journal-row-$key'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space5),
        margin: const EdgeInsets.only(bottom: AppTokens.space3),
        decoration: BoxDecoration(
          color: AppTokens.danger(theme.brightness),
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.delete_outline,
              color: AppTokens.onColor(AppTokens.danger(theme.brightness)),
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              'Удалить',
              style: TextStyle(
                color: AppTokens.onColor(AppTokens.danger(theme.brightness)),
                fontWeight: AppTokens.weightSemibold,
              ),
            ),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        await _removeCase(item);
        // The list already changed; never let Dismissible remove the row.
        return false;
      },
      child: GestureDetector(
        onLongPress: () => _startSelection(item),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_selectionMode)
              Padding(
                padding: const EdgeInsets.only(top: AppTokens.space4),
                child: Checkbox(
                  value: selected,
                  semanticLabel: 'Выбрать запись ${item.date}',
                  onChanged: (_) => _toggleSelection(item),
                ),
              ),
            Expanded(
              child: GestureDetector(
                onTap: _selectionMode ? () => _toggleSelection(item) : null,
                child: panel,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statsScreen(BuildContext context, {required bool wide}) {
    final scenarios = widget.dataset.scenarios.values.toList(growable: false);
    final stats = _scenarioStatsCache ??= {
      for (final scenario in scenarios)
        scenario.name: _computeScenarioStats(scenario),
    };
    var evaluatedTotal = 0;
    var topOneTotal = 0;
    var topTwoTotal = 0;
    for (final item in stats.values) {
      evaluatedTotal += item.evaluated;
      topOneTotal += item.topOne;
      topTwoTotal += item.topTwo;
    }
    return RepaintBoundary(
      // Scenario cards build lazily; their numbers come from the cache above,
      // so opening the tab no longer evaluates every saved case.
      child: ListView.builder(
        padding: _screenScrollPadding(wide: wide),
        itemCount: scenarios.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth < 680 ? 2 : 4;
                  return _metricGrid(
                    context,
                    columns: columns,
                    metrics: [
                      ('Оценено случаев', '$evaluatedTotal'),
                      (
                        'Точность Топ-1',
                        evaluatedTotal == 0
                            ? '—'
                            : '${(topOneTotal / evaluatedTotal * 100).round()}%',
                      ),
                      (
                        'Точность Топ-2',
                        evaluatedTotal == 0
                            ? '—'
                            : '${(topTwoTotal / evaluatedTotal * 100).round()}%',
                      ),
                      ('Сценариев', '${widget.dataset.scenarios.length}'),
                    ],
                  );
                },
              ),
            );
          }
          final scenario = scenarios[index - 1];
          return _entrance(
            'stats-${scenario.name}',
            index - 1,
            _statsScenarioCard(context, scenario, stats[scenario.name]!),
          );
        },
      ),
    );
  }

  /// Computes the hit-rate numbers for one scenario.
  ///
  /// Called once per scenario and cached until the journal changes: the
  /// previous implementation re-evaluated every confirmed case on every
  /// rebuild of the statistics tab.
  _ScenarioStats _computeScenarioStats(DiagnosticScenario scenario) {
    final confirmedCases = _cases
        .where(
          (item) =>
              item.complaint == scenario.name && item.confirmed.isNotEmpty,
        )
        .toList(growable: false);
    final calibration = _engine.calibFor(scenario.name, '', confirmedCases);
    final totalPrior = scenario.hypotheses.fold<double>(
      0,
      (sum, item) => sum + item.prior,
    );
    var evaluated = 0;
    var topOne = 0;
    var topTwo = 0;
    final misses = <String>[];
    for (final item in confirmedCases) {
      final result = _engine.evaluate(scenario.name, item.answers);
      if (result.answered < result.minimum) continue;
      evaluated++;
      if (result.ranked.first.name == item.confirmed) topOne++;
      if (result.ranked.take(2).any((entry) => entry.name == item.confirmed)) {
        topTwo++;
      }
      if (result.ranked.first.name != item.confirmed) {
        misses.add(
          '${item.date} ${item.model}: тестер — ${result.ranked.first.name}, '
          'подтверждено — ${item.confirmed}',
        );
      }
    }
    return _ScenarioStats(
      confirmedCount: confirmedCases.length,
      hypothesisRows: [
        for (final hypothesis in scenario.hypotheses)
          (
            hypothesis.name,
            _hypothesisCalibrationText(
              hypothesis: hypothesis,
              totalPrior: totalPrior,
              calibration: calibration,
            ),
          ),
      ],
      evaluated: evaluated,
      topOne: topOne,
      topTwo: topTwo,
      misses: List.unmodifiable(misses),
    );
  }

  String _hypothesisCalibrationText({
    required Hypothesis hypothesis,
    required double totalPrior,
    required Calibration calibration,
  }) {
    final prior = hypothesis.prior / totalPrior;
    final observed = calibration.all[hypothesis.name] ?? 0;
    final current = (widget.dataset.alpha * prior + observed) /
        (widget.dataset.alpha + calibration.count);
    return 'Старт ${(prior * 100).round()}% · '
        'подтверждено $observed · '
        'сейчас ${(current * 100).round()}%';
  }

  Widget _statsScenarioCard(
    BuildContext context,
    DiagnosticScenario scenario,
    _ScenarioStats stats,
  ) => AppExpandablePanel(
    title: Text('${scenario.icon} ${scenario.name}'),
    subtitle: Text('Подтверждено: ${stats.confirmedCount}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in stats.hypothesisRows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(row.$1),
            subtitle: Text(row.$2),
          ),
        if (stats.evaluated > 0)
          Text(
            'Попадание тестера: топ-1 — ${stats.topOne} из ${stats.evaluated} '
            '(${(stats.topOne / stats.evaluated * 100).round()}%), '
            'топ-2 — ${stats.topTwo} из ${stats.evaluated} '
            '(${(stats.topTwo / stats.evaluated * 100).round()}%).',
          )
        else
          const Text(
            'Нет подтверждённых случаев с достаточным числом проверок.',
          ),
        if (stats.misses.isNotEmpty)
          AppExpandablePanel(
            title: Text('Промахи (${stats.misses.length})'),
            child: Column(
              children: [
                for (final item in stats.misses)
                  ListTile(contentPadding: EdgeInsets.zero, title: Text(item)),
              ],
            ),
          ),
      ],
    ),
  );

  String _refreshPolicyLabel(RefreshPolicy policy) => switch (policy) {
    RefreshPolicy.auto => 'Авто',
    RefreshPolicy.max => 'Максимум',
    RefreshPolicy.sixty => '60 Гц',
  };

  /// Explains the options with the rates this panel actually has.
  String get _refreshPolicyHint {
    final max = _displayMode.maxHz;
    return [
      'Авто (адаптивная) — частоту выбирает система',
      if (max != null && max > 60) 'Максимум — ${max.round()} Гц',
      '60 Гц — экономит заряд',
    ].join(' · ');
  }

  Widget _displayInfoRow(BuildContext context, String label, String value) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppTokens.space1),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontWeight: AppTokens.weightSemibold,
              ),
            ),
          ],
        ),
      );

  Widget _aboutScreen(BuildContext context, {required bool wide}) => ListView(
    padding: _screenScrollPadding(wide: wide),
    children: [
      _entrance(
        'about-overview',
        0,
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Как это работает',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Это первичный осмотр при клиенте: только то, что видно и '
                  'проверяется без вскрытия — внешний вид, функции, USB-тестер '
                  'на зарядке клиента, сервисное меню, SIM в другом аппарате. '
                  'Замеры ЛБП вне телефона и замена деталей на исправные '
                  'вносятся при подтверждении причины в журнале.',
                ),
                const SizedBox(height: 8),
                Text(
                  'Поправка за частоту в практике: ${_format(widget.dataset.k)} · '
                  'ln(доля × число версий); доля = '
                  '(${_format(widget.dataset.alpha)} · старт + подтверждённые) / '
                  '(${_format(widget.dataset.alpha)} + всего подтверждённых). '
                  'Случаи по той же модели весят ${_format(widget.dataset.modelWeight)}×. '
                  'Версия выводится от 4 баллов, нужно минимум 4 отмеченные проверки.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Замеры и журнал хранятся локально на этом устройстве. '
                  'Регулярно сохраняйте резервную копию JSON.',
                ),
              ],
            ),
          ),
        ),
      ),
      _entrance(
        'about-display',
        1,
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Экран и плавность',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppTokens.space2),
                _displayInfoRow(
                  context,
                  'Текущая частота',
                  _displayMode.currentHz == null
                      ? 'по системе'
                      : '${_displayMode.currentHz!.round()} Гц',
                ),
                _displayInfoRow(
                  context,
                  'Максимум экрана',
                  _displayMode.maxHz == null
                      ? 'неизвестно'
                      : '${_displayMode.maxHz!.round()} Гц',
                ),
                _displayInfoRow(
                  context,
                  'Энергосбережение',
                  _displayMode.powerSave ? 'включено' : 'выключено',
                ),
                if (!_displayMode.isSupported)
                  Padding(
                    padding: const EdgeInsets.only(top: AppTokens.space1),
                    child: Text(
                      'На этой платформе частота задаётся системой.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (_displayMode.isSupported) ...[
                  if (_displayMode.rateMismatch)
                    Padding(
                      padding: const EdgeInsets.only(top: AppTokens.space1),
                      child: Text(
                        'Система оставила '
                        '${_displayMode.currentHz!.round()} Гц вместо '
                        'запрошенных ${_displayMode.requestedHz!.round()} Гц: '
                        'частоту ограничивает прошивка.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: AppTokens.space2),
                  AppSegmentedControl(
                    options: [
                      for (final policy in _displayMode.policies)
                        _refreshPolicyLabel(policy),
                    ],
                    selectedIndex: _displayMode.policyIndex,
                    onSelected: (index) => _setRefreshPolicy(
                      _displayMode.policies[index],
                    ),
                    mode: _glassMode,
                    quality: _glassQuality,
                  ),
                  const SizedBox(height: AppTokens.space1),
                  Text(
                    _refreshPolicyHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      _entrance(
        'about-self-check',
        2,
        _SelfCheckCard(dataset: widget.dataset, engine: _engine),
      ),
      ...widget.dataset.scenarios.values.toList().asMap().entries.map(
        (entry) => _entrance(
          'about-scenario-${entry.value.name}',
          entry.key + 2,
          AppExpandablePanel(
            leading: Text(entry.value.icon),
            title: Text(entry.value.name),
            subtitle: Text(
              '${entry.value.hypotheses.length} версий · '
              '${entry.value.questions.length} проверок · '
              '${entry.value.rules.length} правил',
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...entry.value.hypotheses.map(
                  (hypothesis) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(hypothesis.name),
                    subtitle: Text(
                      'Старт: ${(hypothesis.prior * 100).round()}% · '
                      'Что делать дальше: ${hypothesis.next}',
                    ),
                  ),
                ),
                ...entry.value.rules.map(
                  (rule) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      rule.points.entries
                          .map(
                            (entry) =>
                                '${entry.key}: ${entry.value > 0 ? '+' : ''}${entry.value}',
                          )
                          .join(', '),
                    ),
                    subtitle: Text('${rule.text}\nУсловие: ${rule.condition}'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  /// Human-readable name for the glass quality tier that is actually in use.
  String _glassQualityLabel(GlassQuality? quality) => switch (quality) {
    null => 'определяется…',
    GlassQuality.premium => 'полное',
    GlassQuality.standard => 'упрощённое',
    GlassQuality.minimal => 'минимальное',
  };

  static String _format(num value) {
    final rounded = ((value * 10) + 0.5).floor() / 10;
    return rounded % 1 == 0
        ? rounded.toInt().toString()
        : rounded.toStringAsFixed(1);
  }

  static T? _firstOrNull<T>(Iterable<T> values) {
    final iterator = values.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }

  Widget _resultCard(
    BuildContext context, {
    required String title,
    required Widget child,
    bool warning = false,
    bool hero = false,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = warning
        ? LiquidGlassTheme.warning(theme.brightness)
        : scheme.primary;
    final cardContent = Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: accent, width: 5)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
    // Reference behaviour: the highlighted result is a glass card. Frosted and
    // disabled modes get the same geometry with their own surface.
    final card = _glassMode.usesShader
        ? GlassSurfaceCard(
            mode: _glassMode,
            quality: LiquidGlassTheme.scrollingContentQuality,
            borderRadius: LiquidGlassTheme.mediumRadius,
            child: cardContent,
          )
        : Card(
            color: hero
                ? Color.alphaBlend(
                    accent.withValues(alpha: 0.10),
                    scheme.surfaceContainerLow,
                  )
                : null,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: hero
                    ? accent.withValues(alpha: 0.55)
                    : scheme.outlineVariant,
              ),
            ),
            child: cardContent,
          );
    return _entrance('result-$title', 0, card);
  }

  Widget _hypothesisCard(
    BuildContext context, {
    required String title,
    required RankedHypothesis hypothesis,
    required String next,
    bool warning = false,
    bool hero = false,
  }) => _resultCard(
    context,
    title: title,
    warning: warning,
    hero: hero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${hypothesis.name} · ${_format(hypothesis.score)} б.',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        ...hypothesis.reasons.map(
          (reason) => Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${reason.points > 0 ? '+' : ''}${_format(reason.points)} · ${reason.text}',
              style: TextStyle(
                color: reason.points >= 0
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('Что делать дальше: $next'),
      ],
    ),
  );

  /// Lays out the summary tiles.
  ///
  /// A `Wrap` with explicit widths keeps the tiles compact on a phone: a
  /// `GridView` reserves a full empty row for the leftover cell, which used to
  /// leave a large blank gap under the journal metrics.
  Widget _metricGrid(
    BuildContext context, {
    required int columns,
    required List<(String, String)> metrics,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 10.0;
      final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: metrics
            .asMap()
            .entries
            .map(
              (entry) => SizedBox(
                width: width,
                height: 104,
                child: _metricCard(
                  context,
                  label: entry.value.$1,
                  value: entry.value.$2,
                  entranceIndex: entry.key,
                ),
              ),
            )
            .toList(),
      );
    },
  );

  Widget _metricCard(
    BuildContext context, {
    required String label,
    required String value,
    int entranceIndex = 0,
  }) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    return _entrance(
      'metric-$label',
      entranceIndex,
      Card(
        key: ValueKey('metric-card:$label'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _notice({required Color color, required String text}) => Card(
    color: color.withValues(alpha: 0.12),
    child: Padding(padding: const EdgeInsets.all(12), child: Text(text)),
  );
}

class _CalculatorCard extends StatefulWidget {
  const _CalculatorCard({required this.onPut});

  final void Function(double? voltage, double? amps) onPut;

  @override
  State<_CalculatorCard> createState() => _CalculatorCardState();
}

class _CalculatorCardState extends State<_CalculatorCard> {
  final _voltage = TextEditingController();
  final _amps = TextEditingController();
  final _milliamps = TextEditingController();

  double? get _watts {
    final voltage = _parseFiniteNumber(_voltage.text);
    final amps = _parseFiniteNumber(_amps.text);
    return voltage == null || amps == null ? null : voltage * amps;
  }

  @override
  void dispose() {
    _voltage.dispose();
    _amps.dispose();
    _milliamps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Калькулятор тока и мощности',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _numberField('Напряжение, В', _voltage, (_) => setState(() {})),
              _numberField('Ток, А', _amps, (value) {
                setState(() {
                  final amps = _parseFiniteNumber(value);
                  _milliamps.text = amps == null
                      ? ''
                      : (amps * 1000).toStringAsFixed(3);
                });
              }),
              _numberField('Ток, мА', _milliamps, (value) {
                setState(() {
                  final milliamps = _parseFiniteNumber(value);
                  _amps.text = milliamps == null
                      ? ''
                      : (milliamps / 1000).toStringAsFixed(6);
                });
              }),
              SizedBox(
                width: 135,
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Мощность'),
                  child: Text(
                    _watts == null ? '—' : '${_watts!.toStringAsFixed(3)} Вт',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                onPressed: () => widget.onPut(
                  _parseFiniteNumber(_voltage.text),
                  _parseFiniteNumber(_amps.text),
                ),
                child: const Text('Подставить В и А в проверки'),
              ),
              const Text('Вводите ток в А или мА.'),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _numberField(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged,
  ) => SizedBox(
    width: 135,
    child: TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      onChanged: onChanged,
    ),
  );
}

class _SelfCheckCard extends StatefulWidget {
  const _SelfCheckCard({required this.dataset, required this.engine});

  final DiagnosticDataset dataset;
  final ScoringEngine engine;

  @override
  State<_SelfCheckCard> createState() => _SelfCheckCardState();
}

class _SelfCheckCardState extends State<_SelfCheckCard> {
  List<String>? _results;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Самопроверка правил',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              const examples = <(String, Map<String, dynamic>, String)>[
                (
                  'Не заряжается',
                  {
                    'Мусор или окисление в разъёме': 'да',
                    'Штекер не садится до конца': 'да',
                    'Зависит от положения кабеля': 'да',
                    'Работает в одной ориентации штекера': 'да',
                    'Характер тока на тестере': 'скачет',
                  },
                  'Разъём',
                ),
                (
                  'Не включается',
                  {
                    'Характер тока на тестере': 'сразу в лимит зарядки',
                    'Нагрев корпуса в одной зоне при зарядке': 'да',
                    'Оставлен на исправной зарядке 30 минут и больше': 'да',
                    'Напряжение на USB-тестере, В': 3.6,
                  },
                  'КЗ или утечка',
                ),
                (
                  'Сенсор',
                  {
                    'Ложные нажатия сами по себе': 'да',
                    'Проблема только при зарядке': 'да',
                    'Тач работает в recovery или загрузчике': 'да',
                    'Трещины или удар по дисплею': 'нет',
                  },
                  'Помеха от зарядки',
                ),
                (
                  'Залитие',
                  {
                    'Была солёная или сладкая жидкость': 'да',
                    'Прошло более 24 часов до обращения': 'да',
                    'Включали или заряжали после залития': 'да',
                    'Индикатор влаги сработал': 'да',
                  },
                  'Коррозия платы',
                ),
                (
                  'Нет данных по USB',
                  {
                    'Другой кабель с данными не помог': 'нет',
                    'Телефон заряжается от этого кабеля': 'да',
                    'На другом ПК то же': 'да',
                    'Выбран режим передачи файлов': 'да',
                  },
                  'Кабель',
                ),
              ];
              setState(() {
                _results = examples.map((example) {
                  final actual = widget.engine
                      .evaluate(example.$1, example.$2)
                      .ranked
                      .first
                      .name;
                  return '${actual == example.$3 ? '✅' : '❌'} ${example.$1}: '
                      'ожидалось «${example.$3}», получено «$actual»';
                }).toList();
              });
            },
            child: const Text('Запустить'),
          ),
          if (_results != null)
            ..._results!.map(
              (result) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(result),
              ),
            ),
          Text(
            'Загружено сценариев: ${widget.dataset.scenarios.length}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}

/// Cached hit-rate numbers for one scenario on the statistics tab.
class _ScenarioStats {
  const _ScenarioStats({
    required this.confirmedCount,
    required this.hypothesisRows,
    required this.evaluated,
    required this.topOne,
    required this.topTwo,
    required this.misses,
  });

  final int confirmedCount;

  /// `(hypothesis name, calibration line)` pairs.
  final List<(String, String)> hypothesisRows;

  final int evaluated;
  final int topOne;
  final int topTwo;
  final List<String> misses;
}
