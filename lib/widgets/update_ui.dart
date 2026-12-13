import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/updater/github_update_service.dart';
import '../services/updater/update_controller.dart';
import '../theme/design_tokens.dart';
import 'overlays/overlay_library.dart';
import '../services/updater/update_service.dart';

/// Update prompt: version, notes, and the three user decisions.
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
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                if (phase == UpdatePhase.downloading) ...[
                  LinearProgressIndicator(
                    value: progress?.fraction,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    color: scheme.primary,
                    backgroundColor: scheme.primary.withValues(alpha: 0.16),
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
                    defaultTargetPlatform == TargetPlatform.macOS)
                  Text(l10n.updatesInstallFromDmg)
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
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ]
                else ...[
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
                OverlayActions(actions: _actions(context, phase)),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _actions(BuildContext context, UpdatePhase phase) {
    final l10n = AppLocalizations.of(context);
    if (phase == UpdatePhase.downloading ||
        phase == UpdatePhase.verifying ||
        phase == UpdatePhase.installing) {
      return const <Widget>[];
    }
    final scheme = Theme.of(context).colorScheme;
    final secondary = TextButton.styleFrom(
      foregroundColor: scheme.onSurfaceVariant,
    );
    if (controller.installHandedOff &&
        defaultTargetPlatform == TargetPlatform.macOS) {
      return [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionClose),
        ),
      ];
    }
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
class UpdateSettingsTile extends StatelessWidget {
  const UpdateSettingsTile({required this.controller, super.key});

  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            title: Text(l10n.updatesAutoCheck),
            subtitle: Text(l10n.updatesAutoCheckSubtitle),
            value: controller.autoCheck,
            onChanged: (value) {
              controller.autoCheck = value;
              controller.restartSchedule();
            },
          ),
          AppSelectField(
            label: l10n.updatesChannel,
            icon: Icons.alt_route,
            value: controller.channel == UpdateChannel.beta
                ? UpdateChannel.beta.name
                : UpdateChannel.stable.name,
            options: [
              OverlayOption(
                value: 'stable',
                label: l10n.updatesChannelStable,
                icon: Icons.verified_outlined,
              ),
              OverlayOption(
                value: 'beta',
                label: l10n.updatesChannelBeta,
                icon: Icons.science_outlined,
              ),
            ],
            onChanged: (value) async {
              if (value == null) return;
              final next = value == UpdateChannel.beta.name
                  ? UpdateChannel.beta
                  : UpdateChannel.stable;
              if (next == controller.channel) return;
              if (next == UpdateChannel.beta) {
                final confirmed = await showAppConfirm(
                  context: context,
                  title: l10n.updatesBetaWarningTitle,
                  message: l10n.updatesBetaWarningBody,
                  confirmLabel: l10n.updatesBetaConfirm,
                  icon: Icons.science_outlined,
                );
                if (!confirmed) return;
              }
              // Leaving the beta channel can be a downgrade: the running
              // version may be newer than the latest stable release, and
              // Android refuses a lower versionCode over the installed app.
              if (next == UpdateChannel.stable) {
                final stable = await controller.resolveLatestStable();
                final current = controller.currentVersion;
                if (stable != null && current.isNewerThan(stable)) {
                  if (!context.mounted) return;
                  final confirmed = await showAppConfirm(
                    context: context,
                    title: l10n.updatesDowngradeTitle,
                    message: l10n.updatesDowngradeBody(
                      '$current',
                      '$stable',
                    ),
                    confirmLabel: l10n.updatesDowngradeConfirm,
                    cancelLabel: l10n.updatesDowngradeStay,
                    destructive: true,
                    icon: Icons.warning_amber_rounded,
                  );
                  if (!confirmed) return;
                }
              }
              controller.channel = next;
              controller.onChannelChanged?.call(next);
              controller.restartSchedule();
            },
          ),
          ListTile(
            title: Text(l10n.updatesCurrentVersion),
            subtitle: Text('${controller.currentVersion}'),
            trailing: TextButton(
              onPressed: controller.phase == UpdatePhase.checking
                  ? null
                  : () => controller.check(force: true),
              child: Text(
                controller.phase == UpdatePhase.checking
                    ? l10n.updatesChecking
                    : l10n.actionCheckUpdates,
              ),
            ),
          ),
          if (controller.phase == UpdatePhase.upToDate)
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: Text(l10n.updatesUpToDate),
            ),
          if (controller.error != null)
            ListTile(
              leading: Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(updateErrorLabel(l10n, controller.error!.kind)),
            ),
        ],
      ),
    );
  }
}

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
