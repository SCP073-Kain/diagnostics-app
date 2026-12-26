import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../models/device.dart';
import '../../services/device/android_monitor_service.dart';
import '../../theme/app_theme_colors.dart';
import '../../theme/design_tokens.dart';
import '../../theme/liquid_glass_theme.dart';
import '../app_section.dart';
import 'battery_ring.dart';

/// Capacity of the CPU time series: 30 samples at a 2 s tick = the last 60 s,
/// matching the 60-second window of Windows Task Manager's CPU graph.
const int kCpuHistoryCapacity = 30;

/// Pure geometry helper for the CPU time-series curve (unit-testable without
/// painting): returns points ordered left → right with the newest sample at
/// the right edge, values clamped to 0…100 and y within the inner rect.
List<Offset> computeCpuGraphPoints(
  List<double> history,
  Size size,
  int capacity, {
  EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
}) {
  if (history.isEmpty || capacity <= 0) return const [];
  final left = padding.left;
  final top = padding.top;
  final width = (size.width - padding.horizontal).clamp(1.0, double.infinity);
  final height = (size.height - padding.vertical).clamp(1.0, double.infinity);
  final right = left + width;
  final bottom = top + height;
  final start = history.length > capacity ? history.length - capacity : 0;
  final visible = history.sublist(start);
  final points = <Offset>[];
  for (var i = 0; i < visible.length; i++) {
    final fromRight = visible.length - 1 - i;
    final step = capacity > 1 ? width / (capacity - 1) : width;
    final rawX = right - fromRight * step;
    final x = rawX.clamp(left, right).toDouble();
    final rawValue = visible[i];
    final value = rawValue.isFinite
        ? rawValue.clamp(0.0, 100.0).toDouble()
        : 0.0;
    final y = bottom - (value / 100.0) * height;
    points.add(Offset(x, y));
  }
  return points;
}

/// Live CPU / per-core / RAM / battery monitor block for «Устройство».
///
/// Geometry is fixed across all glass modes and all data states (the chart
/// frame and the indicator row never resize when numbers arrive), RAM and
/// battery share one balanced row instead of mismatched adjacent cards, and
/// the CPU curve uses a properly closed area polygon (no crossed triangles).
class HardwareMonitorPanel extends StatefulWidget {
  const HardwareMonitorPanel({
    required this.device,
    this.monitorService,
    this.pollInterval = const Duration(seconds: 2),
    this.autoStart = true,
    super.key,
  });

  final DeviceIdentity device;
  final AndroidMonitorService? monitorService;
  final Duration pollInterval;
  final bool autoStart;

  @override
  State<HardwareMonitorPanel> createState() => _HardwareMonitorPanelState();
}

class _HardwareMonitorPanelState extends State<HardwareMonitorPanel> {
  late final AndroidMonitorService _service =
      widget.monitorService ?? AndroidMonitorService();
  final List<double> _cpuHistory = [];
  final List<double> _gpuHistory = [];
  List<double> _prevCpuHistory = const [];
  List<double> _prevGpuHistory = const [];
  AndroidMonitorSample? _sample;
  Timer? _timer;
  bool _inFlight = false;
  late bool _monitoringActive = widget.autoStart;
  late Duration _effectiveInterval = widget.pollInterval;

  @override
  void initState() {
    super.initState();
    if (_monitoringActive) _restartTimer(runNow: true);
  }

