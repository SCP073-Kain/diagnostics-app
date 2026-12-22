import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'act/intake_act_writer.dart';
import 'core/data_schema.dart';
import 'core/feature_flags.dart';
import 'core/locale_controller.dart';
import 'core/support_link.dart';
import 'engine/scoring_engine.dart';
import 'l10n/app_localizations.dart';
import 'l10n/dataset_text.dart';
import 'models/diagnostics.dart';
import 'models/device.dart';
import 'models/intake_case.dart';
import 'services/data_backup.dart';
import 'core/app_logger.dart';
import 'services/device/battery_probe_service.dart';
import 'services/device/device_detector.dart';
import 'services/device/device_log.dart';
import 'services/device/restore/restore_controller.dart';
import 'services/window_close_guard.dart';
import 'theme/app_dimens.dart';
import 'theme/glass_tokens.dart';
import 'services/display_mode_controller.dart';
import 'services/updater/update_bootstrap.dart';
import 'services/updater/update_controller.dart';
import 'theme/design_tokens.dart';
import 'theme/app_accessibility.dart';
import 'theme/liquid_glass_theme.dart';
import 'widgets/app_controls.dart';
import 'widgets/app_drawer.dart';
import 'widgets/app_motion.dart';
import 'widgets/app_notice.dart';
import 'widgets/device_section.dart';
import 'widgets/theme_reveal.dart';
import 'widgets/app_section.dart';
import 'widgets/app_accent_picker.dart';
import 'widgets/faults_section.dart';
import 'ui/motion/motion.dart';
import 'widgets/glass_surface.dart';
import 'widgets/launch_intro.dart';
import 'widgets/overlays/overlay_library.dart';
import 'widgets/update_ui.dart';
import 'ui/scroll_affordance.dart';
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
  static const _themeModeKey = 'diag_theme_mode_v7';
  static const _glassModeKey = 'diag_liquid_glass_mode_v1';
  static const _accentKey = 'diag_accent_seed_v1';
  static const _reduceMotionKey = 'diag_reduce_motion_v1';
  static const _reduceTransparencyKey = 'diag_reduce_transparency_v1';
  static const _refreshKey = 'display.refresh';
  static const _sectionKey = 'diag_section_v1';

  late final ScoringEngine _engine = ScoringEngine(widget.dataset);
  SharedPreferences? _preferences;
  Future<void> _saveQueue = Future<void>.value();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _navigatorKey = GlobalKey<NavigatorState>();
  IntakeCase _draft = IntakeCase();
  final List<IntakeCase> _cases = [];
  int? _lastExport;

  /// Theme mode: `system`, `light` or `dark`. [_dark] mirrors the *effective*
  /// brightness — the platform one while `system` — so every reader of the
  /// old boolean (header materials, launch intro) keeps its meaning.
  String _themeMode = 'light';
  bool _dark = false;

  /// Effective dark flag for the current theme mode.
  bool get _effectiveDark => _themeMode == 'system'
      ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark
      : _themeMode == 'dark';
  LiquidGlassMode _glassMode = LiquidGlassMode.full;

  /// Id of the accent palette from [AppTokens.accents]; `default` reproduces
  /// the pre-customization look bit for bit.
  String _accentId = AppTokens.defaultAccentId;
  bool _reduceMotion = false;
  bool _reduceTransparency = false;
  bool _ready = false;
  String? _pendingMessage;
  int _tab = 0;

  /// Navigation destinations shared by the wide sidebar and the drawer:
  /// (outline icon, selected icon, stable key).
  static const _destinations = <(IconData, IconData, String)>[
    (Icons.assignment_outlined, Icons.assignment, 'intake'),
    (Icons.history, Icons.history, 'journal'),
    (Icons.bar_chart, Icons.bar_chart, 'statistics'),
    (Icons.devices_outlined, Icons.devices, 'device'),
    (Icons.info_outline, Icons.info, 'about'),
  ];

  /// Localized label of a navigation section (0…4). Separate from
  /// [AppBottomNavigationBar.labelFor], which maps the bar's four tabs —
  /// the two surfaces have different index spaces.
  static String _sectionLabel(AppLocalizations l10n, int index) =>
      switch (index) {
        0 => l10n.tabIntake,
        1 => l10n.tabJournal,
        2 => l10n.tabStatistics,
        3 => l10n.tabDevice,
        _ => l10n.tabAbout,
      };

  /// Selected pane of the «Устройство» section on narrow windows
  /// (0 — информация, 1 — прошивка).
  int _devicePane = 0;
  int _formRevision = 0;
  int _questionFilter = 0;
  String _journalSearch = '';
  String _journalStatus = 'all';
  String _journalComplaint = '';
  final _actController = TextEditingController();
  final _actFocus = FocusNode();
  final _journalSearchController = TextEditingController();
  final Map<String, GlobalKey> _questionKeys = {};

  /// Per-screen scroll controllers, shared with each screen's
  /// [ScrollAffordance] so the edge fades, scrollbar and one-time nudge work
  /// with the exact scrollable they decorate (desktop included).
  final ScrollController _intakeScroll = ScrollController();
  final ScrollController _journalScroll = ScrollController();
  final ScrollController _statsScroll = ScrollController();
  final ScrollController _aboutScroll = ScrollController();

  final ScrollController _deviceScroll = ScrollController();

  /// Whether the navigation drawer (narrow layout) is on screen; the bottom
  /// navigation bar collapses into a single bubble while it is open.
  final ValueNotifier<bool> _drawerOpen = ValueNotifier<bool>(false);

  /// True while the drawer route is being set up (the snapshot capture runs
  /// across an async gap): a second tap in that window must not queue a
  /// second drawer route.
  bool _drawerOpening = false;

  /// Device detection for the «Устройство» section. The detector only runs
  /// while the section is visible ([DeviceSectionScope] starts/stops it).
  final DeviceDetector _deviceDetector = DeviceDetector();

  /// App-owned firmware controllers keyed by device identity: switching
  /// tabs or unloading «Устройство» never kills a restore in flight.
  final Map<String, RestoreController> _restoreControllers = {};

  /// Whether the user scroll wants the floating header capsule hidden
  /// (narrow layout). The always-visible states — list edges, overscroll,
  /// open keyboard, TalkBack (`accessibleNavigation`), reduce motion and a
  /// tab switch — resolve on top of this flag inside the header widget, so
  /// this notifier only carries the raw gesture intent and never triggers a
  /// `setState` per frame.
  final ValueNotifier<bool> _headerVisible = ValueNotifier<bool>(true);

  /// Accumulated user-scroll delta for the header hide threshold; reset on
  /// every direction change, scroll end, overscroll and tab switch.
  double _headerDeltaAccum = 0;

  /// Tab the header state was last aligned with; a switch resets the gesture
  /// accumulator and reveals the header.
  int _headerShownTab = 0;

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

  /// Interface language; [AppLanguage.system] follows the device.
  final LocaleController _locale = LocaleController();

  /// Canonical answer values of a boolean check, in display order.
  static const List<String> _booleanChoices = ['не проверено', 'да', 'нет'];

  /// Canonical sentinel stored in [IntakeCase.confirmed] for "another cause".
  ///
  /// Records keep the canonical value; only the display is translated.
  static const String _otherConfirmed = 'Другое';

  /// Dataset text for the current language, for callbacks outside `build`.
  DatasetText get _text {
    final context = _navigatorKey.currentContext;
    if (context == null) return DatasetText.russian;
    return DatasetTextScope.read(context);
  }

  /// Localizations for messages raised outside the widget tree.
  ///
  /// Resolves the current interface language even before the navigator exists,
  /// so an error during restore is reported in the language the user picked.
  AppLocalizations get _l10n =>
      lookupAppLocalizations(_locale.locale ?? const Locale('ru'));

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

  /// Extra client fields; the stored keys stay canonical English identifiers.
  static const List<String> _extraFields = [
    'client',
    'phone',
    'imei',
    'lock',
    'kit',
    'look',
    'prepay',
    'consent',
  ];

  /// Expansion of the client info block; null until the user toggles it, so
  /// the initial state follows the draft: any already filled field opens it.
  bool? _clientExpanded;

  /// Expansion state of the collapsible [AppSection] shells, keyed by the
  /// section id. The screen lists are lazy: a scrolled-out section's own
  /// State is disposed, so the controlled state lives here instead.
  final Map<String, bool> _sectionExpanded = {};

  /// Expanded journal case cards, keyed by the stable case key
  /// (see [_caseKey]); same lazy-list reason as [_sectionExpanded].
  final Set<String> _journalExpanded = {};

  /// Expansion of the two-level faults sections. Hoisted here because both
  /// sections live in lazy lists: a scrolled-out section's own State would
  /// be disposed, and the expansion must survive scrolling. Deliberately not
  /// persisted between sessions.
  bool _statsFaultsExpanded = false;
  final Set<String> _statsExpandedGroups = {};
  bool _aboutFaultsExpanded = false;
  final Set<String> _aboutExpandedGroups = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // iOS reports power-save changes while the app is running; Android covers
    // it on resume, so this is a no-op there.
    DisplayModeController.observePowerStateChanges(
      () => unawaited(_applyDisplayMode()),
    );
    // Desktop-only: the OS close request during a critical firmware stage
    // routes here instead of destroying the window (WindowCloseGuard).
    unawaited(
      WindowCloseGuard.ensureInitialized(
        onCloseRequested: _showWindowCloseWarning,
      ),
    );
    unawaited(_restore());
    unawaited(_loadDatasetTranslations());
  }

  /// The close-request dialog shown by [WindowCloseGuard]; no quit path —
  /// the only action is staying (a firmware stage in flight must finish).
  Future<void> _showWindowCloseWarning() async {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(l10n.restoreCriticalTitle),
        content: Text(l10n.restoreCriticalBody),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.restoreCriticalStay),
          ),
        ],
      ),
    );
  }

  /// Creates (or returns) the firmware controller for one device and keeps
  /// the window-close guard in sync with any critical stage.
  RestoreController _restoreControllerFor(DeviceIdentity device) {
    final key = device.key;
    return _restoreControllers.putIfAbsent(key, () {
      final controller = RestoreController(
        udid: device.mode == DeviceMode.normal ? device.id : null,
      );
      controller.addListener(() {
        WindowCloseGuard.critical.value = _restoreControllers.values.any(
          (controller) => controller.critical,
        );
      });
      return controller;
    });
  }

  /// Loads the English dataset content once, so switching the language never
  /// waits for an asset read.
  Future<void> _loadDatasetTranslations() async {
    final english = await DatasetText.loadEnglish();
    if (!mounted || identical(english, DatasetText.russian)) return;
    // The table is cached statically; this rebuild is what makes the English
    // labels appear on the first frame after the asset read.
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Power-save can be toggled while the app is in the background.
    if (state == AppLifecycleState.resumed) unawaited(_applyDisplayMode());
  }

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    // «Система»: the platform switched light/dark under us — refresh the
    // effective flag so the header materials and the summary follow without
    // a restart.
    if (_themeMode == 'system') setState(() => _dark = _effectiveDark);
  }

  /// Applies the refresh-rate policy and refreshes the diagnostics.
  Future<void> _applyDisplayMode() async {
    final powerSave = await DisplayModeController.readPowerSave();
    await _displayMode.apply(systemPowerSave: powerSave);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _locale.dispose();
    _displayMode.dispose();
    _updater?.dispose();
    _actController.dispose();
    _actFocus.dispose();
    _journalSearchController.dispose();
    _intakeScroll.dispose();
    _journalScroll.dispose();
    _statsScroll.dispose();
    _deviceScroll.dispose();
    _aboutScroll.dispose();
    _headerVisible.dispose();
    _drawerOpen.dispose();
    _deviceDetector.dispose();
    for (final controller in _restoreControllers.values) {
      controller.dispose();
    }
    _restoreControllers.clear();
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
              _showMessage(_l10n.draftUnknownComplaint);
            }
          }
          _lastExport = (saved['lastExport'] as num?)?.toInt();
        } on FormatException {
          _showMessage(_l10n.restoreReadFailed);
        } on TypeError {
          _showMessage(_l10n.restoreCorrupted);
        }
      }
      if (!mounted) return;
      // Record which data schema the store uses; unknown keys from newer
      // builds are ignored by older ones, migrations only move forward.
      await DataSchema.migrate(preferences);
      FeatureFlags.installedBuild =
          await UpdateBootstrap.installedBuildNumber();
      setState(() {
        _preferences = preferences;
        // Defensive fallback for a store the migration has not touched yet:
        // an explicit legacy choice wins, absence keeps the light default.
        final storedMode =
            preferences.getString(_themeModeKey) ??
            () {
              final legacy = preferences.getBool(_themeKey);
              return legacy == null ? 'light' : (legacy ? 'dark' : 'light');
            }();
        _themeMode = storedMode;
        _dark = _effectiveDark;
        _locale.language = LocaleController.read(preferences);
        _displayMode.policy = RefreshPolicy.fromName(
          preferences.getString(_refreshKey),
          legacyForce60: preferences.getBool('display.force60') ?? false,
        );
        _glassMode = LiquidGlassTheme.fromName(
          preferences.getString(_glassModeKey),
          platform: defaultTargetPlatform,
        );
        _accentId =
            preferences.getString(_accentKey) ?? AppTokens.defaultAccentId;
        _reduceMotion = preferences.getBool(_reduceMotionKey) ?? false;
        _reduceTransparency =
            preferences.getBool(_reduceTransparencyKey) ?? false;
        // Reopen the last visited section. A defensive clamp: a value stored
        // by a newer build with more sections must never crash this one.
        final storedSection = preferences.getInt(_sectionKey) ?? 0;
        _tab = storedSection >= 0 && storedSection < _destinations.length
            ? storedSection
            : 0;
        _ready = true;
      });
      await _startUpdater(preferences);
    } on PlatformException {
      if (!mounted) return;
      setState(() => _ready = true);
      _showMessage(_l10n.storageOpenFailed);
    } on MissingPluginException {
      if (!mounted) return;
      setState(() => _ready = true);
      _showMessage(_l10n.storageUnavailable);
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
      unawaited(_attachDeviceLog());
      final controller = await UpdateBootstrap.create(preferences: preferences);
      if (!mounted) {
        controller.dispose();
        return;
      }
      controller.addListener(_onUpdaterChanged);
      controller.onChannelChanged = (channel) {
        unawaited(preferences.setString('updater.channel', channel.name));
      };
      setState(() => _updater = controller);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.start();
      });
    } on Object {
      // An unavailable updater must not prevent the app from starting.
    }
  }

  /// Duplicates the device command journal into `<logs>/device.log` — the
  /// same logs directory the updater logger uses (next to `updates/`).
  /// File logging is best-effort: a failure must not break startup.
  Future<void> _attachDeviceLog() async {
    try {
      final updates = await UpdateBootstrap.resolveDownloadDirectory();
      DeviceLog.instance.attach(
        AppLogger(
          directory: Directory(
            '${updates.parent.path}${Platform.pathSeparator}logs',
          ),
          fileName: 'device.log',
        ),
      );
    } on Object {
      // No support directory (tests, missing plugin) — keep in-memory only.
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
    final l10n = _l10n;
    final controller = _updater;
    final context = _navigatorKey.currentContext;
    if (controller == null || context == null) {
      _showMessage(_l10n.updatesSettingsLoading);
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
              OverlayHeader(title: l10n.updates),
              const SizedBox(height: AppTokens.space3),
              Flexible(
                child: ScrollAffordance(
                  hintKey: null,
                  child: SingleChildScrollView(
                    primary: true,
                    child: UpdateSettingsTile(
                      controller: controller,
                      collectBackup: _collectBackupPayload,
                    ),
                  ),
                ),
              ),
              OverlayActions(
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(l10n.actionClose),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the donation page in the system browser.
  ///
  /// The only entry point is the «Поддержать проект» button on «О тестере»;
  /// the link never opens on its own (no startup prompts). Any failure —
  /// no browser, platform rejection, missing plugin — degrades to a short
  /// message instead of an unhandled error.
  Future<void> _openBoosty() async {
    try {
      final launched = await launchUrl(
        Uri.parse(kBoostyUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) _showMessage(_l10n.supportOpenFailed);
    } on Object {
      _showMessage(_l10n.supportOpenFailed);
    }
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
          _showMessage(_l10n.dataSaveFailed);
        }
      } on PlatformException {
        _showMessage(_l10n.dataSaveError);
      } on MissingPluginException {
        _showMessage(_l10n.storageUnavailable);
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

  /// Telegram-style circle reveal from the tapped control; falls back to
  /// the instant switch when motion is reduced (app setting or OS) or the
  /// choice does not change the effective brightness.
  Future<void> _toggleThemeFromContext(BuildContext context) async {
    final dark = !_dark;
    if (dark == _dark) return _setDarkTheme(dark);
    final reduce =
        AppAccessibility.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final scope = ThemeRevealScope.of(context);
    if (scope == null || reduce) {
      await _setDarkTheme(dark);
      return;
    }
    await scope.reveal(
      context: context,
      onToggle: () => unawaited(_setDarkTheme(dark)),
    );
  }

  /// Switches to the explicit light/dark choice; from «Система» the tap
  /// leaves the system-following mode at the opposite of the brightness the
  /// user currently sees.
  Future<void> _setDarkTheme(bool dark) =>
      _setThemeMode(dark ? 'dark' : 'light');

  /// Applies and stores the theme mode (`system`, `light`, `dark`).
  ///
  /// Single source of truth: the header button and the «Кастомизация»
  /// switch are both thin callers over this method, so the two controls can
  /// never diverge. The mode lives in `diag_theme_mode_v7` (same
  /// SharedPreferences store); [DataSchema] migrates the legacy boolean
  /// forward, and unknown ids fall back to light on read.
  Future<void> _setThemeMode(String mode) async {
    if (_themeMode == mode) return;
    setState(() {
      _themeMode = mode;
      _dark = _effectiveDark;
    });
    try {
      final saved = await _preferences?.setString(_themeModeKey, mode);
      if (saved == false) _showMessage(_l10n.themeSaveFailed);
    } on PlatformException {
      _showMessage(_l10n.themeSaveError);
    } on MissingPluginException {
      _showMessage(_l10n.storageUnavailable);
    }
  }

  /// Applies an interface language immediately and remembers the choice.
  ///
  /// No restart is needed: the controller rebuilds [MaterialApp], and every
  /// widget reads its text from [AppLocalizations] during that rebuild.
  Future<void> _setLanguage(AppLanguage language) async {
    if (_locale.language == language) return;
    setState(() {
      _locale.setLanguage(language);
      // The act text follows the interface language, so drop the cached copy.
      _draft.actText = '';
      _actTextCache = null;
    });
    try {
      await LocaleController.write(_preferences, language);
    } on PlatformException {
      _showMessage(_l10n.languageSaveError);
    } on MissingPluginException {
      _showMessage(_l10n.storageUnavailable);
    }
  }

  Future<void> _setGlassMode(LiquidGlassMode mode) async {
    setState(() => _glassMode = mode);
    try {
      final saved = await _preferences?.setString(_glassModeKey, mode.name);
      if (saved == false) {
        _showMessage(_l10n.glassSaveFailed);
      }
    } on PlatformException {
      _showMessage(_l10n.glassSaveError);
    } on MissingPluginException {
      _showMessage(_l10n.storageUnavailable);
    }
  }

  /// Applies and stores the accent palette («Кастомизация» → «Цвета»).
  ///
  /// The palette id lives in the same [SharedPreferences] store as every
  /// other appearance setting; light and dark schemes derive from the seed
  /// in [_theme], so the change applies instantly on the next rebuild.
  Future<void> _setAccentId(String id) async {
    if (_accentId == id) return;
    setState(() => _accentId = id);
    try {
      final saved = await _preferences?.setString(_accentKey, id);
      if (saved == false) _showMessage(_l10n.accentSaveFailed);
    } on PlatformException {
      _showMessage(_l10n.accentSaveError);
    } on MissingPluginException {
      _showMessage(_l10n.storageUnavailable);
    }
  }

  /// Applies and stores the accessibility toggles.
  Future<void> _setReduceMotion(bool value) async {
    setState(() => _reduceMotion = value);
    try {
      final saved = await _preferences?.setBool(_reduceMotionKey, value);
      if (saved == false) {
        _showMessage(_l10n.glassSaveFailed);
      }
    } on PlatformException {
      _showMessage(_l10n.glassSaveError);
    } on MissingPluginException {
      _showMessage(_l10n.storageUnavailable);
    }
  }

  Future<void> _setReduceTransparency(bool value) async {
    setState(() => _reduceTransparency = value);
    try {
      final saved = await _preferences?.setBool(_reduceTransparencyKey, value);
      if (saved == false) {
        _showMessage(_l10n.glassSaveFailed);
      }
    } on PlatformException {
      _showMessage(_l10n.glassSaveError);
    } on MissingPluginException {
      _showMessage(_l10n.storageUnavailable);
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
        description: _l10n.exampleDescription,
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
      _showMessage(_l10n.screenLoading);
      return;
    }
    final clear = await _confirmAction(
      context: navigatorContext,
      title: _l10n.clearFormTitle,
      message: _l10n.clearFormBody,
      confirmLabel: _l10n.actionClear,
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
    final l10n = _l10n;
    final text = _text;
    final target = existing ?? _draft;
    if (target.complaint.isEmpty) {
      _showMessage(_l10n.chooseComplaintFirst);
      return;
    }
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage(_l10n.screenLoading);
      return;
    }
    final hypothesisNames = widget
        .dataset
        .scenarios[target.complaint]!
        .hypotheses
        .map((hypothesis) => hypothesis.name)
        .toList();
    var confirmed = target.confirmed;
    if (confirmed.isNotEmpty &&
        confirmed != _otherConfirmed &&
        !hypothesisNames.contains(confirmed)) {
      confirmed = '';
    }
    // Plain captured values instead of dialog controllers: the controllers
    // used to be disposed while the exit animation still rebuilt the fields.
    var basis = target.basis;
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
                OverlayHeader(title: l10n.saveCaseTitle),
                const SizedBox(height: AppTokens.space3),
                Flexible(
                  child: ScrollAffordance(
                    hintKey: null,
                    child: SingleChildScrollView(
                      primary: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${target.model.isEmpty ? l10n.noModel : target.model} · '
                              '${text(target.complaint)}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                          const SizedBox(height: AppTokens.space3),
                          AppSelectField(
                            label: l10n.confirmedCause,
                            value: confirmed,
                            options: [
                              OverlayOption(
                                value: '',
                                label: l10n.notConfirmedYet,
                              ),
                              ...hypothesisNames.map(
                                (name) => OverlayOption(
                                  value: name,
                                  label: text(name),
                                ),
                              ),
                              OverlayOption(
                                value: _otherConfirmed,
                                label: l10n.other,
                              ),
                            ],
                            onChanged: (value) => updateDialog(() {
                              confirmed = value ?? '';
                            }),
                          ),
                          // The gap to the last field follows the agreed
                          // 16–20 step, so the confirmation field breathes
                          // apart from the cause field above it.
                          const SizedBox(height: AppTokens.space4),
                          TextFormField(
                            key: const ValueKey('save-dialog-basis'),
                            initialValue: target.basis,
                            decoration: InputDecoration(
                              labelText: l10n.basisLabel,
                              hintText: l10n.basisHint,
                              // Same control geometry as the rest of the
                              // forms; the floating label keeps inside the
                              // field instead of sitting on the border.
                              constraints: const BoxConstraints(
                                minWidth: double.infinity,
                                minHeight: AppDimens.controlHeight,
                              ),
                            ),
                            onChanged: (value) => basis = value,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                OverlayActions(
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(l10n.actionCancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(l10n.actionSave),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Cost and hours left the dialog (lean intake form). The model keys
    // stay, so older records keep round-tripping and the CSV export keeps
    // its columns; new records simply store empty values.
    const cost = '';
    const hours = '';
    final actText = existing == null
        ? _actController.text
        : _caseActText(target);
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
    _showMessage(existing == null ? l10n.caseSaved : l10n.caseUpdated);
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
      _cases.removeWhere(
        (item) => removed.any(
          (r) => identical(r, item) || (r.id != null && r.id == item.id),
        ),
      );
      _selectedCaseIds.clear();
      _selectionMode = false;
    }, invalidateActText: false);
    _announce(_l10n.recordsDeletedAnnouncement(removed.length));
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    AppToast.show(
      context,
      removed.length == 1
          ? _l10n.recordDeleted
          : _l10n.recordsDeleted(removed.length),
      actionLabel: _l10n.actionUndo,
      onAction: () {
        _edit(() {
          _cases
            ..clear()
            ..addAll(snapshot);
        }, invalidateActText: false);
        _announce(_l10n.deleteUndone);
      },
    );
  }

  /// Confirms and deletes a single case (used by swipe and by the row menu).
  Future<void> _removeCase(IntakeCase item) async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage(_l10n.screenLoading);
      return;
    }
    final remove = await _confirmAction(
      context: navigatorContext,
      title: _l10n.deleteCaseTitle,
      message: _l10n.deleteCaseMessage(
        item.date,
        item.model.isEmpty ? _l10n.noModel : item.model,
      ),
      confirmLabel: _l10n.deleteCaseConfirm,
      destructive: true,
    );
    if (remove == true) await _deleteCases([item]);
  }

  /// Confirms and clears the whole journal.
  Future<void> _clearJournal() async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) {
      _showMessage(_l10n.screenLoading);
      return;
    }
    if (_cases.isEmpty) {
      _showMessage(_l10n.journalAlreadyEmpty);
      return;
    }
    final count = _cases.length;
    final confirmed = await _confirmAction(
      context: navigatorContext,
      title: _l10n.clearJournalTitle,
      message: _l10n.clearJournalMessage(count),
      confirmLabel: _l10n.clearJournalConfirm,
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
    hapticMediumImpact();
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
      localizations: _l10n,
      datasetText: _text,
      localeName: _l10n.localeName,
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
      localizations: _l10n,
      datasetText: _text,
      localeName: _l10n.localeName,
    );
  }

  Future<void> _copyAct(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      _showMessage(_l10n.actCopied);
    } on PlatformException {
      _showMessage(_l10n.actCopyFailed);
    } on MissingPluginException {
      _showMessage(_l10n.copyUnavailable);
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
      _showMessage(_l10n.printFailed);
    } on MissingPluginException {
      _showMessage(_l10n.printUnavailable);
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
        dialogTitle: _l10n.exportBackupTitle,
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
      _showMessage(_l10n.jsonExported);
    } on PlatformException {
      _showMessage(_l10n.jsonSaveFailed);
    } on MissingPluginException {
      _showMessage(_l10n.fileSaveUnavailable);
    }
  }

  /// Collects the full backup payload for the rollback wizard: journal
  /// records (with act text) plus the whitelisted settings keys.
  Future<Map<String, Object?>?> _collectBackupPayload() async {
    final preferences = _preferences;
    if (preferences == null) return null;
    final records = _cases.map((item) {
      final record = item.toJson();
      record['act'] = _caseActText(item);
      return record;
    }).toList();
    final settings = <String, Object?>{
      _themeKey: preferences.getBool(_themeKey),
      _glassModeKey: preferences.getString(_glassModeKey),
      _refreshKey: preferences.getString(_refreshKey),
    }..removeWhere((_, value) => value == null);
    return DataBackup.build(
      journal: records,
      settings: settings,
      appVersion: '${_updater?.currentVersion ?? ''}',
    );
  }

  Future<void> _exportCsv() async {
    final l10n = _l10n;
    String quote(Object? value) =>
        '"${(value ?? '').toString().replaceAll('"', '""')}"';
    final rows = <List<Object?>>[
      [
        l10n.csvColumnDate,
        l10n.csvColumnModel,
        l10n.csvColumnPlatform,
        l10n.csvColumnComplaint,
        l10n.csvColumnDescription,
        l10n.csvColumnConfirmed,
        l10n.csvColumnBasis,
        l10n.csvColumnCost,
        l10n.csvColumnHours,
        l10n.csvColumnAct,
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
        dialogTitle: _l10n.csvExportTitle,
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
        _showMessage(_l10n.csvExported);
      }
    } on PlatformException {
      _showMessage(_l10n.csvSaveFailed);
    } on MissingPluginException {
      _showMessage(_l10n.fileSaveUnavailable);
    }
  }

  Future<void> _importJson() async {
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: _l10n.importBackupTitle,
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final decoded = jsonDecode(utf8.decode(await file.readAsBytes()));
      // A channel-switch backup carries the journal list plus settings; a
      // plain list stays on the journal-only path.
      final backup = DataBackup.parse(decoded);
      final records = backup?.$1 ?? (decoded is List ? decoded : null);
      if (records == null) {
        _showMessage(_l10n.importExpectedList);
        return;
      }
      var added = 0;
      _edit(() {
        final ids = _cases.map((item) => item.id).whereType<String>().toSet();
        for (final item in records) {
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
      final settings = backup?.$2;
      if (settings != null && settings.isNotEmpty) {
        final preferences =
            _preferences ?? await SharedPreferences.getInstance();
        for (final entry in settings.entries) {
          final value = entry.value;
          if (value is bool) {
            await preferences.setBool(entry.key, value);
          } else if (value is String) {
            await preferences.setString(entry.key, value);
          } else if (value is int) {
            await preferences.setInt(entry.key, value);
          }
        }
        // Theme and glass mode are read at startup; the message below covers
        // the deferred application.
      }
      _showMessage(_l10n.importedCount(added));
    } on FormatException {
      _showMessage(_l10n.importReadFailed);
    } on TypeError {
      _showMessage(_l10n.importUnsupportedRecord);
    } on PlatformException {
      _showMessage(_l10n.importOpenFailed);
    } on MissingPluginException {
      _showMessage(_l10n.importUnavailable);
    }
  }

  ThemeData _theme(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppTokens.accentSeed(_accentId),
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
      textTheme: AppTokens.textTheme(scheme),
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
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.only(bottom: 16),
        // Cards are quiet surfaces: grouping and spacing do the hierarchy,
        // so the old outline stroke is gone.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LiquidGlassTheme.mediumRadius),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
        ),
        labelStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontSize: AppTokens.fontLabel,
          fontWeight: AppTokens.weightMedium,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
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
    final l10n = _l10n;
    final title = Text(
      l10n.appTitle,
      style: TextStyle(
        color: LiquidGlassTheme.foreground(
          _dark ? Brightness.dark : Brightness.light,
        ),
      ),
    );
    // The case counter duplicates the journal metrics and squeezed the three
    // header actions on phones; it lives on the journal screen only now.
    // Update settings live in «О тестере», so the header keeps two actions.
    final actions = <Widget>[
      Builder(
        // The circle originates from this very control (its own context).
        builder: (buttonContext) => _barAction(
          icon: _dark ? Icons.light_mode : Icons.dark_mode,
          label: _dark ? l10n.themeLight : l10n.themeDark,
          onPressed: () => _toggleThemeFromContext(buttonContext),
        ),
      ),
    ];
    if (_glassMode == LiquidGlassMode.off) {
      // Match the glass bar geometry: centered title, the same 8 px gutter at
      // the edges and the same 8 px gaps between the squares. The title style
      // comes from the same source GlassAppBar uses (Cupertino nav title), so
      // the lettering is identical in every mode.
      return AppBar(
        title: title,
        centerTitle: true,
        actions: [
          Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: actions),
        ],
        actionsPadding: const EdgeInsets.symmetric(horizontal: 8),
        toolbarHeight: 56,
        titleTextStyle: CupertinoTheme.of(context).textTheme.navTitleTextStyle
            .copyWith(
              color: LiquidGlassTheme.foreground(
                _dark ? Brightness.dark : Brightness.light,
              ),
            ),
      );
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
      // The header blurs the whole width of the window on every scroll frame,
      // so it uses the same per-mode sigma as every other glass surface.
      backdropBlurSigma: GlassTokens.styleOf(_glassMode).blurSigma,
      bottomBorder: BorderSide(
        color: _dark ? LiquidGlassTheme.darkRim : LiquidGlassTheme.lightRim,
        width: 0.5,
      ),
    );
  }

  /// User-scroll intent behind the floating header capsule.
  ///
  /// The header hides only after a continuous downward drag accumulates
  /// [AppDimens.headerHideThreshold] px ([ScrollUpdateNotification] deltas
  /// carry the real travel; a direction change alone never hides it, so
  /// jitter cannot make it flicker). An upward drag reveals it immediately
  /// anywhere in the list; the list edges, overscroll, an open keyboard,
  /// TalkBack (`accessibleNavigation`) and reduce motion are handled by the
  /// header widget itself, which forces the visible state on top of this.
  bool _onHeaderScrollNotification(Notification notification) {
    if (notification is ScrollUpdateNotification) {
      final metrics = notification.metrics;
      if (notification.dragDetails != null && metrics.axis == Axis.vertical) {
        // Away from both edges the accumulated travel decides: finger up the
        // list hides after the jitter threshold; finger down reveals
        // immediately — including at the top edge, where the pixel-gated
        // check used to swallow every update and the header stayed hidden
        // forever after a drag back to the top. At the edges overscroll
        // notifications keep the header visible.
        final delta = notification.scrollDelta ?? 0;
        if (delta < 0) {
          _headerDeltaAccum = 0;
          _headerVisible.value = true;
        } else if (delta > 0) {
          _headerDeltaAccum += delta;
          if (_headerDeltaAccum >= AppDimens.headerHideThreshold) {
            _headerDeltaAccum = 0;
            _headerVisible.value = false;
          }
        }
      }
    } else if (notification is UserScrollNotification) {
      _headerDeltaAccum = 0;
      // During a drag the framework reports the finger's direction: finger
      // moving down pulls the content back up — the reveal direction. The
      // opposite (finger up, travelling down the list) only hides through
      // the accumulated delta above, so jitter never flickers the header.
      if (notification.direction == ScrollDirection.forward) {
        _headerVisible.value = true;
      }
    } else if (notification is OverscrollNotification) {
      // Bouncing past an edge never hides the header and drops the stale
      // accumulation of a half-done gesture.
      _headerDeltaAccum = 0;
      _headerVisible.value = true;
    } else if (notification is ScrollEndNotification) {
      // Lifting the finger drops the accumulation; the hidden state stays —
      // the header comes back on the next upward drag, not on settle.
      _headerDeltaAccum = 0;
    }
    return false;
  }

  /// Icon of the current tab, mirroring the bottom bar's selected icons.
  IconData _headerTabIcon() => switch (_tab) {
    0 => Icons.assignment,
    1 => Icons.history,
    2 => Icons.bar_chart,
    3 => Icons.devices,
    _ => Icons.info,
  };

  /// One-line context of the current tab under the title. The numbers reuse
  /// the counters the screens already show (checks summary, journal metrics,
  /// scenario count, app version); a future pluralised wording belongs to
  /// the ARB catalogue, which is out of scope for this change. The strings
  /// are composed so they never duplicate an on-screen label verbatim.
  String _headerSubtitle(AppLocalizations l10n) => switch (_tab) {
    0 => _intakeHeaderSubtitle(),
    1 => '${l10n.statsTotalCases}: ${_cases.length}',
    2 => '${l10n.statsScenarios}: ${widget.dataset.scenarios.length}',
    3 => l10n.deviceHeaderSubtitle,
    _ => l10n.aboutVersion(UpdateBootstrap.versionString),
  };

  /// Known answers across the current scenario's questions, or across the
  /// always-present observation questions before a complaint is picked —
  /// the same counting rule as the checks section summary.
  String _intakeHeaderSubtitle() {
    final Iterable<String> questions;
    if (_draft.complaint.isNotEmpty) {
      questions = widget.dataset.scenarios[_draft.complaint]!.questions.map(
        (question) => question.label,
      );
    } else {
      questions = widget.dataset.shared;
    }
    final answered = questions
        .where((label) => _engine.isKnown(_draft.answers[label]))
        .length;
    return '$answered / ${questions.length}';
  }

  /// The floating «Диагностика» header capsule (narrow layout only): the
  /// tab icon, the title with the tab context subtitle and the two header
  /// actions, drawn as one floating glass pill with the same rim, fill and
  /// shadow as the bottom bar ([GlassSurface] resolves the mode, `off`
  /// included, so the geometry is identical in all four modes).
  ///
  /// [keyboardOpen] comes from the root context: the Scaffold strips the
  /// bottom view insets from the body's MediaQuery, so the header cannot
  /// read the keyboard state on its own.
  Widget _headerCapsule(BuildContext context, {required bool keyboardOpen}) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final quality = LiquidGlassTheme.maxQuality(
      _glassMode,
      defaultTargetPlatform,
    );
    return ValueListenableBuilder<bool>(
      valueListenable: _headerVisible,
      builder: (context, userVisible, _) {
        final media = MediaQuery.of(context);
        // The header never hides while the keyboard is open, while an
        // accessibility service navigates element by element, or while
        // motion is reduced — the reveal would fight the input or the
        // reader.
        final forced =
            keyboardOpen ||
            media.accessibleNavigation ||
            AppAccessibility.reduceMotionOf(context) ||
            MediaQuery.disableAnimationsOf(context);
        return _HeaderReveal(
          visible: userVisible || forced,
          travel:
              media.padding.top +
              AppDimens.headerCapsuleTopGap +
              AppDimens.headerCapsuleHeight,
          topPadding: media.padding.top,
          child: Semantics(
            header: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimens.headerCapsuleHorizontalInset,
                AppDimens.headerCapsuleTopGap,
                AppDimens.headerCapsuleHorizontalInset,
                0,
              ),
              child: Row(
                children: [
                  GlassSurfaceButton(
                    key: const ValueKey('header-menu'),
                    mode: GlassModeScope.of(context),
                    quality: quality,
                    onPressed: _openDrawer,
                    height: AppDimens.headerHamburgerSize,
                    width: AppDimens.headerHamburgerSize,
                    borderRadius: AppDimens.headerHamburgerSize / 2,
                    semanticLabel: l10n.menuLabel,
                    child: Center(
                      child: Icon(
                        Icons.menu,
                        size: AppTokens.iconLg,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppDimens.headerHamburgerGap),
                  Expanded(
                    child: GlassSurface(
                      key: const ValueKey('header-capsule'),
                      mode: GlassModeScope.of(context),
                      quality: quality,
                      borderRadius: GlassTokens.capsuleRadius,
                      shadow: true,
                      panel: true,
                      child: ConstrainedBox(
                        // A minimum, not a fixed height: at large accessibility
                        // text scales the two title lines grow the capsule instead
                        // of overflowing it; the resting height stays 64.
                        constraints: const BoxConstraints(
                          minHeight: AppDimens.headerCapsuleHeight,
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space3,
                            ),
                            child: Row(
                              children: [
                                GlassSurface(
                                  mode: GlassModeScope.of(context),
                                  quality: quality,
                                  borderRadius: GlassTokens.capsuleRadius,
                                  child: SizedBox(
                                    width: AppDimens.headerActionSize,
                                    height: AppDimens.headerActionSize,
                                    child: Icon(
                                      _headerTabIcon(),
                                      size: AppTokens.iconLg,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppTokens.space3),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.appTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _headerSubtitle(l10n),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: AppTokens.fontLabel,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppTokens.space2),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: AppDimens.buttonGap,
                                  children: [
                                    Builder(
                                      // The circle originates from this
                                      // very control (its own context).
                                      builder: (buttonContext) => _barAction(
                                        icon: _dark
                                            ? Icons.light_mode
                                            : Icons.dark_mode,
                                        label: _dark
                                            ? l10n.themeLight
                                            : l10n.themeDark,
                                        onPressed: () =>
                                            _toggleThemeFromContext(
                                              buttonContext,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Narrow-layout body: the scrolling content fills the whole body (its top
  /// padding clears the capsule, see [_screenScrollPadding]) and the capsule
  /// floats above it, so scrolled content passes under the glass while the
  /// top edge fade of [ScrollAffordance] stays in charge.
  Widget _narrowBody(BuildContext context, {required bool keyboardOpen}) {
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<Notification>(
          onNotification: _onHeaderScrollNotification,
          child: _currentScreen(context, wide: false),
        ),
        // A tap on the top strip returns a hidden header; it sits below the
        // capsule in the stack, so it is only reachable while the capsule is
        // actually gone (TalkBack never meets it: the header is forced
        // visible there).
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: AppDimens.headerActionSize,
          child: ValueListenableBuilder<bool>(
            valueListenable: _headerVisible,
            builder: (context, visible, _) => visible
                ? const SizedBox.shrink()
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _headerVisible.value = true,
                  ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: RepaintBoundary(
            child: _headerCapsule(context, keyboardOpen: keyboardOpen),
          ),
        ),
      ],
    );
  }

  /// Switches the active section and remembers the choice across launches
  /// (`diag_section_v1`). One entry point for the bottom bar, the wide
  /// sidebar and the drawer, so the three surfaces never diverge.
  void _selectSection(int index) {
    if (index == _tab) return;
    setState(() => _tab = index);
    final preferences = _preferences;
    if (preferences == null) return;
    unawaited(_saveQueue.then((_) => preferences.setInt(_sectionKey, index)));
  }

  /// Opens the navigation drawer (narrow layout). While the route is open
  /// the bottom bar collapses into a single bubble pinned to the bottom
  /// right (see [AppCollapsingBottomBar]); the route closes on a tap anywhere
  /// outside the panel — including the collapsed bubble — on Escape
  /// (desktop) and on the system back gesture (Android).
  ///
  /// The panel appears as a stagger (see [showAppDrawer]): the container
  /// fades and scales in under the hamburger while the rows appear one by
  /// one, top to bottom; closing plays it in reverse.
  Future<void> _openDrawer() async {
    if (_drawerOpen.value || _drawerOpening) return;
    // The navigator's context sits under MaterialApp, so the drawer route
    // can read MaterialLocalizations from it (the State's own context is
    // above the localizations scope).
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    // The reentry guard: a second tap before the route is up must not
    // queue a second drawer route.
    _drawerOpening = true;
    try {
      if (!mounted || !navigatorContext.mounted) return;
      _drawerOpen.value = true;
      try {
        await showAppDrawer(
          navigatorContext,
          destinations: [
            for (var index = 0; index < _destinations.length; index++)
              AppDrawerDestination(
                key: _destinations[index].$3,
                icon: _destinations[index].$1,
                selectedIcon: _destinations[index].$2,
                label: _sectionLabel(_l10n, index),
                selected: index == _tab,
              ),
          ],
          onSelected: (index) {
            // Close the drawer first, then switch — the section transition
            // starts from a settled layout.
            navigator.pop();
            _selectSection(index);
          },
        );
      } finally {
        if (mounted) _drawerOpen.value = false;
      }
    } finally {
      _drawerOpening = false;
    }
  }

  /// The bottom bar keeps its four original tabs; bar-local index → section.
  /// «Устройство» (3) has no bottom-bar tab: it is reached through the
  /// drawer, and the bar then highlights nothing.
  static const _bottomBarSections = [0, 1, 2, 4];

  int? get _bottomBarSelection => switch (_tab) {
    0 => 0,
    1 => 1,
    2 => 2,
    4 => 3,
    _ => null,
  };

  Widget _mobileNavigationBar() {
    final quality = LiquidGlassTheme.maxQuality(
      _glassMode,
      defaultTargetPlatform,
    );
    // One morphing panel: while the drawer is open the same surface that
    // hosts the four tabs shrinks into the bottom-right bubble (see
    // [AppCollapsingBottomBar]); the position of the panel never animates.
    return ValueListenableBuilder<bool>(
      valueListenable: _drawerOpen,
      builder: (context, drawerOpen, _) => AppCollapsingBottomBar(
        key: const ValueKey('mobile-bottom-bar'),
        selectedIndex: _bottomBarSelection,
        onSelected: (barIndex) => _selectSection(_bottomBarSections[barIndex]),
        mode: _glassMode,
        quality: quality,
        collapsed: drawerOpen,
        bubbleIcon: _headerTabIcon(),
      ),
    );
  }

  Widget _wideNavigationBody(BuildContext context) {
    final quality = LiquidGlassTheme.maxQuality(
      _glassMode,
      defaultTargetPlatform,
    );
    const destinations = _destinations;
    final l10n = AppLocalizations.of(context);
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
              label: _sectionLabel(l10n, index),
              selected: index == _tab,
              mode: _glassMode,
              quality: quality,
              onPressed: () => _selectSection(index),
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
            mode: _glassMode,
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
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
            ),
          ),
        ),
        Positioned(
          top: -150,
          right: -90,
          child: RepaintBoundary(child: _ambientGlow(blue, 420)),
        ),
        Positioned(
          top: 100,
          left: -180,
          child: RepaintBoundary(child: _ambientGlow(violet, 420)),
        ),
        Positioned(
          bottom: -240,
          right: -180,
          child: RepaintBoundary(child: _ambientGlow(rose, 460)),
        ),
        Positioned(
          bottom: -180,
          left: -150,
          child: RepaintBoundary(
            child: _ambientGlow(
              (_dark
                      ? LiquidGlassTheme.darkBackdropCyan
                      : LiquidGlassTheme.lightBackdropCyan)
                  .withValues(alpha: _dark ? 0.14 : 0.18),
              460,
            ),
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
        debugPrint('Liquid glass: quality $from → $to (automatic).');
      }
    },
    child: MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      scaffoldMessengerKey: _messengerKey,
      locale: _locale.locale,
      supportedLocales: LocaleController.supportedLocales,
      // The first launch follows the system: Russian for `ru`, English for
      // every other language, instead of falling back to the first supported
      // locale the way the default resolver does.
      localeListResolutionCallback: (locales, supported) =>
          _locale.locale ?? LocaleController.resolveSystem(locales),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final english = Localizations.localeOf(context).languageCode == 'en';
        // Outermost: the theme-reveal snapshot covers the whole window
        // (ambient backdrop included) in every glass mode.
        return ThemeRevealScope(
          child: AppAccessibility(
            reduceMotion: _reduceMotion,
            reduceTransparency: _reduceTransparency,
            child: DatasetTextScope(
              text: english
                  ? DatasetText.cachedEnglish ?? DatasetText.russian
                  : DatasetText.russian,
              child: GlassModeScope(
                mode: _glassMode,
                child: _ambientBackground(child),
              ),
            ),
          ),
        );
      },
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: switch (_themeMode) {
        'system' => ThemeMode.system,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.light,
      },
      home: LaunchIntro(
        dark: _dark,
        // The intro overlays the starting UI: while the preferences load the
        // placeholder stays empty, and the spinner remains as a fallback if
        // storage is slower than the animation.
        child: !_ready
            ? const Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(child: CircularProgressIndicator()),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  // The keyboard state is read above the Scaffold: the body's
                  // MediaQuery has the bottom view insets stripped.
                  final keyboardOpen =
                      MediaQuery.viewInsetsOf(context).bottom > 0;
                  if (_headerShownTab != _tab) {
                    // A tab switch resets the hide gesture and brings the
                    // header back, so every screen opens with its context
                    // line.
                    _headerShownTab = _tab;
                    _headerDeltaAccum = 0;
                    _headerVisible.value = true;
                  }
                  return Scaffold(
                    backgroundColor: Colors.transparent,
                    extendBody: !wide,
                    appBar: wide ? _appBar(wide: true) : null,
                    body: wide
                        ? _wideNavigationBody(context)
                        : _narrowBody(context, keyboardOpen: keyboardOpen),
                    bottomNavigationBar: wide ? null : _mobileNavigationBar(),
                  );
                },
              ),
      ),
      navigatorKey: _navigatorKey,
    ),
  );

  Widget _currentScreen(BuildContext context, {required bool wide}) {
    return AppMotionSwitcher(
      index: _tab,
      builder: (context, index) => switch (index) {
        0 => _intakeScreen(wide: wide),
        1 => _journalScreen(context, wide: wide),
        2 => _statsScreen(context, wide: wide),
        3 => _deviceScreen(context, wide: wide),
        _ => _aboutScreen(context, wide: wide),
      },
    );
  }

  /// The «Устройство» section: device information on the left, iPhone
  /// firmware on the right; narrow windows switch the two panes with the
  /// segmented control. Stage B ships the empty shells — device discovery,
  /// status and statistics arrive with the DeviceDetector (stage C), and
  /// «Прошивка» becomes available only for an iPhone in a suitable mode.
  Widget _deviceScreen(BuildContext context, {required bool wide}) {
    final l10n = AppLocalizations.of(context);
    final quality = LiquidGlassTheme.maxQuality(
      _glassMode,
      defaultTargetPlatform,
    );
    return RepaintBoundary(
      child: DeviceSectionScope(
        detector: _deviceDetector,
        child: ScrollAffordance(
          controller: _deviceScroll,
          hintKey: 'device',
          child: ListView(
            controller: _deviceScroll,
            padding: _screenScrollPadding(context, wide: wide),
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoPanes = constraints.maxWidth >= 900;
                  if (twoPanes) {
                    // Very wide windows (≥ deviceRailBreakpoint): the
                    // «Информация» pane takes the full width (device cards
                    // stop losing half the window to an almost-empty
                    // «Прошивка» pane) and the summary + «Прошивка» share a
                    // right-hand rail. When a Recovery/DFU iPhone needs the
                    // full restore flow, the classic 50/50 two-pane split
                    // stays so the restore pane keeps its width.
                    return ListenableBuilder(
                      listenable: _deviceDetector,
                      builder: (context, _) {
                        final railLayout = deviceUsesRailLayout(
                          constraints.maxWidth,
                          _deviceDetector.devices,
                        );
                        if (railLayout) {
                          return DeviceInfoCards(
                            detector: _deviceDetector,
                            probeService: BatteryProbeService.production(),
                            firmwareAside: _deviceFirmwareSection(context),
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppTokens.space4,
                                  right: AppTokens.space4,
                                ),
                                child: _deviceInfoSection(context),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppTokens.space4,
                                ),
                                child: _deviceFirmwareSection(context),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppTokens.space4,
                        ),
                        child: AppSegmentedControl(
                          options: [
                            l10n.deviceSegmentInfo,
                            l10n.deviceSegmentFirmware,
                          ],
                          selectedIndex: _devicePane,
                          onSelected: (index) =>
                              setState(() => _devicePane = index),
                          mode: _glassMode,
                          quality: quality,
                        ),
                      ),
                      _devicePane == 0
                          ? _deviceInfoSection(context)
                          : _deviceFirmwareSection(context),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// «Информация об устройствах»: one card per connected device once the
  /// DeviceDetector lands; for now the shared empty state.
  Widget _deviceInfoSection(BuildContext context) {
    return DeviceInfoCards(
      detector: _deviceDetector,
      probeService: BatteryProbeService.production(),
    );
  }

  /// «Прошивка»: reachable only for an iPhone; other platforms and modes
  /// get the explanatory empty state required by the navigation spec.
  Widget _deviceFirmwareSection(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSection(
      id: 'device-firmware',
      title: l10n.deviceFirmwareSectionTitle,
      child: DeviceFirmwarePane(
        detector: _deviceDetector,
        controllerFor: _restoreControllerFor,
      ),
    );
  }

  Widget _entrance(String id, int index, Widget child) =>
      AppEntrance(key: ValueKey('entrance-$id'), index: index, child: child);

  /// Controlled expansion of a collapsible [AppSection]; [byDefault] applies
  /// until the user toggles the section.
  bool _sectionOpen(String id, {required bool byDefault}) =>
      _sectionExpanded[id] ?? byDefault;

  void _setSectionExpanded(String id, bool value) =>
      setState(() => _sectionExpanded[id] = value);

  /// Padding of the scrolling screen content.
  ///
  /// On a narrow layout the Scaffold (`extendBody`) reports the floating
  /// bottom bar including the system safe area as the body's bottom
  /// [MediaQuery.padding], so the last card can be pulled fully above the
  /// bar — the old fixed 112 px constant did not track the real bar height
  /// or the device gesture area. The trailing peek keeps the next element
  /// partially visible at the edge while scrolling. On wide layouts the
  /// sidebar sits beside the content, so plain page padding stays.
  EdgeInsets _screenScrollPadding(BuildContext context, {required bool wide}) {
    // Narrow: the content clears the floating header capsule once (system
    // top inset + gap + capsule height + page padding). The inset is
    // constant while scrolling — the capsule slides out behind it without
    // the layout jumping. The system top inset used to be consumed by the
    // removed AppBar.
    final topInset =
        MediaQuery.paddingOf(context).top +
        AppDimens.headerCapsuleTopGap +
        AppDimens.headerCapsuleHeight +
        AppTokens.space4;
    return ScrollAffordance.peekPadding(
      padding: EdgeInsets.fromLTRB(
        wide
            ? LiquidGlassTheme.sidebarInset +
                  LiquidGlassTheme.sidebarWidth +
                  LiquidGlassTheme.sidebarContentGap
            : 16,
        wide ? AppTokens.space4 : topInset,
        16,
        wide ? 16 : MediaQuery.paddingOf(context).bottom,
      ),
      axis: Axis.vertical,
      extent: AppTokens.space4,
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
          child: ScrollAffordance(
            controller: _intakeScroll,
            hintKey: 'intake',
            child: SingleChildScrollView(
              key: const ValueKey('intake-screen-scroll'),
              controller: _intakeScroll,
              padding: _screenScrollPadding(context, wide: wide),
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
        ),
      );
    },
  );

  Widget _formContent(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // One obvious primary action, full width and taller than the
              // regular controls; the secondary commands split the row below.
              _intakeAction(
                context,
                label: l10n.actionSaveToJournal,
                onPressed: () => _saveCase(),
                primary: true,
              ),
              const SizedBox(height: AppDimens.buttonGap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _intakeAction(
                      context,
                      label: l10n.actionExample,
                      onPressed: _loadExample,
                    ),
                  ),
                  const SizedBox(width: AppDimens.buttonGap),
                  Expanded(
                    child: _intakeAction(
                      context,
                      label: l10n.actionClear,
                      onPressed: _clearDraft,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppDimens.sectionGap),
      ],
    );
  }

  /// Glass action button of the intake screen.
  ///
  /// The height grows with the accessibility text scale so the label wraps
  /// instead of clipping at large font sizes.
  Widget _intakeAction(
    BuildContext context, {
    required String label,
    required VoidCallback onPressed,
    bool primary = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    final scale =
        (scaler.scale(AppDimens.controlFontSize) / AppDimens.controlFontSize)
            .clamp(1.0, 2.0);
    final base = primary
        ? AppDimens.primaryActionHeight
        : AppDimens.controlHeight;
    return GlassSurfaceButton(
      mode: _glassMode,
      quality: _glassQuality,
      onPressed: onPressed,
      height: base * scale,
      // Same treatment as the selected pill: a saturated primary flood in the
      // grouped shader tier needs an own layer.
      selected: primary,
      tintColor: primary ? scheme.primary : null,
      foregroundColor: primary ? scheme.onPrimary : null,
      useOwnLayer: primary,
      semanticLabel: label,
      child: Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: const TextStyle(
          fontSize: AppDimens.controlFontSize,
          fontWeight: AppDimens.controlFontWeight,
        ),
      ),
    );
  }

  Widget _deviceCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
    // Deliberate deviation from the 796dbaf reference (agreed in the task):
    // the block is a glass card, not an opaque Material card, and its rows
    // follow the intake order — date first, then model, platform, complaint.
    return Padding(
      // Keeps the shared card rhythm (theme cards carry a bottom margin).
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'device',
        // Mandatory block: always mounted, not collapsible.
        title: l10n.deviceInfoTitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // One "about device" block: date, model, platform and complaint
            // as plain rows separated by thin dividers, no nested cards.
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final current =
                      DateTime.tryParse(_draft.date) ?? DateTime.now();
                  final navigatorContext = _navigatorKey.currentContext;
                  if (navigatorContext == null) {
                    _showMessage(_l10n.screenLoading);
                    return;
                  }
                  final selected = await showAppDatePicker(
                    context: navigatorContext,
                    initialDate: current,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    title: l10n.dateIntake,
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
            ),
            AppSection.rowDivider,
            Autocomplete<String>(
              key: ValueKey(_formRevision),
              initialValue: TextEditingValue(text: _draft.model),
              optionsBuilder: (value) {
                if (value.text.isEmpty) {
                  return widget.dataset.models;
                }
                return widget.dataset.models.where(
                  (model) =>
                      model.toLowerCase().contains(value.text.toLowerCase()),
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
                        decoration: InputDecoration(
                          labelText: l10n.fieldModel,
                          hintText: l10n.fieldModelHint,
                        ),
                        onChanged: (value) => _edit(() {
                          _draft.model = value;
                          _autoPlatform();
                        }),
                      ),
            ),
            AppSection.rowDivider,
            AppSelectField(
              label: l10n.fieldPlatform,
              icon: Icons.devices_outlined,
              value:
                  const {
                    '',
                    'iOS',
                    'Android',
                    'Другое',
                  }.contains(_draft.platform)
                  ? _draft.platform
                  : '',
              options: [
                OverlayOption(value: '', label: l10n.platformNone),
                const OverlayOption(value: 'iOS', label: 'iOS'),
                const OverlayOption(value: 'Android', label: 'Android'),
                OverlayOption(value: _otherConfirmed, label: l10n.other),
              ],
              onChanged: (value) => _edit(() => _draft.platform = value ?? ''),
            ),
            AppSection.rowDivider,
            TextFormField(
              key: ValueKey('desc-$_formRevision'),
              initialValue: _draft.description,
              decoration: InputDecoration(
                labelText: l10n.fieldComplaint,
                hintText: l10n.fieldComplaintHint,
              ),
              onChanged: (value) => _edit(() => _draft.description = value),
            ),
            // Dividers only separate the rows above; the complaint chooser
            // keeps its own breathing room without a trailing divider.
            const SizedBox(height: AppTokens.space4),
            Text(
              l10n.complaintsTitle,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: AppDimens.labelFieldGap),
            Wrap(
              spacing: AppDimens.buttonGap,
              runSpacing: AppDimens.buttonGap,
              children: widget.dataset.scenarios.values.map((scenario) {
                final selected = _draft.complaint == scenario.name;
                return AppPillButton(
                  label: text(scenario.name),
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
  }

  /// Label of an extra client field; the stored keys stay canonical.
  String _extraFieldLabel(AppLocalizations l10n, String key) => switch (key) {
    'client' => l10n.fieldClient,
    'phone' => l10n.fieldPhone,
    'imei' => l10n.fieldImei,
    'lock' => l10n.fieldLock,
    'kit' => l10n.fieldKit,
    'look' => l10n.fieldLook,
    'prepay' => l10n.fieldPrepay,
    'consent' => l10n.fieldConsent,
    _ => key,
  };

  Widget _clientCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // While the user has not toggled the block, its state follows the
    // draft: anything already filled opens it on entry. Once toggled, the
    // user's choice wins over the draft.
    final filled = _extraFields.any(
      (field) => (_draft.extra[field] ?? '').trim().isNotEmpty,
    );
    final clientName = (_draft.extra['client'] ?? '').trim();
    return Padding(
      // Keeps the shared card rhythm (theme cards carry a bottom margin).
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'client',
        title: l10n.clientInfoTitle,
        // Short header summary, refreshed on every draft change: the client
        // name when given, otherwise just "filled"; without any data the
        // header carries the "optional" mark. Flexible keeps the text
        // wrappable (the header row would otherwise give it unbounded
        // width and overflow at large text scales).
        summary: Flexible(
          child: Text(
            filled
                ? (clientName.isEmpty ? l10n.clientInfoFilled : clientName)
                : l10n.clientInfoOptional,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        collapsible: true,
        // Controlled mode: the existing _clientExpanded state (null until
        // the user toggles) stays the single source of truth.
        expanded: _clientExpanded ?? filled,
        onToggle: (value) => setState(() => _clientExpanded = value),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._extraFields.map((field) {
              if (field == 'consent') {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppSelectField(
                    label: _extraFieldLabel(l10n, field),
                    value:
                        const {
                          '',
                          'Согласие на вскрытие получено',
                          'Клиент отказался от вскрытия',
                        }.contains(_draft.extra[field])
                        ? _draft.extra[field] ?? ''
                        : '',
                    options: [
                      OverlayOption(value: '', label: l10n.platformNone),
                      OverlayOption(
                        value: 'Согласие на вскрытие получено',
                        label: l10n.consentGranted,
                      ),
                      OverlayOption(
                        value: 'Клиент отказался от вскрытия',
                        label: l10n.consentRefused,
                      ),
                    ],
                    onChanged: (value) => _edit(() {
                      // Typing is a user choice too: never auto-collapse the
                      // block under the user's hands.
                      _clientExpanded ??= true;
                      _draft.extra[field] = value ?? '';
                    }),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextFormField(
                  key: ValueKey('$field-$_formRevision'),
                  initialValue: _draft.extra[field],
                  decoration: InputDecoration(
                    labelText: _extraFieldLabel(l10n, field),
                  ),
                  onChanged: (value) => _edit(() {
                    _clientExpanded ??= true;
                    _draft.extra[field] = value;
                  }),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _sharedCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final done = widget.dataset.shared
        .where((key) => _engine.isKnown(_draft.answers[key]))
        .length;
    return Padding(
      // Keeps the shared card rhythm (theme cards carry a bottom margin).
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'shared',
        // Mandatory intake step: always mounted, not collapsible.
        title: l10n.observationSection,
        summary: Flexible(child: Text('$done / 8')),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.observationHint),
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
                child: Text(l10n.observationAllNo),
              ),
            ),
            ...widget.dataset.shared.map(
              (key) => _questionRow(key, _booleanChoices, scrollTarget: false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _calculatorCard() => _CalculatorCard(
    onPut: (voltage, amps) {
      if (_draft.complaint.isEmpty) {
        _showMessage(_l10n.chooseComplaintFirst);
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
        _showMessage(_l10n.calcNoFields);
        return;
      }
      if (voltage == null && amps == null) {
        _showMessage(_l10n.calcEnterValue);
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
      _showMessage(_l10n.calcApplied);
    },
  );

  Widget _checksCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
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
    return Padding(
      // Keeps the shared card rhythm (theme cards carry a bottom margin).
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'checks',
        // Mandatory measurement input: expanded until the user collapses it;
        // the controlled state lives in _sectionExpanded by the section id.
        title: l10n.sectionChecks(text(_draft.complaint)),
        summary: Flexible(child: Text('$answered / ${questions.length}')),
        collapsible: true,
        expanded: _sectionOpen('checks', byDefault: true),
        onToggle: (value) => _setSectionExpanded('checks', value),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppTokens.space2),
            AppSegmentedControl(
              key: const ValueKey('question-filter'),
              options: [
                l10n.filterAll,
                l10n.filterUnchecked,
                l10n.filterChecked,
              ],
              selectedIndex: _questionFilter,
              onSelected: (index) => setState(() => _questionFilter = index),
              mode: _glassMode,
              quality: LiquidGlassTheme.maxQuality(
                _glassMode,
                defaultTargetPlatform,
              ),
            ),
            const SizedBox(height: AppDimens.questionGap),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppTokens.space3),
                child: Text(l10n.noChecksForFilter),
              ),
            ...filtered.map((question) {
              return _questionRow(
                question.label,
                question.isBoolean
                    ? _booleanChoices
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
  }) {
    return Padding(
      key: scrollTarget
          ? _questionKeys.putIfAbsent(label, () => GlobalKey())
          : null,
      // Questions are separated by space only: one even gap per row.
      padding: const EdgeInsets.only(bottom: AppDimens.questionGap),
      child: LayoutBuilder(
        // The scope lives under MaterialApp, so it must be read from the
        // builder's context rather than the State's (which is above it).
        builder: (context, constraints) {
          final text = DatasetTextScope.of(context);
          return constraints.maxWidth < 560
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      text(label),
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppDimens.labelFieldGap),
                    _questionControl(context, label, choices),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Text(
                        text(label),
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    const SizedBox(width: AppDimens.labelFieldGap),
                    Flexible(child: _questionControl(context, label, choices)),
                  ],
                );
        },
      ),
    );
  }

  Widget _questionControl(
    BuildContext context,
    String label,
    List<String>? choices,
  ) {
    final l10n = AppLocalizations.of(context);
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
                ? l10n.unitVolt
                : question?.kind == 'a'
                ? l10n.unitAmp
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
      // Free-form answers never scroll horizontally (ПРАВКА 1). «Лаконично»:
      // equal cells with one sliding indicator, no dividers; «не проверено» /
      // «не замерено» is the empty state — nothing is rendered for it and
      // nothing counts as selected; a repeated tap on the selected choice
      // clears the stored answer back to the empty state.
      return AppAnswerChoices(
        key: ValueKey('answer-$label'),
        values: choices,
        labels: [for (final value in choices) _answerLabel(l10n, value)],
        selectedValue: storedValue != null && choices.contains(storedValue)
            ? storedValue
            : null,
        onSelected: (value) => _setAnswer(label, value),
        onDeselected: () => _setAnswer(label, null),
        mode: _glassMode,
        quality: _glassQuality,
      );
    }
    return AppSegmentedControl(
      key: ValueKey('answer-$label'),
      options: choices.map((value) => _answerLabel(l10n, value)).toList(),
      selectedIndex: choices.indexOf(selected),
      onSelected: (index) => _setAnswer(label, choices[index]),
      mode: _glassMode,
      quality: LiquidGlassTheme.maxQuality(_glassMode, defaultTargetPlatform),
      selectedValue: selected,
    );
  }

  /// Display text of a score reason.
  ///
  /// Rule texts come from the dataset and are translated through
  /// [DatasetText]; the practice-frequency reason is generated from numbers so
  /// it can be pluralized and formatted per locale.
  String _reasonText(
    AppLocalizations l10n,
    DatasetText text,
    ScoreReason reason,
  ) {
    final calibration = reason.calibration;
    if (calibration == null) return text(reason.text);
    final current = calibration.currentPercent;
    return current == null
        ? l10n.calibrationReasonStart(calibration.startPercent)
        : l10n.calibrationReason(calibration.startPercent, current);
  }

  /// Display label for a stored answer value.
  ///
  /// The stored values stay canonical (`да` / `нет` / `не проверено`), because
  /// they are compared by the engine and saved in records.
  String _answerLabel(AppLocalizations l10n, String value) => switch (value) {
    'да' => l10n.answerYes,
    'нет' => l10n.answerNo,
    'не проверено' || 'не замерено' || 'не замерялся' => '—',
    _ => value,
  };

  Widget _resultContent(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
    if (_draft.complaint.isEmpty) {
      return _entrance(
        'empty-result',
        0,
        Padding(
          // Keeps the shared card rhythm (theme cards carry a bottom margin).
          padding: const EdgeInsets.only(bottom: AppTokens.space4),
          child: AppSection(
            id: 'result-empty',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.resultsTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppTokens.space2),
                Text(l10n.resultsEmpty),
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
        _notice(color: theme.colorScheme.error, text: l10n.alertBatterySwollen),
      );
    }
    if (_draft.answers['Следы влаги'] == 'да' ||
        _draft.answers['Индикатор влаги сработал'] == 'да') {
      alerts.add(
        _notice(
          color: LiquidGlassTheme.warning(theme.brightness),
          text: l10n.alertMoisture,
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
            title: l10n.resultsTitle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.answeredOfTotal(
                    evaluation.answered,
                    evaluation.total,
                    evaluation.minimum,
                  ),
                ),
                const SizedBox(height: 8),
                AppSpringValue(
                  target: (evaluation.answered / evaluation.minimum)
                      .clamp(0, 1)
                      .toDouble(),
                  builder: (context, value) => _ProgressLine(
                    value: value,
                    color: theme.colorScheme.primary,
                    trackColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
          )
        else if (top.score < 4)
          _resultCard(
            context,
            title: l10n.cannotDistinguish,
            child: Text(
              l10n.bestVersionHint(text(top.name), _format(top.score)),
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
                ? l10n.resultTwoClose
                : l10n.resultTopCause,
            hypothesis: top,
            next: text(evaluation.scenario.hypothesisByName[top.name]!.next),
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
              title: l10n.competitorVersion,
              hypothesis: alternative,
              next: text(
                evaluation.scenario.hypothesisByName[alternative.name]!.next,
              ),
            )
          else if (alternative != null && alternative.score >= 3)
            _resultCard(
              context,
              title: l10n.resultAlternative,
              child: Text(
                '${text(alternative.name)} · '
                '${l10n.pointsShort(_format(alternative.score))}\n\n'
                '${text(evaluation.scenario.hypothesisByName[alternative.name]!.next)}',
              ),
            ),
        ],
        if (nextChecks.isNotEmpty)
          _entrance(
            'result-next-checks',
            3,
            Padding(
              // Keeps the shared card rhythm (theme cards carry a bottom
              // margin).
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: AppSection(
                id: 'result-next-checks',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.resultNextChecks),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: nextChecks
                          .map(
                            (key) => ActionChip(
                              backgroundColor:
                                  theme.colorScheme.surfaceContainerHighest,
                              label: Text(
                                text(key),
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
          Padding(
            // Keeps the shared card rhythm (theme cards carry a bottom
            // margin).
            padding: const EdgeInsets.only(bottom: AppTokens.space4),
            child: AppSection(
              id: 'result-all-hypotheses',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.resultAllVersions,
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
                              Expanded(child: Text(text(item.name))),
                              // The share note wraps instead of pushing the
                              // row past the edge at large text scales.
                              Flexible(
                                child: Text(
                                  '${l10n.pointsShort(_format(item.score))} · ~${(share * 100).round()}%',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          AppSpringValue(
                            target: (item.score / barMax)
                                .clamp(0, 1)
                                .toDouble(),
                            builder: (context, value) => _ProgressLine(
                              value: value,
                              color: item == top && item.score >= 4
                                  ? LiquidGlassTheme.success(theme.brightness)
                                  : theme.colorScheme.primary,
                              trackColor:
                                  theme.colorScheme.surfaceContainerHighest,
                            ),
                          ),
                          AppExpansionSection(
                            title: l10n.resultWhyScore,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: item.reasons
                                  .map(
                                    (reason) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: AppTokens.space1,
                                      ),
                                      child: Text(
                                        '${reason.points > 0 ? '+' : ''}${_format(reason.points)} · ${_reasonText(l10n, text, reason)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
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
                    '${l10n.resultScoreNote} '
                    '${l10n.calibrationLine(calibration.count)}'
                    '${calibration.modelCount == 0 ? '' : l10n.calibrationModel(calibration.modelCount)}.',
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
          Padding(
            // Keeps the shared card rhythm (theme cards carry a bottom
            // margin).
            padding: const EdgeInsets.only(bottom: AppTokens.space4),
            child: AppSection(
              id: 'act',
              // Collapsible; the act text lives in the external
              // _actController, so unloading the content keeps it.
              title: l10n.actBlockTitle,
              collapsible: true,
              expanded: _sectionOpen('act', byDefault: true),
              onToggle: (value) => _setSectionExpanded('act', value),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                        label: Text(l10n.actionCopyAct),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _printAct(_actController.text),
                        icon: const Icon(Icons.print_outlined),
                        label: Text(l10n.actionPrint),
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
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
    final all = [..._cases]
      ..sort((a, b) => (b.timestamp ?? 0).compareTo(a.timestamp ?? 0));
    final confirmed = all.where((item) => item.confirmed.isNotEmpty).length;
    final models = all
        .map((item) => item.model.trim().toLowerCase())
        .where((item) => item.isNotEmpty)
        .toSet()
        .length;
    final metrics = [
      (l10n.statsTotalCases, '${all.length}'),
      (l10n.statsConfirmed, '$confirmed'),
      (l10n.statsUniqueModels, '$models'),
    ];
    final query = _journalSearch.trim().toLowerCase();
    final filtered = all.where((item) {
      if (_journalComplaint.isNotEmpty && item.complaint != _journalComplaint) {
        return false;
      }
      if (_journalStatus == 'open' && item.confirmed.isNotEmpty) {
        return false;
      }
      if (_journalStatus == 'confirmed' && item.confirmed.isEmpty) {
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
      child: ScrollAffordance(
        controller: _journalScroll,
        hintKey: 'journal',
        child: ListView.builder(
          controller: _journalScroll,
          padding: _screenScrollPadding(context, wide: wide),
          itemCount: headerItems + filtered.length,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                // Keeps the shared card rhythm (theme cards carry a bottom
                // margin).
                padding: const EdgeInsets.only(bottom: AppTokens.space4),
                child: AppSection(
                  id: 'journal-metrics',
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // Three journal metrics get their own column count instead of
                      // leaving an empty fourth slot on wide screens.
                      final columns = constraints.maxWidth < 680
                          ? 2
                          : metrics.length.clamp(2, 4);
                      return _metricGrid(
                        context,
                        columns: columns,
                        metrics: metrics,
                      );
                    },
                  ),
                ),
              );
            }
            if (index == 1) {
              if (!showBackup) return const SizedBox.shrink();
              return _notice(
                color: LiquidGlassTheme.warning(Theme.of(context).brightness),
                text: backupDays == null
                    ? l10n.journalBackupNever
                    : l10n.journalBackupDays(backupDays),
              );
            }
            if (index == 2) {
              return Padding(
                // Keeps the shared card rhythm (theme cards carry a bottom
                // margin).
                padding: const EdgeInsets.only(bottom: AppTokens.space4),
                child: AppSection(
                  id: 'journal-filters',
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
                              // Flexible keeps the title from pushing the menu
                              // button off the card at a large text scale.
                              Flexible(
                                child: Text(
                                  l10n.journalTitle,
                                  style: Theme.of(context).textTheme.titleLarge,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: AppTokens.space1),
                              IconButton(
                                tooltip: l10n.actionMore,
                                icon: const Icon(Icons.more_vert),
                                onPressed: _showJournalActions,
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: AppTokens.space2,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _exportJson,
                                icon: const Icon(Icons.data_object, size: 18),
                                label: Text(l10n.journalExportJson),
                              ),
                              OutlinedButton.icon(
                                onPressed: _exportCsv,
                                icon: const Icon(Icons.table_view, size: 18),
                                label: Text(l10n.journalExportCsv),
                              ),
                              OutlinedButton.icon(
                                onPressed: _importJson,
                                icon: const Icon(Icons.upload_file, size: 18),
                                label: Text(l10n.journalImportJson),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _journalSearchController,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: l10n.journalSearchHint,
                        ),
                        onChanged: (value) =>
                            setState(() => _journalSearch = value),
                      ),
                      const SizedBox(height: 8),
                      AppSelectField(
                        label: l10n.journalFilterStatus,
                        icon: Icons.filter_alt_outlined,
                        value: _journalStatus,
                        options: [
                          OverlayOption(
                            value: 'all',
                            label: l10n.journalStatusAll,
                          ),
                          OverlayOption(
                            value: 'open',
                            label: l10n.journalStatusOpen,
                          ),
                          OverlayOption(
                            value: 'confirmed',
                            label: l10n.journalStatusConfirmed,
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _journalStatus = value ?? 'all'),
                      ),
                      const SizedBox(height: AppTokens.space2),
                      AppSelectField(
                        label: l10n.journalFilterComplaint,
                        icon: Icons.category_outlined,
                        value: _journalComplaint,
                        options: [
                          OverlayOption(
                            value: '',
                            label: l10n.journalAllComplaints,
                          ),
                          ...widget.dataset.scenarios.keys.map(
                            (name) =>
                                OverlayOption(value: name, label: text(name)),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _journalComplaint = value ?? ''),
                      ),
                      const SizedBox(height: AppTokens.space2),
                      if (_selectionMode)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: AppTokens.space2,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.journalSelectedCount(
                                    _selectedCaseIds.length,
                                  ),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              TextButton(
                                onPressed: _exitSelection,
                                child: Text(l10n.actionCancel),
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
                                              (item) => _selectedCaseIds
                                                  .contains(_caseKey(item)),
                                            )
                                            .toList(growable: false);
                                        await _deleteCases(selected);
                                      },
                                icon: const Icon(Icons.delete_outline),
                                label: Text(l10n.actionDelete),
                              ),
                            ],
                          ),
                        ),
                      if (filtered.isEmpty) _emptyJournal(context, all.isEmpty),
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
          duration: AppTokens.duration(context, AppTokens.motionSlow),
          curve: AppTokens.easeMove,
          alignment: 0.35,
        );
      }
    });
  }

  Widget _emptyJournal(BuildContext context, bool journalIsEmpty) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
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
                ? l10n.journalEmptyTitle
                : l10n.journalFilteredEmptyTitle,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            journalIsEmpty
                ? l10n.journalEmptyBody
                : l10n.journalFilteredEmptyBody,
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          if (journalIsEmpty) ...[
            const SizedBox(height: AppTokens.space4),
            FilledButton.icon(
              onPressed: () => _selectSection(0),
              icon: const Icon(Icons.assignment_outlined),
              label: Text(l10n.actionGoToIntake),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showJournalActions() async {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    final l10n = _l10n;
    final action = await showAppSelect(
      context: context,
      title: l10n.journalTitle,
      options: [
        OverlayOption(
          value: 'select',
          label: l10n.journalSelectRecords,
          icon: Icons.checklist,
        ),
        OverlayOption(
          value: 'clear',
          label: l10n.journalClear,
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
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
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
    final panel = Padding(
      // Keeps the shared card rhythm (theme cards carry a bottom margin).
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'case-$key',
        title:
            '${_formatDate(context, item.date)} · '
            '${item.model.isEmpty ? '—' : item.model}',
        // Header summary: the confirm status; the forecast line moved into
        // the content (the shell header is a single row). Flexible keeps
        // the text wrappable at large text scales.
        summary: Flexible(
          child: Text(
            item.confirmed.isEmpty
                ? l10n.journalStatusOpenBadge
                : item.confirmed == _otherConfirmed
                ? l10n.other
                : text(item.confirmed),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        collapsible: true,
        // The list is lazy: the expansion lives in the app State keyed by
        // the stable case key, so it survives scrolling. Collapsed by
        // default.
        expanded: _journalExpanded.contains(key),
        onToggle: (value) => setState(() {
          if (value) {
            _journalExpanded.add(key);
          } else {
            _journalExpanded.remove(key);
          }
        }),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.journalForecast(text(item.complaint), text(forecast)),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SelectableText(actText),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _copyAct(actText),
                  icon: const Icon(Icons.copy),
                  label: Text(l10n.actionCopyActShort),
                ),
                OutlinedButton.icon(
                  onPressed: () => _printAct(actText),
                  icon: const Icon(Icons.print_outlined),
                  label: Text(l10n.actionPrintAct),
                ),
                OutlinedButton(
                  onPressed: () => _openCase(item),
                  child: Text(l10n.actionOpen),
                ),
                OutlinedButton(
                  onPressed: () => _saveCase(existing: item),
                  child: Text(l10n.actionConfirm),
                ),
                IconButton(
                  tooltip: l10n.deleteRecordTooltip,
                  onPressed: () => _removeCase(item),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // Long press starts multi-selection; a completed swipe deletes with an
    // undo toast instead of a confirm dialog.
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
              l10n.actionDelete,
              style: TextStyle(
                color: AppTokens.onColor(AppTokens.danger(theme.brightness)),
                fontWeight: AppTokens.weightSemibold,
              ),
            ),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        // A completed swipe deletes right away; the undo toast from
        // _deleteCases is the safety net, replacing the confirm dialog.
        await _deleteCases([item]);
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
                  semanticLabel: l10n.selectRecordSemantics(
                    _formatDate(context, item.date),
                  ),
                  onChanged: (_) => _toggleSelection(item),
                ),
              ),
            Expanded(
              // Selection toggles answer to the touch itself (canon rule 1);
              // outside selection mode the card has no tap action.
              child: AppPressScale(
                enabled: _selectionMode,
                child: GestureDetector(
                  onTap: _selectionMode ? () => _toggleSelection(item) : null,
                  child: panel,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statsScreen(BuildContext context, {required bool wide}) {
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
    final scenarios = widget.dataset.scenarios.values.toList(growable: false);
    final stats = _scenarioStatsCache ??= {
      for (final scenario in scenarios)
        scenario.name: _computeScenarioStats(scenario),
    };
    var evaluatedTotal = 0;
    var confirmedTotal = 0;
    var topOneTotal = 0;
    var topTwoTotal = 0;
    for (final item in stats.values) {
      evaluatedTotal += item.evaluated;
      confirmedTotal += item.confirmedCount;
      topOneTotal += item.topOne;
      topTwoTotal += item.topTwo;
    }
    // The two-level collapsible faults block: one widget holds the group
    // expansion state, so it must be a single element of the builder list —
    // splitting the groups across indices would dispose the state on scroll.
    final faultGroups = [
      for (final scenario in scenarios)
        () {
          final item = stats[scenario.name]!;
          return FaultGroup(
            id: scenario.name,
            icon: Text(scenario.icon),
            title: text(scenario.name),
            subtitle: l10n.statsConfirmedCount(item.confirmedCount),
            countLabel: l10n.faultsHypothesesCount(scenario.hypotheses.length),
            rows: [
              for (final row in item.hypothesisRows)
                FaultRow(
                  title: text(row.name),
                  subtitle: l10n.statsStartLine(
                    row.prior,
                    row.observed,
                    row.current,
                  ),
                ),
              FaultRow(
                title: item.evaluated > 0
                    ? l10n.statsHitRate(
                        item.topOne,
                        item.topTwo,
                        item.evaluated,
                        (item.topOne / item.evaluated * 100).round(),
                        (item.topTwo / item.evaluated * 100).round(),
                      )
                    : l10n.statsNoData,
              ),
              if (item.misses.isNotEmpty)
                FaultRow(
                  title: l10n.statsMisses(item.misses.length),
                  subtitle: item.misses
                      .map(
                        (miss) => l10n.statsMissLine(
                          _formatDate(context, miss.date),
                          miss.model,
                          text(miss.tester),
                          text(miss.confirmed),
                        ),
                      )
                      .join('\n'),
                ),
            ],
          );
        }(),
    ];
    return RepaintBoundary(
      // Scenario cards build lazily; their numbers come from the cache above,
      // so opening the tab no longer evaluates every saved case.
      child: ScrollAffordance(
        controller: _statsScroll,
        hintKey: 'stats',
        child: ListView.builder(
          controller: _statsScroll,
          padding: _screenScrollPadding(context, wide: wide),
          itemCount: 2,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                // Keeps the shared card rhythm (theme cards carry a bottom
                // margin).
                padding: const EdgeInsets.only(bottom: AppTokens.space4),
                child: AppSection(
                  id: 'stats-metrics',
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth < 680 ? 2 : 4;
                      return _metricGrid(
                        context,
                        columns: columns,
                        metrics: [
                          (l10n.statsEvaluated, '$evaluatedTotal'),
                          (
                            l10n.statsTop1,
                            evaluatedTotal == 0
                                ? '—'
                                : '${(topOneTotal / evaluatedTotal * 100).round()}%',
                          ),
                          (
                            l10n.statsTop2,
                            evaluatedTotal == 0
                                ? '—'
                                : '${(topTwoTotal / evaluatedTotal * 100).round()}%',
                          ),
                          (
                            l10n.statsScenarios,
                            '${widget.dataset.scenarios.length}',
                          ),
                        ],
                      );
                    },
                  ),
                ),
              );
            }
            return _entrance(
              'stats-faults',
              1,
              FaultsSection(
                title: l10n.faultsTitle,
                countLabel: l10n.faultsGroupsCount(
                  widget.dataset.scenarios.length,
                ),
                summary: l10n.faultsSummary(evaluatedTotal, confirmedTotal),
                groups: faultGroups,
                sectionExpanded: _statsFaultsExpanded,
                onSectionChanged: (value) =>
                    setState(() => _statsFaultsExpanded = value),
                expandedGroups: _statsExpandedGroups,
                onGroupChanged: (id, expanded) => setState(() {
                  if (expanded) {
                    _statsExpandedGroups.add(id);
                  } else {
                    _statsExpandedGroups.remove(id);
                  }
                }),
              ),
            );
          },
        ),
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
    final misses = <_Miss>[];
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
          _Miss(
            date: item.date,
            model: item.model,
            tester: result.ranked.first.name,
            confirmed: item.confirmed,
          ),
        );
      }
    }
    return _ScenarioStats(
      confirmedCount: confirmedCases.length,
      hypothesisRows: [
        for (final hypothesis in scenario.hypotheses)
          _HypothesisRow(
            name: hypothesis.name,
            prior: (hypothesis.prior / totalPrior * 100).round(),
            observed: calibration.all[hypothesis.name] ?? 0,
            current:
                (((widget.dataset.alpha * (hypothesis.prior / totalPrior)) +
                            (calibration.all[hypothesis.name] ?? 0)) /
                        (widget.dataset.alpha + calibration.count) *
                        100)
                    .round(),
          ),
      ],
      evaluated: evaluated,
      topOne: topOne,
      topTwo: topTwo,
      misses: List.unmodifiable(misses),
    );
  }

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
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(fontWeight: AppTokens.weightSemibold),
            ),
          ],
        ),
      );

  /// Display names of the accent palettes in the current language; shared by
  /// the picker and the section summary.
  Map<String, String> _accentLabels(AppLocalizations l10n) => {
    for (final palette in AppTokens.accents)
      palette.id: switch (palette.id) {
        'default' => l10n.accentDefault,
        'violet' => l10n.accentViolet,
        'green' => l10n.accentGreen,
        'teal' => l10n.accentTeal,
        'orange' => l10n.accentOrange,
        'red' => l10n.accentRed,
        'pink' => l10n.accentPink,
        'cyan' => l10n.accentCyan,
        _ => palette.id,
      },
  };

  /// One-line summary on the section header row: the current theme, accent
  /// and glass mode («Тема: тёмная · Акцент: по умолчанию · Стекло: полное»).
  String _customizationSummary(AppLocalizations l10n) =>
      l10n.customizationSummary(
        _dark ? l10n.themeNameDark : l10n.themeNameLight,
        _accentLabels(l10n)[_accentId] ?? l10n.accentDefault,
        LiquidGlassTheme.modeLabel(_glassMode, l10n),
      );

  /// Content of the «Кастомизация» section: three groups (theme, colours,
  /// liquid glass) separated by hairline dividers, plus the accessibility
  /// toggles that used to live in the deleted glass dialog.
  Widget _customizationContent(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Тема ──
        Text(l10n.customizationThemeGroup, style: theme.textTheme.labelLarge),
        const SizedBox(height: AppTokens.space2),
        Builder(
          // The circle originates from the segmented control itself.
          builder: (segmentContext) => AppSegmentedControl(
            // Short names: the glass segmented control does not wrap labels,
            // and the long forms («Светлая тема») overflow the narrow phone
            // at large text scales. The semantics («Тёмная тема») live on the
            // header button, which keeps its long label.
            options: [
              l10n.customizationThemeSystem,
              l10n.themeNameLight,
              l10n.themeNameDark,
            ],
            selectedIndex: switch (_themeMode) {
              'system' => 0,
              'dark' => 2,
              _ => 1,
            },
            onSelected: (index) {
              final mode = const ['system', 'light', 'dark'][index];
              if (mode == 'system') {
                // Following the system: brightness is unknown until it
                // changes, so no reveal — switch instantly.
                unawaited(_setThemeMode('system'));
                return;
              }
              unawaited(_toggleThemeFromContext(segmentContext));
            },
            mode: _glassMode,
            quality: _glassQuality,
          ),
        ),
        const SizedBox(height: AppTokens.space1),
        Text(
          l10n.customizationThemeSystemHint,
          style: theme.textTheme.bodySmall,
        ),
        AppSection.rowDivider,
        // ── Цвета ──
        Text(l10n.customizationColorsGroup, style: theme.textTheme.labelLarge),
        const SizedBox(height: AppTokens.space2),
        AppAccentPicker(
          labels: _accentLabels(l10n),
          selectedId: _accentId,
          onSelected: (id) => unawaited(_setAccentId(id)),
        ),
        AppSection.rowDivider,
        // ── Жидкое стекло ──
        Text(l10n.glassModeTitle, style: theme.textTheme.labelLarge),
        const SizedBox(height: AppTokens.space2),
        AppAnswerChoices(
          values: [for (final mode in LiquidGlassMode.values) mode.name],
          labels: [
            for (final mode in LiquidGlassMode.values)
              LiquidGlassTheme.modeLabel(mode, l10n),
          ],
          selectedValue: _glassMode.name,
          // 2×2 grid: every label stays on one line inside its cell
          // («Полное · Упрощённое» over «Матовое · Выключено»).
          columns: 2,
          onSelected: (name) =>
              unawaited(_setGlassMode(LiquidGlassMode.values.byName(name))),
          mode: _glassMode,
          quality: _glassQuality,
        ),
        const SizedBox(height: AppTokens.space2),
        Text(
          '${LiquidGlassTheme.modeDescription(_glassMode, l10n)} · '
          '${l10n.glassLoadLabel(LiquidGlassTheme.modeLoad(_glassMode, l10n))}',
          style: theme.textTheme.bodySmall,
        ),
        if (_glassMode.usesShader)
          Padding(
            padding: const EdgeInsets.only(top: AppTokens.space1),
            child: Text(
              l10n.glassEffectiveQuality(
                _glassQualityLabel(
                  l10n,
                  _effectiveGlassQuality ?? _glassQuality,
                ),
              ),
              style: theme.textTheme.bodySmall,
            ),
          ),
        // The accessibility toggles from the removed glass dialog keep their
        // place in the app: they live at the end of the glass group now.
        // Each tile carries its own transparent Material: ListTile paints on
        // the nearest Material ancestor, and the section glass fill must not
        // swallow the tiles' ink (the dialog surface provided one itself).
        AppSection.rowDivider,
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _reduceMotion,
            onChanged: (value) => unawaited(_setReduceMotion(value)),
            title: Text(l10n.accessibilityReduceMotion),
            subtitle: Text(
              l10n.accessibilityReduceMotionHint,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _reduceTransparency,
            onChanged: (value) => unawaited(_setReduceTransparency(value)),
            title: Text(l10n.accessibilityReduceTransparency),
            subtitle: Text(
              l10n.accessibilityReduceTransparencyHint,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
      ],
    );
  }

  Widget _aboutScreen(BuildContext context, {required bool wide}) {
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
    return ScrollAffordance(
      controller: _aboutScroll,
      hintKey: 'about',
      child: ListView(
        controller: _aboutScroll,
        padding: _screenScrollPadding(context, wide: wide),
        children: [
          _entrance(
            'about-overview',
            0,
            Padding(
              // Keeps the shared card rhythm (theme cards carry a bottom
              // margin).
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: AppSection(
                id: 'about-overview',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.aboutHowItWorks,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.aboutIntro),
                    const SizedBox(height: 8),
                    Text(
                      l10n.aboutFormula(
                        _format(widget.dataset.k),
                        _format(widget.dataset.alpha),
                        _format(widget.dataset.modelWeight),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.aboutStorage),
                    const SizedBox(height: 8),
                    SelectableText(
                      l10n.aboutVersion(UpdateBootstrap.versionString),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
          _entrance(
            'about-customization',
            1,
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: AppSection(
                id: 'about-customization',
                title: l10n.customizationTitle,
                collapsible: true,
                // Settings block: collapsed until the user opens it, like
                // the language and updates sections.
                expanded: _sectionOpen('about-customization', byDefault: false),
                onToggle: (value) =>
                    _setSectionExpanded('about-customization', value),
                summary: Flexible(
                  // One line, ellipsised on narrow screens: the summary must
                  // never push the header row past the section edge.
                  child: Text(
                    _customizationSummary(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                child: _customizationContent(context, l10n),
              ),
            ),
          ),
          _entrance(
            'about-display',
            2,
            Padding(
              // Keeps the shared card rhythm (theme cards carry a bottom
              // margin).
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: AppSection(
                id: 'about-display',
                title: l10n.aboutDisplayTitle,
                collapsible: true,
                // Compact informational block: expanded by default.
                expanded: _sectionOpen('about-display', byDefault: true),
                onToggle: (value) =>
                    _setSectionExpanded('about-display', value),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _displayInfoRow(
                      context,
                      l10n.displayCurrentRate,
                      _displayMode.currentHz == null
                          ? l10n.displayBySystem
                          : l10n.hzValue(_displayMode.currentHz!.round()),
                    ),
                    _displayInfoRow(
                      context,
                      l10n.displayMaxRate,
                      _displayMode.maxHz == null
                          ? l10n.displayUnknown
                          : l10n.hzValue(_displayMode.maxHz!.round()),
                    ),
                    _displayInfoRow(
                      context,
                      l10n.displayPowerSave,
                      _displayMode.powerSave ? l10n.displayOn : l10n.displayOff,
                    ),
                    if (!_displayMode.isSupported)
                      Padding(
                        padding: const EdgeInsets.only(top: AppTokens.space1),
                        child: Text(
                          l10n.displayPlatformManaged,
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
                        onSelected: (index) =>
                            _setRefreshPolicy(_displayMode.policies[index]),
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
            'about-language',
            3,
            Padding(
              // Keeps the shared card rhythm (theme cards carry a bottom
              // margin).
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: AppSection(
                id: 'about-language',
                title: l10n.languageTitle,
                collapsible: true,
                // Auxiliary block: collapsed until the user opens it.
                expanded: _sectionOpen('about-language', byDefault: false),
                onToggle: (value) =>
                    _setSectionExpanded('about-language', value),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSegmentedControl(
                      options: [
                        l10n.languageSystem,
                        l10n.languageRussian,
                        l10n.languageEnglish,
                      ],
                      selectedIndex: _locale.language.index,
                      onSelected: (index) =>
                          unawaited(_setLanguage(AppLanguage.values[index])),
                      mode: _glassMode,
                      quality: _glassQuality,
                    ),
                  ],
                ),
              ),
            ),
          ),
          _entrance(
            'about-updates',
            4,
            Padding(
              // Keeps the shared card rhythm (theme cards carry a bottom
              // margin).
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: AppSection(
                id: 'about-updates',
                title: l10n.updates,
                collapsible: true,
                // Auxiliary block: collapsed until the user opens it.
                expanded: _sectionOpen('about-updates', byDefault: false),
                onToggle: (value) =>
                    _setSectionExpanded('about-updates', value),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FilledButton.icon(
                      onPressed: _showUpdateSettings,
                      icon: const Icon(Icons.system_update),
                      label: Text(l10n.actionCheckUpdates),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _entrance(
            'about-support',
            5,
            Padding(
              // Keeps the shared card rhythm (theme cards carry a bottom
              // margin).
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: AppSection(
                id: 'about-support',
                title: l10n.supportTitle,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.supportHint),
                    const SizedBox(height: AppTokens.space3),
                    FilledButton.icon(
                      onPressed: _openBoosty,
                      icon: const Icon(Icons.favorite_outline),
                      label: Text(l10n.supportBoostyButton),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _entrance(
            'about-self-check',
            6,
            _SelfCheckCard(
              dataset: widget.dataset,
              engine: _engine,
              // The about list is lazy: the controlled expansion lives in
              // the app State keyed by the section id.
              expanded: _sectionOpen('about-selfcheck', byDefault: false),
              onToggle: (value) =>
                  _setSectionExpanded('about-selfcheck', value),
            ),
          ),
          _entrance(
            'about-faults',
            7,
            // The same two-level faults block as on the statistics tab; the
            // scenario data is shown without calibration numbers here.
            FaultsSection(
              title: l10n.faultsTitle,
              countLabel: l10n.faultsGroupsCount(
                widget.dataset.scenarios.length,
              ),
              summary: l10n.scenarioSummary(
                widget.dataset.scenarios.values.fold<int>(
                  0,
                  (sum, scenario) => sum + scenario.hypotheses.length,
                ),
                widget.dataset.scenarios.values.fold<int>(
                  0,
                  (sum, scenario) => sum + scenario.questions.length,
                ),
                widget.dataset.scenarios.values.fold<int>(
                  0,
                  (sum, scenario) => sum + scenario.rules.length,
                ),
              ),
              groups: [
                for (final scenario in widget.dataset.scenarios.values)
                  FaultGroup(
                    id: scenario.name,
                    icon: Text(scenario.icon),
                    title: text(scenario.name),
                    countLabel: l10n.faultsHypothesesCount(
                      scenario.hypotheses.length,
                    ),
                    rows: [
                      for (final hypothesis in scenario.hypotheses)
                        FaultRow(
                          title: text(hypothesis.name),
                          subtitle: l10n.hypothesisStart(
                            (hypothesis.prior * 100).round(),
                            text(hypothesis.next),
                          ),
                        ),
                      for (final rule in scenario.rules)
                        FaultRow(
                          title: rule.points.entries
                              .map(
                                (entry) =>
                                    '${entry.key}: ${entry.value > 0 ? '+' : ''}${entry.value}',
                              )
                              .join(', '),
                          subtitle: l10n.ruleCondition(
                            text(rule.text),
                            rule.condition,
                          ),
                        ),
                    ],
                  ),
              ],
              sectionExpanded: _aboutFaultsExpanded,
              onSectionChanged: (value) =>
                  setState(() => _aboutFaultsExpanded = value),
              expandedGroups: _aboutExpandedGroups,
              onGroupChanged: (id, expanded) => setState(() {
                if (expanded) {
                  _aboutExpandedGroups.add(id);
                } else {
                  _aboutExpandedGroups.remove(id);
                }
              }),
            ),
          ),
        ],
      ),
    );
  }

  /// Human-readable name for the glass quality tier that is actually in use.
  String _glassQualityLabel(AppLocalizations l10n, GlassQuality? quality) =>
      LiquidGlassTheme.qualityLabel(quality, l10n);

  /// Formats an ISO date for the current locale.
  ///
  /// Unparsable values (imported records) are shown as they are.
  static String _formatDate(BuildContext context, String isoDate) {
    final date = DateTime.tryParse(isoDate);
    if (date == null) return isoDate;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return intl.DateFormat.yMMMd(locale).format(date);
  }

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
    final icon = warning
        ? Icons.warning_amber_rounded
        : hero
        ? Icons.check_circle_outline
        : null;
    // One shared shell instead of the old double implementation (glass in
    // the shader modes, a Material card otherwise): [AppSection] resolves
    // the mode itself. The accent now lives in the icon only — the tinted
    // `off`-mode fill/rim of the hero/warning cards is gone with the shell.
    return _entrance(
      'result-$title',
      0,
      Padding(
        // Keeps the shared card rhythm (theme cards carry a bottom margin).
        padding: const EdgeInsets.only(bottom: AppTokens.space4),
        child: AppSection(
          id: 'result',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: AppTokens.iconLg, color: accent),
                    const SizedBox(width: AppTokens.space2),
                  ],
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space2),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _hypothesisCard(
    BuildContext context, {
    required String title,
    required RankedHypothesis hypothesis,
    required String next,
    bool warning = false,
    bool hero = false,
  }) {
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
    return _resultCard(
      context,
      title: title,
      warning: warning,
      hero: hero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${text(hypothesis.name)} · '
            '${l10n.pointsShort(_format(hypothesis.score))}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          ...hypothesis.reasons.map(
            (reason) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${reason.points > 0 ? '+' : ''}${_format(reason.points)} · ${_reasonText(l10n, text, reason)}',
                style: TextStyle(
                  color: reason.points >= 0
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(l10n.resultNext(next)),
        ],
      ),
    );
  }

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
      final textTheme = Theme.of(context).textTheme;
      final scaler = MediaQuery.textScalerOf(context);
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      // The tile holds two lines of text, so its height has to grow with the
      // accessibility text scale; a fixed 104 px clipped the label at 1.5x.
      // The linear growth alone is not enough though: at intermediate scales
      // the label wraps to two lines, so the real heights are measured the
      // same way AppAnswerChoices measures its segments.
      final labelStyle = textTheme.bodySmall!;
      final valueStyle = textTheme.titleLarge!;
      final textWidth = width - 24; // Tile padding (12 on each side).
      double measure(TextStyle style, String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout(maxWidth: textWidth);
        final height = painter.height;
        painter.dispose();
        return height;
      }

      var tallest = 0.0;
      for (final metric in metrics) {
        tallest = math.max(
          tallest,
          measure(labelStyle, metric.$1) + 4 + measure(valueStyle, metric.$2),
        );
      }
      // 104·scale keeps the designed proportions; the measured content plus
      // tile padding guarantees nothing ever clips.
      final height = math.max(104 * scale.clamp(1.0, 1.8), tallest + 24);
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: metrics
            .asMap()
            .entries
            .map(
              (entry) => SizedBox(
                width: width,
                height: height,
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
      // A quiet toned tile, not a raised card: the metrics sit inside the
      // shared section shell, so a nested card surface would read as a
      // window in a window.
      DecoratedBox(
        key: ValueKey('metric-card:$label'),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(LiquidGlassTheme.mediumRadius),
        ),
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

  Widget _notice({required Color color, required String text}) =>
      AppNotice(color: color, text: text);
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Not collapsible on purpose: the three controllers are local State and
    // would be cleared by the unloading collapse of the section shell.
    return Padding(
      // Keeps the shared card rhythm (theme cards carry a bottom margin).
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'calculator',
        title: l10n.calcTitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _numberField(
                  l10n.calcVoltage,
                  _voltage,
                  (_) => setState(() {}),
                ),
                _numberField(l10n.calcCurrentA, _amps, (value) {
                  setState(() {
                    final amps = _parseFiniteNumber(value);
                    _milliamps.text = amps == null
                        ? ''
                        : (amps * 1000).toStringAsFixed(3);
                  });
                }),
                _numberField(l10n.calcCurrentMa, _milliamps, (value) {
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
                    decoration: InputDecoration(labelText: l10n.calcPower),
                    child: Text(
                      _watts == null
                          ? '—'
                          : l10n.calcWatts(_watts!.toStringAsFixed(3)),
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
                  child: Text(l10n.calcPut),
                ),
                Text(l10n.calcHint),
              ],
            ),
          ],
        ),
      ),
    );
  }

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
  const _SelfCheckCard({
    required this.dataset,
    required this.engine,
    required this.expanded,
    required this.onToggle,
  });

  final DiagnosticDataset dataset;
  final ScoringEngine engine;

  /// Controlled expansion of the section shell: the about list is lazy, so
  /// the state lives in the app State keyed by the section id.
  final bool expanded;
  final ValueChanged<bool> onToggle;

  @override
  State<_SelfCheckCard> createState() => _SelfCheckCardState();
}

class _SelfCheckCardState extends State<_SelfCheckCard> {
  List<String>? _results;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = DatasetTextScope.of(context);
    // Collapsible; the run results are ephemeral local state and clear when
    // the collapsing shell unloads the content — the check is re-run on
    // demand, nothing typed is lost.
    return Padding(
      // Keeps the shared card rhythm (theme cards carry a bottom margin).
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'about-selfcheck',
        title: l10n.selfCheckTitle,
        collapsible: true,
        expanded: widget.expanded,
        onToggle: widget.onToggle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                    return l10n.selfCheckLine(
                      actual == example.$3 ? '✅' : '❌',
                      text(example.$1),
                      text(example.$3),
                      text(actual),
                    );
                  }).toList();
                });
              },
              child: Text(l10n.selfCheckRun),
            ),
            if (_results != null)
              ..._results!.map(
                (result) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(result),
                ),
              ),
            Text(
              l10n.scenariosLoaded(widget.dataset.scenarios.length),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Calibration numbers of one hypothesis.
class _HypothesisRow {
  const _HypothesisRow({
    required this.name,
    required this.prior,
    required this.observed,
    required this.current,
  });

  final String name;
  final int prior;
  final int observed;
  final int current;
}

/// One case where the top guess did not match the confirmed cause.
class _Miss {
  const _Miss({
    required this.date,
    required this.model,
    required this.tester,
    required this.confirmed,
  });

  final String date;
  final String model;
  final String tester;
  final String confirmed;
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

  /// Per-hypothesis calibration numbers, formatted at build time so a language
  /// switch never leaves stale text in the cache.
  final List<_HypothesisRow> hypothesisRows;

  final int evaluated;
  final int topOne;
  final int topTwo;
  final List<_Miss> misses;
}

/// Thin rounded progress line of the result block.
///
/// A 4 pt stroke with rounded caps instead of the chunky default bar: the
/// result block reads quieter and the ends never look cut off.
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({
    required this.value,
    required this.color,
    required this.trackColor,
  });

  /// Completion from 0 to 1.
  final double value;

  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, AppDimens.progressLineHeight),
    painter: _ProgressLinePainter(
      value: value.clamp(0.0, 1.0),
      color: color,
      trackColor: trackColor,
    ),
  );
}

class _ProgressLinePainter extends CustomPainter {
  const _ProgressLinePainter({
    required this.value,
    required this.color,
    required this.trackColor,
  });

  final double value;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final track = Paint()
      ..color = trackColor
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), track);
    if (value <= 0) return;
    final fill = Paint()
      ..color = color
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, midY), Offset(size.width * value, midY), fill);
  }

  @override
  bool shouldRepaint(_ProgressLinePainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor;
}

/// The sliding reveal wrapper of the floating header capsule.
///
/// Only `Transform.translate` and `Opacity` animate (canon rule 11); the
/// spring is the no-bounce indicator spring and every retarget inherits the
/// current value and velocity, so a reverse scroll mid-flight reverses the
/// slide instead of jumping (canon rule 3). Under reduce motion the value
/// snaps — the parent forces `visible` there, so the header never hides at
/// all.
///
/// When the hide spring completes, the glass capsule leaves the tree: an
/// `Opacity(0)` subtree would stay alive and — in `simplified`/`frosted` —
/// keep sampling the backdrop through a `BackdropFilter` on every frame,
/// which is dangerous on Mali. TalkBack never meets the unmounted state,
/// because `accessibleNavigation` forces the header visible; touch users
/// bring it back by tapping the top edge of the screen.
class _HeaderReveal extends StatefulWidget {
  const _HeaderReveal({
    required this.visible,
    required this.travel,
    required this.topPadding,
    required this.child,
  });

  /// Whether the header should be on screen right now: the user's intent
  /// combined with the forced-visible states of the parent.
  final bool visible;

  /// Full distance the capsule slides up when hiding: the system top inset,
  /// the top gap and the capsule height — exactly the wrapped child's
  /// height, so the hidden capsule rests fully off screen.
  final double travel;

  /// System top inset (status bar) above the capsule.
  final double topPadding;

  final Widget child;

  @override
  State<_HeaderReveal> createState() => _HeaderRevealState();
}

class _HeaderRevealState extends State<_HeaderReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController.unbounded(
    vsync: this,
    value: widget.visible ? 1 : 0,
  );

  /// Flight of the current spring, for velocity inheritance on retarget.
  SpringSimulation? _sim;

  /// Whether the glass capsule is in the tree; unloaded once the hide
  /// spring settles (see [_unloadWhenHidden]).
  bool _surfaceMounted = true;

  /// Target the controller is currently driving, so repeated syncs with an
  /// unchanged target never restart the spring.
  double? _activeTarget;

  @override
  void initState() {
    super.initState();
    if (!widget.visible) {
      _surfaceMounted = false;
      _reveal.value = 0;
    }
    _activeTarget = widget.visible ? 1.0 : 0.0;
    _reveal.addStatusListener(_onRevealStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // MediaQuery changes (keyboard insets, accessible navigation, disable
    // animations) and reduce-motion flips arrive here.
    _syncTarget();
  }

  @override
  void didUpdateWidget(_HeaderReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Synced unconditionally: the sync is state-driven (target vs the actual
    // mount/controller state), so it heals any missed transition — e.g. a
    // show that arrives after the hide spring unmounted the surface — even
    // when a same-value rebuild does not look like a visibility flip.
    _syncTarget();
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  bool _reduceMotionOf() =>
      AppAccessibility.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  /// Current velocity of the flight, so a retarget inherits it instead of
  /// dropping the speed (canon rule 3).
  double _currentVelocity() {
    final sim = _sim;
    final elapsed = _reveal.lastElapsedDuration;
    if (sim == null || elapsed == null || !_reveal.isAnimating) return 0;
    return sim.dx(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }

  void _onRevealStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _unloadWhenHidden();
    }
  }

  /// After the hide spring settles, the glass capsule leaves the tree so an
  /// invisible surface never keeps painting (and blurring) for nothing.
  void _unloadWhenHidden() {
    if (!mounted || widget.visible || _reveal.value > 0.001) return;
    if (_surfaceMounted) setState(() => _surfaceMounted = false);
  }

  /// Retargets the spring to the requested visibility from the current value
  /// and velocity; an unchanged, already-settled target is a no-op.
  void _syncTarget() {
    final target = widget.visible ? 1.0 : 0.0;
    if (target == 1.0 && !_surfaceMounted) {
      // Mount the capsule and start the spring in the same frame: the
      // controller ticks on its own, and the first painted frame shows the
      // capsule at the current (still hidden) value rising afterwards. A
      // deferred post-frame start once cost the reveal on a real device —
      // the surface stayed mounted at opacity 0 until the next full sync.
      _activeTarget = target;
      setState(() => _surfaceMounted = true);
      // TEMP diag: snap instead of spring — isolates ticker health.
      _reveal.stop();
      _reveal.value = 1.0;
      return;
    }
    if (_activeTarget == target &&
        (_reveal.isAnimating ||
            (target == 1.0 ? _reveal.value >= 1 : _reveal.value <= 0))) {
      return;
    }
    _startSpring();
  }

  void _startSpring() {
    final target = widget.visible ? 1.0 : 0.0;
    _activeTarget = target;
    if (_reduceMotionOf()) {
      // No spring: the state snaps, visibility is carried by the forced
      // visible state (canon rule 14).
      _sim = null;
      _reveal.stop();
      _reveal.value = target;
      _unloadWhenHidden();
      return;
    }
    _sim = SpringSimulation(
      AppTokens.springIndicator,
      _reveal.value,
      target,
      _currentVelocity(),
    );
    // The spring controller stops with a tolerance; pin the exact resting
    // value and settle the mount state when the run finishes. A run canceled
    // by a newer retarget never completes, so this only fires once.
    _reveal.animateWith(_sim!).whenComplete(() {
      if (!mounted) return;
      _reveal.value = target;
      _unloadWhenHidden();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _reveal,
      child: Padding(
        padding: EdgeInsets.only(top: widget.topPadding),
        child: _surfaceMounted ? widget.child : const SizedBox.shrink(),
      ),
      // Only transform + opacity animate; the blur sigma never does.
      builder: (context, child) {
        final value = _reveal.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, -(1 - value) * widget.travel),
            child: child,
          ),
        );
      },
    );
  }
}
