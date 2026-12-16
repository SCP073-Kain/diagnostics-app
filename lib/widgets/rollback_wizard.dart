import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, Uint8List;
import 'package:flutter/services.dart' show PlatformException;
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/updater/android_update_installer.dart';
import '../services/updater/github_releases_client.dart';
import '../services/updater/update_controller.dart';
import '../services/updater/update_service.dart';
import '../theme/design_tokens.dart';
import '../ui/scroll_affordance.dart';
import 'overlays/overlay_library.dart';
import 'update_ui.dart' show updateErrorLabel;

/// Step-by-step rollback to an older build.
///
/// Android refuses a lower versionCode over the installed app, so going back
/// without a newer rollback release means: take a data backup, download the
/// chosen APK (checksum-verified, saved into Downloads so it survives the
/// uninstall), let the user confirm the system uninstall, then install and
/// import. Every destructive step needs an explicit confirmation and nothing
/// is deleted by the app itself.
///
/// macOS replaces the bundle from a DMG; the wizard backs the data up first
/// and then opens the verified image.
Future<bool?> showRollbackWizard(
  BuildContext context, {
  required UpdateController controller,
  required UpdateChannel target,
  required Future<Map<String, Object?>?> Function() collectBackup,
}) {
  return showAppModal<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _RollbackWizard(
      controller: controller,
      target: target,
      collectBackup: collectBackup,
    ),
  );
}

enum _Step { explain, chooseBuild, backup, download, finish }

class _RollbackWizard extends StatefulWidget {
  const _RollbackWizard({
    required this.controller,
    required this.target,
    required this.collectBackup,
  });

  final UpdateController controller;
  final UpdateChannel target;
  final Future<Map<String, Object?>?> Function() collectBackup;

  @override
  State<_RollbackWizard> createState() => _RollbackWizardState();
}