  @override
  void didUpdateWidget(HardwareMonitorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device.id != widget.device.id) {
      _cpuHistory.clear();
      _gpuHistory.clear();
      _sample = null;
      if (_monitoringActive) unawaited(_tick());
    }
    if (oldWidget.autoStart != widget.autoStart ||
        oldWidget.pollInterval != widget.pollInterval) {
      if (widget.autoStart) {
        _effectiveInterval = widget.pollInterval;
        _monitoringActive = true;
        _restartTimer(runNow: true);
      } else {
        _stopTimerOnly();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _stopTimerOnly() {
    _timer?.cancel();
    _timer = null;
  }

  void _restartTimer({required bool runNow}) {
    _stopTimerOnly();
    if (!_monitoringActive) return;
    if (runNow) unawaited(_tick());
    _timer = Timer.periodic(_effectiveInterval, (_) => unawaited(_tick()));
  }

  void _toggleMonitoring() {
    setState(() => _monitoringActive = !_monitoringActive);
    _restartTimer(runNow: true);
  }

  void _setIntervalSeconds(int seconds) {
    setState(() => _effectiveInterval = Duration(seconds: seconds));
    _restartTimer(runNow: true);
  }

  Future<void> _tick() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      final sample = await _service.sample(widget.device);
      if (!mounted || sample == null) return;
      setState(() {
        _sample = sample;
        _prevCpuHistory = List<double>.of(_cpuHistory);
        _prevGpuHistory = List<double>.of(_gpuHistory);
        final cpu = sample.cpuPercent;
        if (cpu != null) {
          _cpuHistory.add(cpu.clamp(0.0, 100.0).toDouble());
          while (_cpuHistory.length > kCpuHistoryCapacity) {
            _cpuHistory.removeAt(0);
          }
        }
        final gpu = sample.gpuPercent;
        if (gpu != null) {
          _gpuHistory.add(gpu.clamp(0.0, 100.0).toDouble());
          while (_gpuHistory.length > kCpuHistoryCapacity) {
            _gpuHistory.removeAt(0);
          }
        }
      });
    } finally {
      _inFlight = false;
    }
  }

