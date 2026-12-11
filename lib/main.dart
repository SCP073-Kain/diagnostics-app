import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'app.dart';
import 'models/diagnostics.dart';
import 'perf/frame_probe.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize();
  // Preload the bundled dataset before the first frame so the first screen
  // does not have to wait for an asset read.
  final dataset = await DiagnosticDataset.load();
  if (kPerfProbeEnabled) {
    FrameProbe.start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance
          .addObserver(_FlushOnPauseObserver());
    });
  }
  runApp(
    LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    ),
  );
}

/// Flushes the frame probe when the app goes to the background, so the report
/// is on disk even if the process is killed afterwards.
class _FlushOnPauseObserver extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      FrameProbe.flush();
    }
  }
}
