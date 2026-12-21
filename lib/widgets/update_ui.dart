import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../core/feature_flags.dart';
import '../l10n/app_localizations.dart';
import '../services/updater/channel_switch.dart';
import '../services/updater/update_controller.dart';
import '../services/updater/update_service.dart';
import '../theme/design_tokens.dart';
import '../ui/scroll_affordance.dart';
import 'overlays/overlay_library.dart';
import 'rollback_wizard.dart';

/// Update prompt: version, notes, and the three user decisions.
/// Desktop platforms whose installer hands the update to the user or to a
/// new process: the dialog then shows a closing explanation instead of the
/// «installing» phase.
bool get _handOffShown =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.linux;

class UpdateDialog extends StatelessWidget {
  const UpdateDialog({required this.controller, super.key});

  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final info = controller.info;
        final phase = controller.phase;
        final progress = controller.progress;
        final error = controller.error;
        final version = info?.version.toString() ?? '';
        final scheme = Theme.of(context).colorScheme;

        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(AppTokens.space5),
          child: OverlaySurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OverlayHeader(title: l10n.updatesAvailable(version)),
                const SizedBox(height: AppTokens.space3),
                Flexible(
                  child: ScrollAffordance(
                    hintKey: null,
                    child: SingleChildScrollView(
                      primary: true,
                      // Canon rule 10: phase changes crossfade instead of
                      // popping the content; reduce-motion collapses the fade.
                      child: AnimatedSwitcher(
                        duration: AppTokens.duration(
                          context,
                          AppTokens.motionFast,
                        ),
                        child: Column(
                          key: ValueKey(
                            '${phase.name}-${error?.kind.name ?? 'ok'}-'
                            '${controller.installHandedOff}',
                          ),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (phase == UpdatePhase.downloading) ...[
                              LinearProgressIndicator(
                                value: progress?.fraction,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(3),
                                color: scheme.primary,
                                backgroundColor: scheme.primary.withValues(
                                  alpha: 0.16,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(_progressLabel(l10n, progress)),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: controller.cancelDownload,
                                  child: Text(l10n.actionCancel),
                                ),
                              ),
                            ] else if (phase == UpdatePhase.verifying)
                              Text(l10n.updatesVerifying)
                            else if (controller.installHandedOff &&
                                _handOffShown)
                              Text(_handOffText(l10n))
                            else if (phase == UpdatePhase.installing)
                              Text(l10n.updatesInstalling)
                            else if (error != null) ...[
                              Text(
                                updateErrorLabel(l10n, error.kind),
                                style: TextStyle(color: scheme.error),
                              ),
                              if (error.message.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  error.message,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ] else ...[
                              if (info != null && info.notes.isNotEmpty)
                                Text(_plainNotes(info.notes)),
                              if (info != null) ...[
                                const SizedBox(height: AppTokens.space2),
                                Text(
                                  _metaLine(context, l10n, info),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              const SizedBox(height: AppTokens.space3),
                              Text(
                                l10n.updatesCurrentVersionLine(
                                  '${controller.currentVersion}',
                                ),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                OverlayActions(actions: _actions(context, phase)),
              ],
            ),
          ),
        );
      },
    );
  }

  /// What the dialog explains once the platform installer took over.
  String _handOffText(AppLocalizations l10n) {
    if (defaultTargetPlatform != TargetPlatform.linux) {
      return l10n.updatesInstallFromDmg;
    }
    return controller.installHandedOffAppImage
        ? l10n.updatesRestartAfterUpdate
        : l10n.updatesDebHandedOff;
  }

  List<Widget> _actions(BuildContext context, UpdatePhase phase) {
    final l10n = AppLocalizations.of(context);
    // The hand-off state comes first: `install()` leaves the phase at
    // `installing`, and the early return below used to leave the dialog
    // without a single button after the DMG was opened.
    if (controller.installHandedOff && _handOffShown) {
      return [
        if (defaultTargetPlatform == TargetPlatform.macOS)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onPressed: () async {
              try {
                await Process.run('/usr/bin/open', ['/Applications']);
              } on Object {
                // The folder always exists on macOS; nothing to explain.
              }
              if (context.mounted) Navigator.of(context).pop();
            },
            child: Text(l10n.updatesOpenApplications),
          ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionClose),
        ),
      ];
    }
    if (phase == UpdatePhase.downloading ||
        phase == UpdatePhase.verifying ||
        phase == UpdatePhase.installing) {
      return const <Widget>[];
    }
    final scheme = Theme.of(context).colorScheme;
    final secondary = TextButton.styleFrom(
      foregroundColor: scheme.onSurfaceVariant,
    );
    if (controller.error?.kind == UpdateErrorKind.permission) {
      return [
        TextButton(
          style: secondary,
          onPressed: () {
            controller.later();
            Navigator.of(context).pop();
          },
          child: Text(l10n.actionLater),
        ),
        FilledButton(
          onPressed: controller.openInstallPermissionSettings,
          child: Text(l10n.actionOpenSettings),
        ),
      ];
    }
    if (phase == UpdatePhase.readyToInstall) {
      return [
        TextButton(
          style: secondary,
          onPressed: () {
            controller.later();
            Navigator.of(context).pop();
          },
          child: Text(l10n.actionLater),
        ),
        FilledButton(
          onPressed: controller.install,
          child: Text(l10n.actionInstall),
        ),
      ];
    }
    return [
      TextButton(
        style: secondary,
        onPressed: () async {
          await controller.skip();
          if (context.mounted) Navigator.of(context).pop();
        },
        child: Text(l10n.actionSkipVersion),
      ),
      TextButton(
        style: secondary,
        onPressed: () {
          controller.later();
          Navigator.of(context).pop();
        },
        child: Text(l10n.actionLater),
      ),
      FilledButton(
        onPressed: controller.downloadAndVerify,
        child: Text(l10n.actionUpdateNow),
      ),
    ];
  }

  /// Release notes are authored in Markdown on the release page; the dialog
  /// shows them as plain text so markup artefacts never reach the user.
  static String _plainNotes(String notes) => notes
      .replaceAll('**', '')
      .replaceAll('`', '')
      .split('\n')
      .map((line) => line.startsWith('- ') ? '• ${line.substring(2)}' : line)
      .join('\n');

  /// Version, date and size of the offered build.
  String _metaLine(
    BuildContext context,
    AppLocalizations l10n,
    UpdateInfo info,
  ) {
    final date = info.manifest.pubDate;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final size = info.artifact.size;
    return l10n.updatesMeta(
      '${info.version}',
      date == null ? '' : intl.DateFormat.yMMMd(locale).format(date),
      size == null ? '?' : (size / (1024 * 1024)).toStringAsFixed(1),
    );
  }

  String _progressLabel(AppLocalizations l10n, DownloadProgress? progress) {
    if (progress == null) return l10n.updatesPreparing;
    final received = (progress.received / (1024 * 1024)).toStringAsFixed(1);
    final total = progress.total == null
        ? '?'
        : (progress.total! / (1024 * 1024)).toStringAsFixed(1);
    if (progress.bytesPerSecond <= 0) {
      return l10n.updatesProgress(received, total);
    }
    return l10n.updatesProgressSpeed(
      received,
      total,
      (progress.bytesPerSecond / (1024 * 1024)).toStringAsFixed(1),
    );
  }
}

/// Settings section for updates, embedded in the app's settings sheet.
class UpdateSettingsTile extends StatefulWidget {
  const UpdateSettingsTile({
    required this.controller,
    required this.collectBackup,
    super.key,
  });

