import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'models/diagnostics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dataset = await DiagnosticDataset.load();
  runApp(DiagnosticApp(dataset: dataset));
}
