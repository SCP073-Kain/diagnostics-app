import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../services/device/android_connection_doctor.dart';
import '../../services/device/device_detector.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';
import '../../theme/liquid_glass_theme.dart';
import '../app_motion.dart';
import '../app_section.dart';
import '../glass_surface.dart' show GlassModeScope, GlassSurfaceButton;
import 'status_banner.dart';

/// Self-contained «Android connection diagnostics & repair» section.
///
/// Runs inside the «Устройство» screen: finds out *why* an Android phone is
/// missing or unresponsive (adb daemon down / blocked by socket env, RSA
/// authorization pending, offline transport, USB debugging off, Windows PnP
/// driver error code) and lets the user fix it without leaving the app or
/// opening a terminal.
class AndroidDoctorPanel extends StatefulWidget {
  const AndroidDoctorPanel({
    required this.detector,
    this.doctor,
    this.autoRun = true,
    super.key,
  });

  final DeviceDetector detector;
  final AndroidConnectionDoctor? doctor;

  /// When false, waits for an explicit button tap before running commands
  /// (used by tests with stubbed stats so no real PowerShell/adb is spawned).
  final bool autoRun;

  @override
  State<AndroidDoctorPanel> createState() => _AndroidDoctorPanelState();
}

class _AndroidDoctorPanelState extends State<AndroidDoctorPanel> {
  late final AndroidConnectionDoctor _doctor =
      widget.doctor ?? AndroidConnectionDoctor(detector: widget.detector);

  AndroidDoctorReport? _report;
  bool _busy = false;
  String? _actionMessage;
  bool _actionPositive = false;
  DoctorActionStatus? _lastActionStatus;
  double _progress = 0;
  final Map<int, AndroidDoctorStepEvent> _steps = {};