  final UpdateController controller;

  /// Builds the full backup payload for the rollback wizard.
  final Future<Map<String, Object?>?> Function() collectBackup;

  @override
  State<UpdateSettingsTile> createState() => _UpdateSettingsTileState();
}

class _UpdateSettingsTileState extends State<UpdateSettingsTile> {
  bool _statusesLoading = false;

  @override
  void initState() {
    super.initState();
    _refreshStatuses();
  }

  Future<void> _refreshStatuses() async {
    if (widget.controller.channelStatuses != null) return;
    setState(() => _statusesLoading = true);
    await widget.controller.refreshChannelStatuses();
    if (mounted) setState(() => _statusesLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            title: Text(l10n.updatesAutoCheck),
            subtitle: Text(l10n.updatesAutoCheckSubtitle),
            value: widget.controller.autoCheck,
            onChanged: (value) {
              widget.controller.autoCheck = value;
              widget.controller.restartSchedule();
            },
          ),
          // Public builds follow stable only: no channel picker at all.
          // Private beta builds (`UPDATE_CHANNEL=beta`) keep the picker.
          if (FeatureFlags.privateBetaChannel) ...[
            ListTile(
              title: Text(l10n.updatesChannel),
              subtitle: Text(l10n.updatesChannelHint),
            ),
            RadioGroup<UpdateChannel>(
              groupValue: controller.channel,
              onChanged: (UpdateChannel? value) {
                if (value == null) return;
                if (controller.phase == UpdatePhase.checking ||
                    controller.phase == UpdatePhase.downloading) {
                  return;
                }
                _switchChannel(context, value);
              },
              child: Column(
                children: [
                  _channelRow(context, UpdateChannel.stable, l10n),
                  _channelRow(context, UpdateChannel.beta, l10n),
                ],
              ),
            ),
          ] else
            ListTile(
              title: Text(l10n.updatesChannel),
              subtitle: Text(l10n.updatesChannelStable),
            ),
          if (_statusesLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          ListTile(
            title: Text(l10n.updatesCurrentVersion),
            subtitle: Text(_currentVersionLabel(l10n, widget.controller)),
            trailing: TextButton(
              onPressed: widget.controller.phase == UpdatePhase.checking
                  ? null
                  : () => widget.controller.check(force: true),
              child: Text(
                widget.controller.phase == UpdatePhase.checking
                    ? l10n.updatesChecking
                    : l10n.actionCheckUpdates,
              ),
            ),
          ),
          if (widget.controller.phase == UpdatePhase.upToDate)
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: Text(l10n.updatesUpToDate),
            ),
          if (widget.controller.error != null)
            ListTile(
              leading: Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                updateErrorLabel(l10n, widget.controller.error!.kind),
              ),
            ),
        ],
      ),
    );
  }

  /// `1.2.0-beta.2 (сборка 12)` — the code is what Android actually compares.
  String _currentVersionLabel(AppLocalizations l10n, UpdateController c) {
    final code = c.installedBuildNumber;
    final version = '${c.currentVersion}';
    return code == null ? version : l10n.updatesVersionWithCode(version, code);
  }

  Widget _channelRow(
    BuildContext context,
    UpdateChannel channel,
    AppLocalizations l10n,
  ) {
    final controller = widget.controller;
    final status = controller.channelStatuses
        ?.where((item) => item.channel == channel)
        .firstOrNull;
    final candidate = status?.candidateVersion;
    final subtitle = StringBuffer();
    if (candidate != null) {
      subtitle.write(l10n.updatesChannelLatest('$candidate'));
      final code = status?.candidateBuildNumber;
      if (code != null) subtitle.write(' · ${l10n.updatesBuild(code)}');
      subtitle.write('\n');
    }
    subtitle.write(
      status == null
          ? l10n.updatesChannelStatusUnknown
          : switch (status.move) {
              ChannelMove.updateAvailable => l10n.updatesChannelStatusUpdate,
              ChannelMove.alreadyNewest => l10n.updatesChannelStatusCurrent,
              ChannelMove.rollbackNeeded => l10n.updatesChannelStatusRollback,
            },
    );
    return RadioListTile<UpdateChannel>(
      value: channel,
      title: Text(
        channel == UpdateChannel.stable
            ? l10n.updatesChannelStable
            : l10n.updatesChannelBeta,
      ),
      subtitle: Text(subtitle.toString()),
    );
  }

  Future<void> _switchChannel(BuildContext context, UpdateChannel next) async {
    final controller = widget.controller;
    if (next == controller.channel) return;
    final l10n = AppLocalizations.of(context);
    final status = await controller.previewChannelSwitch(next);
    if (!context.mounted) return;

    // Joining beta is a deliberate choice regardless of what it offers.
    if (next == UpdateChannel.beta &&
        status.move == ChannelMove.updateAvailable) {
      final confirmed = await showAppConfirm(
        context: context,
        title: l10n.updatesBetaWarningTitle,
        message: l10n.updatesBetaWarningBody,
        confirmLabel: l10n.updatesBetaConfirm,
        icon: Icons.science_outlined,
      );
      if (!confirmed) return;
    }

    // The plan encodes the invariant: a rollback-needed channel never leads
    // to an install attempt — the user decides between staying, switching
    // the preference alone, or running the backup wizard.
    final plan = planChannelSwitch(status);
    if (plan == SwitchAction.wizard) {
      if (!context.mounted) return;
      final action = await _showRollbackNotice(context, status);
      if (action == _RollbackAction.stay || action == null) return;
      if (action == _RollbackAction.wizard) {
        if (!context.mounted) return;
        final switched = await showRollbackWizard(
          context,
          controller: controller,
          target: next,
          collectBackup: widget.collectBackup,
        );
        if (switched == true && context.mounted) {
          controller.channel = next;
          controller.onChannelChanged?.call(next);
          controller.restartSchedule();
        }
        return;
      }
      // switchOnly: change the channel; the check will show "up to date"
      // until a rollback release with a higher build appears.
    }

    controller.channel = next;
    controller.onChannelChanged?.call(next);
    controller.restartSchedule();
    if (status.move == ChannelMove.updateAvailable) {
      await controller.check(force: true);
    }
  }

  Future<_RollbackAction?> _showRollbackNotice(
    BuildContext context,
    ChannelStatus status,
  ) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    final wizardAvailable = FeatureFlags.rollbackWizard;
    return showAppModal<_RollbackAction>(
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
              OverlayHeader(
                title: l10n.updatesRollbackTitle,
                trailing: const Icon(Icons.warning_amber_rounded),
              ),
              const SizedBox(height: AppTokens.space3),
              Text(
                l10n.updatesRollbackBody(
                  '${controller.currentVersion}',
                  controller.installedBuildNumber?.toString() ?? '—',
                  '${status.candidateVersion ?? '—'}',
                  status.candidateBuildNumber?.toString() ?? '—',
                ),
              ),
              OverlayActions(
                actions: [
                  TextButton(
                    onPressed: () =>
                        Navigator.of(dialogContext).pop(_RollbackAction.stay),
                    child: Text(l10n.updatesDowngradeStay),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(dialogContext)
                            .pop(_RollbackAction.switchOnly),
                    child: Text(l10n.updatesRollbackSwitch),
                  ),
                  if (wizardAvailable)
                    FilledButton(
                      onPressed: () =>
                          Navigator.of(dialogContext)
                              .pop(_RollbackAction.wizard),
                      child: Text(l10n.updatesRollbackWizard),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the user chose in the rollback notice.
enum _RollbackAction { stay, switchOnly, wizard }

/// User-facing text for an update error kind.
///
/// The exception keeps a technical detail (English, for logs); the dialog shows
/// this localized message instead.
String updateErrorLabel(AppLocalizations l10n, UpdateErrorKind kind) =>
    switch (kind) {
      UpdateErrorKind.network => l10n.errorNetwork,
      UpdateErrorKind.rateLimited => l10n.errorRateLimited,
      UpdateErrorKind.manifest => l10n.errorManifest,
      UpdateErrorKind.noArtifact => l10n.errorNoArtifact,
      UpdateErrorKind.hashMismatch => l10n.errorHash,
      UpdateErrorKind.signature => l10n.errorSignature,
      UpdateErrorKind.downgrade => l10n.errorDowngrade,
      UpdateErrorKind.noSpace => l10n.errorNoSpace,
      UpdateErrorKind.permission => l10n.errorPermission,
      UpdateErrorKind.install => l10n.errorInstall,
      UpdateErrorKind.cancelled => l10n.errorCancelled,
      UpdateErrorKind.unknown => l10n.errorUnknown,
    };