class _RollbackWizardState extends State<_RollbackWizard> {
  _Step _step = _Step.explain;
  List<GithubRelease>? _releases;
  GithubRelease? _selected;
  DownloadProgress? _progress;
  bool _backupDone = false;
  String? _backupPath;
  bool _working = false;
  UpdateException? _error;

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _loadReleases();
  }

  Future<void> _loadReleases() async {
    setState(() => _working = true);
    final releases = await widget.controller.availableReleases();
    if (!mounted) return;
    setState(() {
      _releases = releases;
      _working = false;
      // Preselect the newest build; nothing is downloaded until the user
      // confirms on the next step.
      _selected = releases.isEmpty ? null : releases.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(AppTokens.space5),
      child: OverlaySurface(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OverlayHeader(title: l10n.rollbackWizardTitle),
            const SizedBox(height: AppTokens.space3),
            Flexible(
              // Canon rule 10: step changes crossfade instead of popping;
              // reduce-motion collapses the fade.
              child: ScrollAffordance(
                hintKey: null,
                child: SingleChildScrollView(
                  primary: true,
                  child: AnimatedSwitcher(
                    duration: AppTokens.duration(context, AppTokens.motionFast),
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: _body(context, l10n),
                    ),
                  ),
                ),
              ),
            ),
            OverlayActions(actions: _actions(context, l10n)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    if (_error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            updateErrorLabel(l10n, _error!.kind),
            style: TextStyle(color: theme.colorScheme.error),
          ),
          if (_error!.message.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _error!.message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    }
    return switch (_step) {
      _Step.explain => Text(
        _isAndroid
            ? l10n.rollbackWizardIntroAndroid
            : l10n.rollbackWizardIntroMac,
      ),
      _Step.chooseBuild => _buildPicker(l10n),
      _Step.backup => _backupBody(l10n),
      _Step.download => _downloadBody(theme, l10n),
      _Step.finish => _finishBody(l10n),
    };
  }

  Widget _buildPicker(AppLocalizations l10n) {
    final releases = _releases;
    if (releases == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return RadioGroup<GithubRelease>(
      groupValue: _selected,
      onChanged: (GithubRelease? value) {
        if (!_working && value != null) setState(() => _selected = value);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.rollbackWizardChooseBuild),
          const SizedBox(height: AppTokens.space2),
          for (final release in releases)
            RadioListTile<GithubRelease>(
              value: release,
              title: Text('${release.version}'),
              subtitle: Text(_buildSubtitle(l10n, release)),
            ),
        ],
      ),
    );
  }

  String _buildSubtitle(AppLocalizations l10n, GithubRelease release) {
    return release.isPrerelease
        ? l10n.updatesChannelBeta
        : l10n.updatesChannelStable;
  }

  Widget _backupBody(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(l10n.rollbackWizardBackupBody),
      const SizedBox(height: AppTokens.space3),
      FilledButton.tonal(
        onPressed: _working ? null : _takeBackup,
        child: Text(l10n.rollbackWizardBackupAction),
      ),
      if (_backupDone) ...[
        const SizedBox(height: AppTokens.space2),
        Text(l10n.rollbackWizardBackupDone(_backupPath ?? '')),
      ],
    ],
  );

  Widget _downloadBody(ThemeData theme, AppLocalizations l10n) {
    final release = _selected;
    if (release == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.rollbackWizardDownloading('${release.version}')),
        const SizedBox(height: AppTokens.space2),
        LinearProgressIndicator(
          value: _progress?.fraction,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
        const SizedBox(height: AppTokens.space2),
        Text(
          _progress == null
              ? l10n.updatesPreparing
              : l10n.updatesProgress(
                  (_progress!.received / (1024 * 1024)).toStringAsFixed(1),
                  _progress!.total == null
                      ? '?'
                      : (_progress!.total! / (1024 * 1024)).toStringAsFixed(1),
                ),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _finishBody(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (_isAndroid) ...[
        Text(l10n.rollbackWizardSavedDownloads),
        const SizedBox(height: AppTokens.space3),
        Text(l10n.rollbackWizardUninstallBody),
        const SizedBox(height: AppTokens.space3),
        FilledButton.tonal(
          onPressed: _requestUninstall,
          child: Text(l10n.rollbackWizardUninstallAction),
        ),
      ] else
        Text(l10n.rollbackWizardDmgBody),
    ],
  );

  List<Widget> _actions(BuildContext context, AppLocalizations l10n) {
    final close = TextButton(
      onPressed: _working ? null : () => Navigator.of(context).pop(false),
      child: Text(
        _step == _Step.finish ? l10n.rollbackWizardDone : l10n.actionCancel,
      ),
    );
    return switch (_step) {
      _Step.explain => [
        close,
        FilledButton(
          onPressed: _working
              ? null
              : () => setState(() => _step = _Step.chooseBuild),
          child: Text(l10n.rollbackWizardStart),
        ),
      ],
      _Step.chooseBuild => [
        close,
        FilledButton(
          onPressed: _selected == null || _working
              ? null
              : () {
                  setState(() => _step = _Step.download);
                  _startDownload();
                },
          child: Text(l10n.actionNext),
        ),
      ],
      _Step.backup => [
        close,
        FilledButton(
          onPressed: _backupDone && !_working
              ? () => setState(() => _step = _Step.download)
              : null,
          child: Text(l10n.actionNext),
        ),
      ],
      _Step.download => [close],
      _Step.finish => [close],
    };
  }

  Future<void> _takeBackup() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _working = true);
    try {
      final payload = await widget.collectBackup();
      if (payload == null) {
        setState(() {
          _working = false;
          _error = UpdateException(
            UpdateErrorKind.unknown,
            'Backup payload is unavailable',
          );
        });
        return;
      }
      final fileName =
          'diagnostics-backup-'
          '${widget.controller.currentVersion}.json';
      final path = await FilePicker.saveFile(
        dialogTitle: l10n.rollbackWizardBackupAction,
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
        mimeType: 'application/json',
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _backupDone = path != null;
        _backupPath = path?.toString();
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = UpdateException(
          UpdateErrorKind.unknown,
          'Could not save the backup',
        );
      });
    }
  }

  Future<void> _startDownload() async {
    final release = _selected;
    if (release == null) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final file = await widget.controller.fetchVerifiedArtifact(
        release,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      if (!mounted) return;
      if (_isAndroid) {
        await _copyToDownloads(file);
        if (!mounted) return;
        setState(() {
          _working = false;
          _step = _Step.finish;
        });
      } else {
        await widget.controller.handArtifactToInstaller(file, release);
        if (!mounted) return;
        setState(() {
          _working = false;
          _step = _Step.finish;
        });
      }
    } on UpdateException catch (exception) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = exception;
      });
    }
  }

  Future<String?> _copyToDownloads(File file) async {
    final installer = widget.controller.service.installer;
    if (installer is! AndroidUpdateInstaller) return null;
    return installer.copyToDownloads(
      path: file.path,
      displayName: file.uri.pathSegments.last,
      mimeType: 'application/vnd.android.package-archive',
    );
  }

  Future<void> _requestUninstall() async {
    final installer = widget.controller.service.installer;
    if (installer is! AndroidUpdateInstaller) return;
    // The system dialog is the only place where the deletion happens; the
    // wizard just hands over after the user has the backup and the APK.
    await installer.requestUninstall();
  }
}
