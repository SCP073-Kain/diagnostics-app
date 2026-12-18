import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/device.dart';
import '../services/device/restore/restore_controller.dart';
import '../services/device/restore/restore_models.dart';
import '../theme/app_dimens.dart';
import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_controls.dart';
import 'app_notice.dart';
import 'app_section.dart';
import 'glass_surface.dart' show GlassModeScope;

/// «Прошивка» for an iPhone in Recovery/DFU: signed version query, source
/// and mode selection (erase needs an explicit confirmation), stage
/// progress with an expandable log, cancel on safe stages only and a
/// pop warning during critical stages (navigation spec, part 4).
class RestorePane extends StatefulWidget {
  const RestorePane({required this.device, super.key});

  final DeviceIdentity device;

  @override
  State<RestorePane> createState() => _RestorePaneState();
}

class _RestorePaneState extends State<RestorePane> {
  late final RestoreController _controller = RestoreController(
    // Recovery/DFU devices have no usbmuxd UDID; without -u idevicerestore
    // targets the single attached device (spec assumption: one iPhone).
    udid: widget.device.mode == DeviceMode.normal ? widget.device.id : null,
  );
  RestoreMode _mode = RestoreMode.update;
  String? _localPath;
  bool _logExpanded = false;

  @override
  void initState() {
    super.initState();
    if (widget.device.mode != DeviceMode.normal) {
      unawaited(_controller.loadLatest());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirmEraseThenStart() async {
    final l10n = AppLocalizations.of(context);
    final source = _resolveSource();
    if (source == null) return;
    if (_mode == RestoreMode.erase) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.restoreEraseConfirmTitle),
          content: Text(l10n.restoreEraseConfirmBody(_deviceLabel(l10n))),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.restoreEraseConfirmAction),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _controller.start(mode: _mode, source: source);
  }

  String? _resolveSource() {
    if (_localPath != null) return _localPath;
    final latest = _controller.latest;
    // idevicerestore resolves and downloads the signed IPSW itself when
    // given a version-less source (`--latest` mode): pass a marker source.
    return latest == null ? null : 'latest';
  }

  Future<void> _pickFile() async {
    final file = await FilePicker.pickFile();
    final path = file?.path;
    if (path != null) setState(() => _localPath = path);
  }