  String _batteryLabel(AppLocalizations l10n, AndroidMonitorSample? s) {
    if (s == null) return l10n.deviceUnavailable;
    if (s.batteryChargeStatus == 'full') return l10n.monitorBatteryFull;
    if (s.batteryCharging == true) return l10n.monitorBatteryCharging;
    if (s.batteryCharging == false) return l10n.monitorBatteryDischarging;
    return l10n.deviceUnavailable;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = AppThemeColors.of(context);
    final s = _sample;

    final freqText = s?.freqMinMhz != null && s?.freqMaxMhz != null
        ? '${s!.freqMinMhz}–${s.freqMaxMhz} ${l10n.monitorFreqUnit}'
        : '—';
    final cpuText = s?.cpuPercent != null
        ? '${s!.cpuPercent!.toStringAsFixed(1)}%'
        : '—';

    final ramTotalGiB = s?.ramTotalKb == null
        ? null
        : (s!.ramTotalKb! / (1024 * 1024));
    final ramUsedGiB = s?.ramUsedKb == null
        ? null
        : (s!.ramUsedKb! / (1024 * 1024));
    final ramText = ramUsedGiB != null && ramTotalGiB != null
        ? '${ramUsedGiB.toStringAsFixed(2)} / ${ramTotalGiB.toStringAsFixed(2)} ${l10n.deviceUnitGb}'
        : '—';
    final ramFraction = s?.ramFraction;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _controlsBar(l10n, theme, tokens),
        const SizedBox(height: AppTokens.space3),
        AppSection(
          id: 'device-cpu-monitor',
          title: l10n.monitorCpuTitle,
          summary: Text(freqText),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    cpuText,
                    key: const ValueKey('monitor-cpu-total-value'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    l10n.monitorWindowLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.secondaryText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space2),
              SizedBox(
                height: 136,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 32,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('100%', style: theme.textTheme.labelSmall),
                          Text('50%', style: theme.textTheme.labelSmall),
                          Text('0%', style: theme.textTheme.labelSmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: AnimatedTelemetryChart(
                        key: const ValueKey('monitor-cpu-graph'),
                        revision: s?.capturedAt,
                        previousHistory: _prevCpuHistory,
                        history: List<double>.unmodifiable(_cpuHistory),
                        capacity: kCpuHistoryCapacity,
                        lineColor: theme.colorScheme.primary,
                        fillColor: theme.colorScheme.primary.withValues(
                          alpha: 0.16,
                        ),
                        gridColor: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.55,
                        ),
                        backgroundColor: theme.colorScheme.surfaceContainer
                            .withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
              if (s != null && s.perCorePercent.isNotEmpty) ...[
                AppSection.rowDivider,
                Text(
                  '${l10n.monitorCoresTitle} (${s.perCorePercent.length})',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppTokens.space2),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final available = constraints.maxWidth;
                    final columns = available >= 540
                        ? 4
                        : available >= 280
                        ? 2
                        : 1;
                    const gap = AppTokens.space3;
                    final tileWidth =
                        ((available - gap * (columns - 1)) / columns)
                            .floorToDouble();
                    return Wrap(
                      spacing: gap,
                      runSpacing: AppTokens.space2,
                      children: [
                        for (var i = 0; i < s.perCorePercent.length; i++)
                          SizedBox(
                            width: tileWidth < 0 ? available : tileWidth,
                            child: _CoreBar(
                              label: 'cpu$i',
                              percent: s.perCorePercent[i],
                              trackColor: tokens.ringTrack,
                              barColor: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        AppSection(
          id: 'device-ram-battery-monitor',
          title: l10n.monitorRamBatteryTitle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 112),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Text(
                            l10n.monitorRamTitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: tokens.secondaryText,
                            ),
                          ),
                          const Spacer(),
                          if (ramFraction != null)
                            Text(
                              '${(ramFraction * 100).toStringAsFixed(0)}%',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppTokens.space1),
                      Text(
                        ramText,
                        key: const ValueKey('monitor-ram-value'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: AppTokens.space2),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusCapsule,
                        ),
                        child: LinearProgressIndicator(
                          value: ramFraction ?? 0,
                          minHeight: 8,
                          backgroundColor: tokens.ringTrack,
                          color: ramFraction == null
                              ? tokens.ringTrack
                              : theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTokens.space4),
                SizedBox(
                  width: 104,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      BatteryRing(
                        percent: s?.batteryLevel?.toDouble(),
                        size: 72,
                        mode: BatteryRingMode.charge,
                        unknownTooltip: l10n.deviceUnavailable,
                      ),
                      const SizedBox(height: AppTokens.space1),
                      Text(
                        _batteryLabel(l10n, s),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        AppSection(
          id: 'device-gpu-monitor',
          title: l10n.monitorGpuTitle,
          summary: s?.gpuClockMhz != null
              ? Text('${s!.gpuClockMhz} ${l10n.monitorFreqUnit}')
              : null,
          child: s?.gpuPercent != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${s!.gpuPercent!.toStringAsFixed(1)}%',
                      key: const ValueKey('monitor-gpu-value'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    SizedBox(
                      height: 72,
                      child: AnimatedTelemetryChart(
                        revision: s.capturedAt,
                        previousHistory: _prevGpuHistory,
                        history: List<double>.unmodifiable(_gpuHistory),
                        capacity: kCpuHistoryCapacity,
                        lineColor: theme.colorScheme.primary,
                        fillColor: theme.colorScheme.primary.withValues(
                          alpha: 0.16,
                        ),
                        gridColor: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.45,
                        ),
                        backgroundColor: theme.colorScheme.surfaceContainer
                            .withValues(alpha: 0.35),
                      ),
                    ),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.memory_outlined,
                      size: AppTokens.iconMd,
                      color: tokens.secondaryText,
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Expanded(
                      child: Text(
                        l10n.monitorGpuUnavailable,
                        key: const ValueKey('monitor-gpu-reason'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens.secondaryText,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: AppTokens.space3),
        LayoutBuilder(
          builder: (context, c) {
            final sensors = _sensorsCard(l10n, theme, tokens, s);
            final processes = _processesCard(l10n, theme, tokens, s);
            // Wide / fullscreen window: sensors and processes sit side by
            // side with aligned top edges; narrow window stacks them.
            if (c.maxWidth >= 960) {
              return Row(
                key: const ValueKey('monitor-sensors-processes-row'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: sensors),
                  const SizedBox(width: AppTokens.space4),
                  Expanded(child: processes),
                ],
              );
            }
            return Column(
              key: const ValueKey('monitor-sensors-processes-column'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sensors,
                const SizedBox(height: AppTokens.space3),
                processes,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _sensorsCard(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
    AndroidMonitorSample? s,
  ) {
    return AppSection(
      id: 'device-sensors-monitor',
      title: l10n.monitorSensorsTitle,
      child: s == null || s.sensors.isEmpty
          ? Text(
              l10n.monitorTempsEmpty,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.secondaryText,
              ),
            )
          : LayoutBuilder(
              builder: (context, c) {
                // Two separate mini-tables with their own headers and a
                // vertical divider — columns never blend into one mass.
                if (s.sensors.length >= 4 && c.maxWidth >= 380) {
                  final half = (s.sensors.length / 2).ceil();
                  final left = s.sensors.sublist(0, half);
                  final right = s.sensors.sublist(half);
                  return IntrinsicHeight(
                    child: Row(
                      key: const ValueKey('sensors-two-columns'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _sensorMiniTable(l10n, theme, tokens, left),
                        ),
                        VerticalDivider(
                          width: AppTokens.space5,
                          thickness: 1,
                          color: theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.55,
                          ),
                        ),
                        Expanded(
                          child: _sensorMiniTable(l10n, theme, tokens, right),
                        ),
                      ],
                    ),
                  );
                }
                return _sensorMiniTable(l10n, theme, tokens, s.sensors);
              },
            ),
    );
  }

  Widget _sensorMiniTable(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
    List<DeviceTemperatureSensor> sensors,
  ) {
    final headerStyle = theme.textTheme.bodySmall?.copyWith(
      color: tokens.secondaryText,
      fontWeight: FontWeight.w600,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.monitorSensorColumn, style: headerStyle)),
            SizedBox(
              width: 96,
              child: Text(
                l10n.monitorTempColumn,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.end,
                style: headerStyle,
              ),
            ),
          ],
        ),
        Divider(
          height: AppTokens.space3,
          thickness: AppTokens.strokeThin,
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        for (final sensor in sensors)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    sensor.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                SizedBox(
                  width: 96,
                  child: Text(
                    '${sensor.celsius.toStringAsFixed(1)} °C',
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: sensor.celsius >= 45
                          ? LiquidGlassTheme.warning(theme.brightness)
                          : theme.colorScheme.onSurface,
                      fontWeight: sensor.celsius >= 45
                          ? FontWeight.w600
                          : FontWeight.normal,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  ({double pid, double cpu, double mem}) _processCols(double width) =>
      width >= 460
      ? (pid: 58.0, cpu: 66.0, mem: 64.0)
      : (pid: 46.0, cpu: 54.0, mem: 54.0);

  Widget _processesCard(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
    AndroidMonitorSample? s,
  ) {
    // Hide the app's own transient wifi-grep command from the user's process top.
    final procs = s == null
        ? const <TopProcessInfo>[]
        : s.processes
              .where((p) => !p.name.startsWith('grep -E mWifiInfo'))
              .take(40)
              .toList();
    return AppSection(
      id: 'device-processes-monitor',
      title: l10n.monitorProcessesTitle,
      child: procs.isEmpty
          ? Text(
              l10n.monitorProcessesEmpty,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.secondaryText,
              ),
            )
          : LayoutBuilder(
              builder: (context, c) {
                final cols = _processCols(c.maxWidth);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _processHeader(l10n, theme, tokens, cols),
                    AppSection.rowDivider,
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (final p in procs)
                              _processRow(p, theme, tokens, cols),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _controlsBar(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
  ) {
    final seconds = _effectiveInterval.inSeconds;
    Widget intervalChip(int value) {
      final selected = seconds == value;
      return TextButton(
        onPressed: () => _setIntervalSeconds(value),
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 34),
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
          backgroundColor: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.16)
              : null,
          foregroundColor: selected
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurface,
        ),
        child: Text('$value ${l10n.monitorSecShort}'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppTokens.space2,
          runSpacing: AppTokens.space1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              key: const ValueKey('monitor-start-stop'),
              onPressed: _toggleMonitoring,
              icon: Icon(
                _monitoringActive
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
                size: AppTokens.iconMd,
              ),
              label: Text(
                _monitoringActive
                    ? l10n.monitorStopButton
                    : l10n.monitorStartButton,
              ),
            ),
            Text(
              l10n.monitorIntervalLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.secondaryText,
              ),
            ),
            intervalChip(1),
            intervalChip(2),
            intervalChip(5),
            IconButton(
              key: const ValueKey('monitor-refresh'),
              tooltip: l10n.deviceRefresh,
              onPressed: () => unawaited(_tick()),
              icon: const Icon(Icons.refresh, size: AppTokens.iconMd),
            ),
          ],
        ),
        if (!_monitoringActive)
          Padding(
            padding: const EdgeInsets.only(left: AppTokens.space2),
            child: Text(
              l10n.monitorStoppedNote,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.secondaryText,
              ),
            ),
          ),
      ],
    );
  }

  Widget _processHeader(
    AppLocalizations l10n,
    ThemeData theme,
    AppThemeColors tokens,
    ({double pid, double cpu, double mem}) cols,
  ) {
    final style = theme.textTheme.labelSmall?.copyWith(
      color: tokens.secondaryText,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      child: Row(
        children: [
          Expanded(child: Text(l10n.monitorProcessNameHeader, style: style)),
          SizedBox(
            width: cols.pid,
            child: Text('PID', textAlign: TextAlign.end, style: style),
          ),
          SizedBox(
            width: cols.cpu,
            child: Text('CPU %', textAlign: TextAlign.end, style: style),
          ),
          SizedBox(
            width: cols.mem,
            child: Text(
              l10n.monitorProcessMemHeader,
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
        ],
      ),
    );
  }

  Widget _processRow(
    TopProcessInfo p,
    ThemeData theme,
    AppThemeColors tokens,
    ({double pid, double cpu, double mem}) cols,
  ) {
    final style = theme.textTheme.bodySmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: '${p.name} (${p.user})',
              child: Text(
                p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
          SizedBox(
            width: cols.pid,
            child: Text(
              '${p.pid}',
              textAlign: TextAlign.end,
              style: style?.copyWith(color: tokens.secondaryText),
            ),
          ),
          SizedBox(
            width: cols.cpu,
            child: Text(
              p.cpuPercent.toStringAsFixed(1),
              textAlign: TextAlign.end,
              style: p.cpuPercent > 0
                  ? style?.copyWith(fontWeight: FontWeight.w600)
                  : style,
            ),
          ),
          SizedBox(
            width: cols.mem,
            child: Text(
              p.memPercent == null ? '—' : p.memPercent!.toStringAsFixed(1),
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

class _CoreBar extends StatelessWidget {
  const _CoreBar({
    required this.label,
    required this.percent,
    required this.trackColor,
    required this.barColor,
  });

  final String label;
  final double percent;
  final Color trackColor;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final value = (percent.clamp(0.0, 100.0) / 100).toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            const Spacer(),
            Text(
              '${percent.round()}%',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space1),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppTokens.radiusCapsule),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 4,
            backgroundColor: trackColor,
            color: barColor,
          ),
        ),
      ],
    );
  }
}

/// Windows Task-Manager-style CPU utilization chart: clean 0–100% grid and a
/// right-aligned time-history curve with a properly closed baseline area fill
/// (never crossed/skewed polygons, even for 0 or 1 samples).
class CpuUsageGraphPainter extends CustomPainter {
  const CpuUsageGraphPainter({
    required this.history,
    required this.capacity,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
    required this.backgroundColor,
  });

  final List<double> history;
  final int capacity;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;
  final Color backgroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Rect.fromLTWH(0, 0, size.width, size.height);
    final bg = Paint()..color = backgroundColor;
    final rrect = RRect.fromRectAndRadius(frame, const Radius.circular(6));
    canvas.drawRRect(rrect, bg);

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (var i = 0; i <= 6; i++) {
      final x = size.width * (i / 6);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }

    final curve = computeCpuGraphPoints(history, size, capacity);
    if (curve.isEmpty) return;

    if (curve.length >= 2) {
      final line = buildSmoothLinePath(curve, 8, size.height - 8);
      final area = Path.from(line)
        ..lineTo(curve.last.dx, size.height - 8)
        ..lineTo(curve.first.dx, size.height - 8)
        ..close();
      canvas.drawPath(area, Paint()..color = fillColor);

      canvas.drawPath(
        line,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    final last = curve.last;
    canvas.drawCircle(last, 2.6, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(CpuUsageGraphPainter oldDelegate) =>
      !identical(oldDelegate.history, history) ||
      oldDelegate.history.length != history.length ||
      (history.isNotEmpty &&
          oldDelegate.history.isNotEmpty &&
          oldDelegate.history.last != history.last) ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor;
}

/// Smooth Catmull-Rom → cubic Bézier curve through [points] with control
/// ordinates clamped to `[minY, maxY]` — rounded flowing line that never
/// overshoots above 100% or below 0%.
Path buildSmoothLinePath(List<Offset> points, double minY, double maxY) {
  final path = Path();
  if (points.isEmpty) return path;
  path.moveTo(points.first.dx, points.first.dy.clamp(minY, maxY).toDouble());
  if (points.length == 1) return path;
  for (var i = 0; i < points.length - 1; i++) {
    final p0 = points[i > 0 ? i - 1 : 0];
    final p1 = points[i];
    final p2 = points[i + 1];
    final p3 = points[i + 2 < points.length ? i + 2 : i + 1];
    final c1x = p1.dx + (p2.dx - p0.dx) / 6;
    final c1y = (p1.dy + (p2.dy - p0.dy) / 6).clamp(minY, maxY).toDouble();
    final c2x = p2.dx - (p3.dx - p1.dx) / 6;
    final c2y = (p2.dy - (p3.dy - p1.dy) / 6).clamp(minY, maxY).toDouble();
    path.cubicTo(c1x, c1y, c2x, c2y, p2.dx, p2.dy);
  }
  return path;
}

/// Element-wise interpolation between two snapshots of the CPU series
/// (right-aligned so shorter previous histories pad smoothly at the left).
List<double> lerpTelemetryHistories(
  List<double> previous,
  List<double> next,
  double t,
) {
  if (next.isEmpty) return const [];
  final clampedT = t.clamp(0.0, 1.0).toDouble();
  final offset = next.length - previous.length;
  return [
    for (var i = 0; i < next.length; i++)
      () {
        final from = previous.isEmpty
            ? 0.0
            : (i - offset >= 0 && i - offset < previous.length
                  ? previous[i - offset]
                  : previous.first);
        final to = next[i];
        return from + (to - from) * clampedT;
      }(),
  ];
}

/// Finite-duration smooth transition between consecutive telemetry samples.
/// Uses a bounded duration (no endless ticker) so `pumpAndSettle` in widget
/// tests settles cleanly, and respects reduced-motion accessibility.
class AnimatedTelemetryChart extends StatelessWidget {
  const AnimatedTelemetryChart({
    required this.history,
    required this.previousHistory,
    required this.capacity,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
    required this.backgroundColor,
    this.revision,
    super.key,
  });

  final Object? revision;
  final List<double> history;
  final List<double> previousHistory;
  final int capacity;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey<Object?>(revision),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 1000),
      curve: Curves.easeOutCubic,
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, t, _) {
        final blended = lerpTelemetryHistories(previousHistory, history, t);
        return SizedBox.expand(
          child: CustomPaint(
            painter: CpuUsageGraphPainter(
              history: blended,
              capacity: capacity,
              lineColor: lineColor,
              fillColor: fillColor,
              gridColor: gridColor,
              backgroundColor: backgroundColor,
            ),
          ),
        );
      },
    );
  }
}
