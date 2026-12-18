import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/device.dart';
import '../services/device/device_detector.dart';
import '../theme/design_tokens.dart';
import '../theme/liquid_glass_theme.dart';
import 'app_notice.dart';
import 'app_section.dart';

/// Starts the [DeviceDetector] while the «Устройство» section is on screen
/// and stops it when the section unloads — the spec's event-driven model:
/// streams run only while they can be seen, the 4 s fallback poll never
/// runs in the background.
class DeviceSectionScope extends StatefulWidget {
  const DeviceSectionScope({
    required this.detector,
    required this.child,
    super.key,
  });

  final DeviceDetector detector;
  final Widget child;

  @override
  State<DeviceSectionScope> createState() => _DeviceSectionScopeState();
}

class _DeviceSectionScopeState extends State<DeviceSectionScope> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.detector.start());
  }

  @override
  void didUpdateWidget(DeviceSectionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detector != widget.detector) {
      unawaited(oldWidget.detector.stop());
      unawaited(widget.detector.start());
    }
  }

  @override
  void dispose() {
    unawaited(widget.detector.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// «Информация об устройствах»: the pane heading plus one glass card per
/// connected device, or the shared empty state (inside a single section)
/// when nothing is attached. Cards are the sections themselves — the pane
/// heading is plain text, never a nested «окно в окне».
class DeviceInfoCards extends StatelessWidget {
  const DeviceInfoCards({required this.detector, super.key});

  final DeviceDetector detector;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: detector,
      builder: (context, _) {
        final devices = detector.devices;
        if (devices.isEmpty) {
          return AppSection(
            id: 'device-info',
            title: l10n.deviceSectionTitle,
            child: DeviceEmptyState(
              icon: Icons.usb,
              title: l10n.deviceEmptyTitle,
              body: l10n.deviceEmptyBody,
            ),
          );
        }
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.space4),
              child: Text(
                l10n.deviceSectionTitle,
                style: theme.textTheme.titleLarge,
              ),
            ),
            for (final device in devices)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.space4),
                child: _DeviceCard(device: device),
              ),
          ],
        );
      },
    );
  }
}

/// «Прошивка»: reachable only for an iPhone; the firmware workflow itself
/// (idevicerestore) lands in its dedicated stage — the pane states that
/// honestly while already reflecting the connected device's mode.
class DeviceFirmwarePane extends StatelessWidget {
  const DeviceFirmwarePane({required this.detector, super.key});

  final DeviceDetector detector;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: detector,
      builder: (context, _) {
        final iphones = detector.devices
            .where((device) => device.platform == DetectedPlatform.ios)
            .toList();
        if (iphones.isEmpty) {
          return DeviceEmptyState(
            icon: Icons.system_update_outlined,
            title: l10n.deviceFirmwareEmptyTitle,
            body: l10n.deviceFirmwareEmptyBody,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final device in iphones)
              AppNotice(
                color: LiquidGlassTheme.warning(Theme.of(context).brightness),
                text: switch (device.mode) {
                  DeviceMode.recovery => l10n.deviceFirmwareRecovery(
                    _deviceLabel(l10n, device),
                  ),
                  DeviceMode.dfu => l10n.deviceFirmwareDfu(
                    _deviceLabel(l10n, device),
                  ),
                  DeviceMode.normal => l10n.deviceFirmwareNormal(
                    _deviceLabel(l10n, device),
                  ),
                },
              ),
          ],
        );
      },
    );
  }
}

String _deviceLabel(AppLocalizations l10n, DeviceIdentity device) =>
    device.model ?? l10n.devicePlatformIos;

/// The quiet icon-title-body empty state; the same pattern as the journal's
/// empty state, extracted so both «Устройство» panes share one look.
class DeviceEmptyState extends StatelessWidget {
  const DeviceEmptyState({
    required this.icon,
    required this.title,
    required this.body,
    super.key,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: AppTokens.space10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            title,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            body,
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// One device card: header icon + model (or platform fallback), the mode in
/// the summary, data rows and — when present — the state guidance notice.
class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.device});

  final DeviceIdentity device;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final rows = <_DeviceRow>[
      _DeviceRow(l10n.deviceRowModel, device.model ?? l10n.deviceUnavailable),
      _DeviceRow(l10n.deviceRowOs, device.osVersion ?? l10n.deviceUnavailable),
      _DeviceRow(l10n.deviceRowId, device.id),
      _DeviceRow(
        l10n.deviceRowConnection,
        device.connection == DeviceConnection.usb
            ? l10n.deviceConnectionUsb
            : l10n.deviceConnectionWifi,
      ),
      if (device.state != null) _DeviceRow(l10n.deviceStateRow, device.state!),
    ];
    final issue = device.issue;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: AppSection(
        id: 'device-${device.key}',
        title: device.model ?? _platformLabel(l10n, device.platform),
        summary: Text(_modeLabel(l10n, device.mode)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) AppSection.rowDivider,
              _row(theme, rows[i]),
            ],
            if (issue != null) ...[
              const SizedBox(height: AppTokens.space3),
              AppNotice(
                color: LiquidGlassTheme.warning(theme.brightness),
                text: _issueText(l10n, issue),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(ThemeData theme, _DeviceRow row) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            row.label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: AppTokens.space3),
        Expanded(
          flex: 3,
          child: Text(
            row.value,
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }

  static String _platformLabel(
    AppLocalizations l10n,
    DetectedPlatform platform,
  ) => switch (platform) {
    DetectedPlatform.android => l10n.devicePlatformAndroid,
    DetectedPlatform.ios => l10n.devicePlatformIos,
    DetectedPlatform.unknown => l10n.devicePlatformUnknown,
  };

  static String _modeLabel(AppLocalizations l10n, DeviceMode mode) =>
      switch (mode) {
        DeviceMode.normal => l10n.deviceModeNormal,
        DeviceMode.recovery => l10n.deviceModeRecovery,
        DeviceMode.dfu => l10n.deviceModeDfu,
      };

  static String _issueText(AppLocalizations l10n, DeviceIssue issue) =>
      switch (issue) {
        DeviceIssue.androidUnauthorized => l10n.deviceIssueUnauthorized,
        DeviceIssue.androidNoPermissions => l10n.deviceIssueNoPermissions,
        DeviceIssue.androidDebuggingDisabled =>
          l10n.deviceIssueDebuggingDisabled,
        DeviceIssue.iosTrustRequired => l10n.deviceIssueTrust,
        DeviceIssue.toolsMissing => l10n.deviceIssueToolsMissing,
      };
}

class _DeviceRow {
  const _DeviceRow(this.label, this.value);

  final String label;
  final String value;
}