  Future<void> _confirmExit() async {
    final l10n = AppLocalizations.of(context);
    final stay = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(l10n.restoreCriticalTitle),
        content: Text(l10n.restoreCriticalBody),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.restoreCriticalStay),
          ),
        ],
      ),
    );
    if (stay != true) return;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: !_controller.critical,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => _body(context, l10n),
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final phase = _controller.phase;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller.critical)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.space3),
            child: AppNotice(
              color: LiquidGlassTheme.warning(theme.brightness),
              text: l10n.restoreCriticalBanner,
            ),
          ),
        switch (phase) {
          RestorePhase.idle ||
          RestorePhase.checkingVersion ||
          RestorePhase.awaitingConfirm => _configurator(theme, l10n, phase),
          RestorePhase.done => _result(theme, l10n),
          RestorePhase.cancelled => _result(theme, l10n),
          RestorePhase.failed => _result(theme, l10n),
          _ => _progress(theme, l10n),
        },
      ],
    );
  }

  Widget _configurator(
    ThemeData theme,
    AppLocalizations l10n,
    RestorePhase phase,
  ) {
    final latest = _controller.latest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phase == RestorePhase.checkingVersion)
          Row(
            children: [
              const SizedBox(
                width: AppDimens.controlHeight,
                height: AppDimens.controlHeight,
                child: Center(child: CircularProgressIndicator()),
              ),
              const SizedBox(width: AppTokens.space3),
              Expanded(child: Text(l10n.restoreChecking)),
            ],
          )
        else
          Row(
            children: [
              Expanded(child: Text(l10n.restoreLatestLabel)),
              Text(
                latest?.toString() ?? l10n.deviceUnavailable,
                style: theme.textTheme.titleMedium,
              ),
            ],
          ),
        AppSection.rowDivider,
        Text(l10n.restoreSourceTitle),
        const SizedBox(height: AppTokens.space2),
        _sourceRow(l10n),
        AppSection.rowDivider,
        Text(l10n.restoreModeTitle),
        const SizedBox(height: AppTokens.space2),
        AppSegmentedControl(
          options: [l10n.restoreModeUpdate, l10n.restoreModeErase],
          selectedIndex: _mode == RestoreMode.update ? 0 : 1,
          onSelected: (index) => setState(
            () => _mode = index == 0 ? RestoreMode.update : RestoreMode.erase,
          ),
          mode: GlassModeScope.of(context),
          quality: LiquidGlassTheme.maxQuality(
            GlassModeScope.of(context),
            defaultTargetPlatform,
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        Text(
          _mode == RestoreMode.erase
              ? l10n.restoreModeEraseWarning
              : l10n.restoreModeUpdateNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        FilledButton(
          onPressed: phase == RestorePhase.awaitingConfirm
              ? _confirmEraseThenStart
              : null,
          child: Text(l10n.restoreActionStart),
        ),
        const SizedBox(height: AppTokens.space2),
        Text(
          l10n.restoreLegalNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _sourceRow(AppLocalizations l10n) {
    return Wrap(
      spacing: AppTokens.space2,
      runSpacing: AppTokens.space2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ChoiceChip(
          label: Text(l10n.restoreSourceDownload),
          selected: _localPath == null,
          onSelected: (_) => setState(() => _localPath = null),
        ),
        ChoiceChip(
          label: Text(l10n.restoreSourceLocal),
          selected: _localPath != null,
          onSelected: (_) => _pickFile(),
        ),
        if (_localPath != null)
          Flexible(
            child: Text(
              _localPath!,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _progress(ThemeData theme, AppLocalizations l10n) {
    final phase = _controller.phase;
    final percent = _controller.percent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_stageLabel(l10n, phase), style: theme.textTheme.titleMedium),
        const SizedBox(height: AppTokens.space2),
        LinearProgressIndicator(value: percent == null ? null : percent / 100),
        const SizedBox(height: AppTokens.space1),
        Text(
          percent == null ? '' : '$percent%',
          textAlign: TextAlign.end,
          style: theme.textTheme.bodySmall,
        ),
        AppSection.rowDivider,
        TextButton(
          onPressed: () => setState(() => _logExpanded = !_logExpanded),
          child: Text(l10n.restoreLog),
        ),
        if (_logExpanded)
          Container(
            constraints: const BoxConstraints(maxHeight: 160),
            padding: const EdgeInsets.all(AppTokens.space2),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(
                LiquidGlassTheme.mediumRadius,
              ),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                _controller.log.join('\n'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        const SizedBox(height: AppTokens.space3),
        FilledButton.tonal(
          onPressed: _controller.canCancel ? () => _controller.cancel() : null,
          child: Text(
            _controller.canCancel
                ? l10n.restoreActionCancel
                : l10n.restoreCancelDisabled,
          ),
        ),
      ],
    );
  }

  Widget _result(ThemeData theme, AppLocalizations l10n) {
    final phase = _controller.phase;
    if (phase == RestorePhase.done) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppNotice(
            color: LiquidGlassTheme.success(theme.brightness),
            text: l10n.restoreDoneTitle,
          ),
          const SizedBox(height: AppTokens.space2),
          Text(l10n.restoreDoneBody),
          const SizedBox(height: AppTokens.space3),
          FilledButton(
            onPressed: () {
              _controller.reset();
              unawaited(_controller.loadLatest());
            },
            child: Text(l10n.restoreRetry),
          ),
        ],
      );
    }
    final failure = _controller.failure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppNotice(
          color: LiquidGlassTheme.warning(theme.brightness),
          text: switch (phase) {
            RestorePhase.cancelled => l10n.restoreCancelled,
            _ => _errorText(l10n, failure),
          },
        ),
        const SizedBox(height: AppTokens.space3),
        FilledButton(
          onPressed: () {
            _controller.reset();
            unawaited(_controller.loadLatest());
          },
          child: Text(l10n.restoreRetry),
        ),
      ],
    );
  }

  String _errorText(AppLocalizations l10n, RestoreFailure? failure) =>
      switch (failure?.kind) {
        RestoreErrorKind.signingRefused => l10n.restoreErrorSigningRefused,
        RestoreErrorKind.usbLost => l10n.restoreErrorUsbLost,
        RestoreErrorKind.networkError => l10n.restoreErrorNetwork,
        RestoreErrorKind.deviceNotFound => l10n.restoreErrorDeviceNotFound,
        _ => l10n.restoreErrorGeneric,
      };

  String _stageLabel(AppLocalizations l10n, RestorePhase phase) =>
      switch (phase) {
        RestorePhase.preparing => l10n.restoreStagePreparing,
        RestorePhase.downloading => l10n.restoreStageDownloading,
        RestorePhase.verifying => l10n.restoreStageVerifying,
        RestorePhase.enteringRecovery => l10n.restoreStageEnteringRecovery,
        RestorePhase.extracting => l10n.restoreStageExtracting,
        RestorePhase.restoring => l10n.restoreStageRestoring,
        RestorePhase.updatingBaseband => l10n.restoreStageUpdatingBaseband,
        RestorePhase.finishing => l10n.restoreStageFinishing,
        _ => l10n.restoreStagePreparing,
      };

  String _deviceLabel(AppLocalizations l10n) => _controller.latest == null
      ? l10n.devicePlatformIos
      : widget.device.model ?? l10n.devicePlatformIos;
}