  @override
  void initState() {
    super.initState();
    _doctor.onProgress = _onProgressEvent;
    if (widget.autoRun) {
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    _doctor.onProgress = null;
    super.dispose();
  }

  void _onProgressEvent(AndroidDoctorStepEvent event) {
    if (!mounted) return;
    setState(() {
      final fraction = event.totalSteps > 0
          ? (event.stepIndex -
                    (event.status == AndroidDoctorStepStatus.running ? 1 : 0)) /
                event.totalSteps
          : 0.0;
      final clamped = fraction.clamp(0.0, 1.0).toDouble();
      if (clamped > _progress) _progress = clamped;
      _steps[event.stepIndex] = event;
    });
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionMessage = null;
      _lastActionStatus = null;
    });
    final report = await _doctor.inspect();
    if (!mounted) return;
    setState(() {
      _report = report;
      _busy = false;
    });
  }

  Future<void> _run(Future<AndroidDoctorActionResult> Function() body) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionMessage = null;
      _lastActionStatus = null;
      _progress = 0;
      _steps.clear();
    });
    final result = await body();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _report = result.report;
      _busy = false;
      _progress = 1;
      _lastActionStatus = result.status;
      switch (result.status) {
        case DoctorActionStatus.success:
          _actionPositive = true;
          _actionMessage = result.report.healthy
              ? l10n.androidDoctorFixedSuccess
              : l10n.androidDoctorActionOk;
        case DoctorActionStatus.failed:
          _actionPositive = false;
          final detail = result.detail.trim();
          _actionMessage = detail.isEmpty
              ? l10n.androidDoctorActionFailed
              : '${l10n.androidDoctorActionFailed}\n$detail';
        case DoctorActionStatus.needsAdmin:
          _actionPositive = false;
          _actionMessage = l10n.androidDoctorNeedsAdmin;
      }
    });
  }

  Future<void> _openDeviceManager() async {
    final ok = await _doctor.openDeviceManager();
    if (!mounted || ok) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _actionPositive = false;
      _lastActionStatus = DoctorActionStatus.failed;
      _actionMessage = l10n.androidDoctorActionFailed;
    });
  }

  Future<void> _copyReport(AppLocalizations l10n) async {
    final report = _report;
    if (report == null || _busy) return;
    await Clipboard.setData(
      ClipboardData(text: buildAndroidDoctorReportText(report)),
    );
    if (!mounted) return;
    setState(() {
      _actionPositive = true;
      _actionMessage = l10n.androidDoctorCopied;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final mode = GlassModeScope.of(context);
    final report = _report;

    final DeviceStatus bannerStatus;
    if (_busy && report == null) {
      bannerStatus = DeviceStatus(
        kind: DeviceStatusKind.probeMissing,
        message: l10n.androidDoctorRunning,
      );
    } else if (report == null) {
      bannerStatus = DeviceStatus(
        kind: DeviceStatusKind.probeMissing,
        message: l10n.androidDoctorRunning,
      );
    } else if (report.healthy) {
      bannerStatus = DeviceStatus(
        kind: DeviceStatusKind.ready,
        message: l10n.androidFindingHealthyTitle,
      );
    } else {
      final primary = report.findings.isEmpty ? null : report.findings.first;
      bannerStatus = DeviceStatus(
        kind: DeviceStatusKind.error,
        message: primary == null
            ? l10n.androidDoctorServerDown
            : _findingTitle(l10n, primary.kind),
      );
    }

    final manualNeeded =
        report != null &&
        report.findings.any(
          (f) =>
              f.kind == AndroidFindingKind.unauthorized ||
              f.kind == AndroidFindingKind.debuggingDisabled ||
              f.kind == AndroidFindingKind.noPhoneOnUsb ||
              f.kind == AndroidFindingKind.offline ||
              f.kind == AndroidFindingKind.usbAdbInterfaceSilent,
        );
    final driverHelpNeeded =
        report != null &&
        report.findings.any(
          (f) =>
              f.kind == AndroidFindingKind.usbDriverProblem ||
              f.kind == AndroidFindingKind.debuggingDisabled,
        );
    final showUsbRestart =
        report?.findings.any(
          (f) =>
              (f.kind == AndroidFindingKind.usbDriverProblem ||
                  f.kind == AndroidFindingKind.debuggingDisabled ||
                  f.kind == AndroidFindingKind.usbAdbInterfaceSilent) &&
              f.instanceId != null &&
              f.instanceId!.isNotEmpty,
        ) ??
        false;
    final showReconnect =
        report == null || !report.healthy || report.adbCount == 0;

    Widget actionButton(String label, VoidCallback? onTap) =>
        GlassSurfaceButton(
          mode: mode,
          quality: LiquidGlassTheme.scrollingContentQuality,
          height: AppDimens.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
          semanticLabel: label,
          onPressed: _busy ? null : onTap,
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        );

    return AppSection(
      id: 'android-connection-doctor',
      title: l10n.androidDoctorTitle,
      collapsible: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatusBanner(status: bannerStatus),
          const SizedBox(height: AppTokens.space3),
          if (_busy || _steps.isNotEmpty) ...[
            _progressBlock(l10n, theme, tokens),
            const SizedBox(height: AppTokens.space3),
          ],
          if (report != null) ...[
            _fact(
              theme,
              tokens,
              l10n.androidDoctorLabelAdb,
              report.adbFound
                  ? '${report.adbVersion ?? 'adb'} · ${report.adbSource ?? ''}'
                  : l10n.deviceReasonAdbNotFound,
            ),
            AppSection.rowDivider,
            _fact(
              theme,
              tokens,
              l10n.androidDoctorLabelServer,
              report.serverOk
                  ? l10n.androidDoctorServerOk
                  : l10n.androidDoctorServerDown,
            ),
            if (Platform.isWindows) ...[
              AppSection.rowDivider,
              _fact(
                theme,
                tokens,
                l10n.androidDoctorLabelUsb,
                report.usbEnumerationOk
                    ? l10n.androidDoctorUsbOk
                    : l10n.androidDoctorUsbFailed,
              ),
            ],
            AppSection.rowDivider,
            _fact(
              theme,
              tokens,
              l10n.androidDoctorLabelDevices,
              '${report.adbCount} · OK: ${report.readyCount}',
            ),
            const SizedBox(height: AppTokens.space3),
            for (var i = 0; i < report.findings.length; i++) ...[
              if (i > 0) AppSection.rowDivider,
              _findingBlock(l10n, theme, tokens, report.findings[i]),
            ],
          ],
          if (_actionMessage != null) ...[
            const SizedBox(height: AppTokens.space3),
            Text(
              _actionMessage!,
              key: const ValueKey('android-doctor-action-result'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: _lastActionStatus == DoctorActionStatus.needsAdmin
                    ? LiquidGlassTheme.warning(theme.brightness)
                    : _actionPositive
                    ? LiquidGlassTheme.success(theme.brightness)
                    : theme.colorScheme.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: AppTokens.space3),
          Wrap(
            spacing: AppTokens.space2,
            runSpacing: AppTokens.space2,
            children: [
              if (report == null || !report.healthy)
                actionButton(
                  l10n.androidDoctorAutoFix,
                  () => _run(_doctor.autoFix),
                ),
              actionButton(
                l10n.androidDoctorRepairServer,
                () => _run(_doctor.repairServer),
              ),
              if (showReconnect)
                actionButton(
                  l10n.androidDoctorReconnect,
                  () => _run(_doctor.reconnectDevices),
                ),
              if (Platform.isWindows && showUsbRestart) ...[
                actionButton(
                  l10n.androidDoctorRestartUsb,
                  () => _run(() => _restartFirstUsb(elevated: false)),
                ),
                actionButton(
                  l10n.androidDoctorRestartUsbAdmin,
                  () => _run(() => _restartFirstUsb(elevated: true)),
                ),
              ],
              if (Platform.isWindows)
                actionButton(
                  l10n.androidDoctorDeviceManager,
                  () => unawaited(_openDeviceManager()),
                ),
              actionButton(
                l10n.androidDoctorRefresh,
                () => unawaited(_refresh()),
              ),
              if (report != null)
                actionButton(
                  l10n.androidDoctorCopyReport,
                  () => unawaited(_copyReport(l10n)),
                ),
            ],
          ),
          if (report != null && (manualNeeded || !report.healthy)) ...[
            const SizedBox(height: AppTokens.space3),
            AppExpandablePanel(
              title: Text(l10n.androidDoctorManualTitle),
              initiallyExpanded: manualNeeded,
              child: Text(
                l10n.androidDoctorManualSteps,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
          if (driverHelpNeeded) ...[
            const SizedBox(height: AppTokens.space2),
            AppExpandablePanel(
              title: Text(l10n.androidFindingUsbDriverProblemTitle),
              initiallyExpanded: report.findings.any(
                (f) => f.kind == AndroidFindingKind.usbDriverProblem,
              ),
              child: Text(
                l10n.androidDoctorDriverSteps,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<AndroidDoctorActionResult> _restartFirstUsb({
    required bool elevated,
  }) async {
    final report = _report ?? await _doctor.inspect();
    for (final finding in report.findings) {
      if (finding.instanceId != null && finding.instanceId!.isNotEmpty) {
        return _doctor.restartUsbInterface(
          finding.instanceId!,
          elevated: elevated,
        );
      }
    }
    return _doctor.repairServer();
  }

  Widget _progressBlock(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
  ) {
    final keys = _steps.keys.toList()..sort();
    String currentLabel;
    if (_busy && keys.isNotEmpty) {
      currentLabel = _stepLabel(l10n, _steps[keys.last]!.stepId);
    } else if (_busy) {
      currentLabel = l10n.androidDoctorRunning;
    } else {
      currentLabel = l10n.androidDoctorProgressDone;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                currentLabel,
                key: const ValueKey('android-doctor-current-step'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              '${(_progress * 100).round()}%',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space2),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
          child: LinearProgressIndicator(
            key: const ValueKey('android-doctor-progress-bar'),
            value: _progress.clamp(0.05, 1.0),
            minHeight: 6,
            backgroundColor: tokens.ringTrack,
            color: theme.colorScheme.primary,
          ),
        ),
        if (keys.isNotEmpty) ...[
          const SizedBox(height: AppTokens.space2),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final k in keys) ...[
                    if (_steps[k]!.status != AndroidDoctorStepStatus.running ||
                        _busy)
                      _stepRow(
                        l10n,
                        theme,
                        tokens,
                        _steps[k]!,
                        showIndex: _steps[k]!.stepIndex > 0,
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _stepRow(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
    AndroidDoctorStepEvent e, {
    required bool showIndex,
  }) {
    final (IconData icon, Color color) = switch (e.status) {
      AndroidDoctorStepStatus.done => (
        Icons.check_circle_outline,
        LiquidGlassTheme.success(theme.brightness),
      ),
      AndroidDoctorStepStatus.failed => (
        Icons.error_outline,
        theme.colorScheme.error,
      ),
      AndroidDoctorStepStatus.running => (
        Icons.pending_outlined,
        theme.colorScheme.primary,
      ),
    };
    final text = StringBuffer()
      ..write(showIndex ? '${e.stepIndex}. ' : '')
      ..write(_stepLabel(l10n, e.stepId))
      ..write(' — ')
      ..write(switch (e.status) {
        AndroidDoctorStepStatus.done => l10n.doctorStepStateDone,
        AndroidDoctorStepStatus.failed => l10n.doctorStepStateFailed,
        AndroidDoctorStepStatus.running => l10n.doctorStepStateRunning,
      });
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Text(
              text.toString(),
              style: theme.textTheme.bodySmall?.copyWith(
                color: e.status == AndroidDoctorStepStatus.running
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _stepLabel(AppLocalizations l10n, String stepId) =>
      switch (stepId) {
        'diagnose' => l10n.doctorStepDiagnose,
        'killServer' => l10n.doctorStepKillServer,
        'startServer' => l10n.doctorStepStartServer,
        'waitDevices' => l10n.doctorStepWaitDevices,
        'reconnectTrack' => l10n.doctorStepReconnectTrack,
        'sendReconnect' => l10n.doctorStepSendReconnect,
        'restartUsb' => l10n.doctorStepRestartUsb,
        'waitUsb' => l10n.doctorStepWaitUsb,
        'verify' => l10n.doctorStepVerify,
        _ => stepId,
      };

  Widget _fact(
    ThemeData theme,
    AppThemeColors tokens,
    String label,
    String value,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.secondaryText,
            ),
          ),
        ),
        const SizedBox(width: AppTokens.space3),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );

  Widget _findingBlock(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
    AndroidFinding finding,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppTokens.space2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          finding.problemCode != null && finding.problemCode != 0
              ? '${_findingTitle(l10n, finding.kind)} — ${l10n.androidDoctorProblemCodePrefix}: ${finding.problemCode}'
              : _findingTitle(l10n, finding.kind),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppTokens.space1),
        Text(
          _findingBody(l10n, finding.kind),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        if (finding.detail.isNotEmpty &&
            finding.kind != AndroidFindingKind.unauthorized &&
            finding.kind != AndroidFindingKind.offline &&
            finding.kind != AndroidFindingKind.healthy) ...[
          const SizedBox(height: AppTokens.space1),
          Text(
            finding.detail,
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.secondaryText,
            ),
          ),
        ],
      ],
    ),
  );

  static String _findingTitle(AppLocalizations l10n, AndroidFindingKind kind) =>
      switch (kind) {
        AndroidFindingKind.adbMissing => l10n.androidFindingAdbMissingTitle,
        AndroidFindingKind.serverRemoteHostBlocked =>
          l10n.androidFindingServerRemoteHostBlockedTitle,
        AndroidFindingKind.serverNotRunning =>
          l10n.androidFindingServerNotRunningTitle,
        AndroidFindingKind.serverVersionMismatch =>
          l10n.androidFindingServerVersionMismatchTitle,
        AndroidFindingKind.usbEnumerationFailed =>
          l10n.androidFindingUsbEnumerationFailedTitle,
        AndroidFindingKind.usbDriverProblem =>
          l10n.androidFindingUsbDriverProblemTitle,
        AndroidFindingKind.unauthorized => l10n.androidFindingUnauthorizedTitle,
        AndroidFindingKind.offline => l10n.androidFindingOfflineTitle,
        AndroidFindingKind.debuggingDisabled =>
          l10n.androidFindingDebuggingDisabledTitle,
        AndroidFindingKind.usbAdbInterfaceSilent =>
          l10n.androidFindingUsbAdbSilentTitle,
        AndroidFindingKind.noPhoneOnUsb => l10n.androidFindingNoPhoneOnUsbTitle,
        AndroidFindingKind.healthy => l10n.androidFindingHealthyTitle,
      };

  static String _findingBody(AppLocalizations l10n, AndroidFindingKind kind) =>
      switch (kind) {
        AndroidFindingKind.adbMissing => l10n.androidFindingAdbMissingBody,
        AndroidFindingKind.serverRemoteHostBlocked =>
          l10n.androidFindingServerRemoteHostBlockedBody,
        AndroidFindingKind.serverNotRunning =>
          l10n.androidFindingServerNotRunningBody,
        AndroidFindingKind.serverVersionMismatch =>
          l10n.androidFindingServerVersionMismatchBody,
        AndroidFindingKind.usbEnumerationFailed =>
          l10n.androidFindingUsbEnumerationFailedBody,
        AndroidFindingKind.usbDriverProblem =>
          l10n.androidFindingUsbDriverProblemBody,
        AndroidFindingKind.unauthorized => l10n.androidFindingUnauthorizedBody,
        AndroidFindingKind.offline => l10n.androidFindingOfflineBody,
        AndroidFindingKind.debuggingDisabled =>
          l10n.androidFindingDebuggingDisabledBody,
        AndroidFindingKind.usbAdbInterfaceSilent =>
          l10n.androidFindingUsbAdbSilentBody,
        AndroidFindingKind.noPhoneOnUsb => l10n.androidFindingNoPhoneOnUsbBody,
        AndroidFindingKind.healthy => l10n.androidFindingHealthyBody,
      };
}
