import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart'; // ignore: unused_import
import 'package:phone_intake_flutter/app.dart';
import 'package:phone_intake_flutter/core/support_link.dart';
import 'package:phone_intake_flutter/models/diagnostics.dart';
import 'package:phone_intake_flutter/widgets/launch_intro.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The «Поддержать на Boosty» button lives in one place only — the support
/// section of the «О тестере» screen — and always opens [kBoostyUrl] in the
/// system browser through url_launcher's external-application mode. A failed
/// launch must show a short message, never throw.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DiagnosticDataset dataset;

  setUpAll(() async {
    dataset = await DiagnosticDataset.load();
    // The suite asserts Russian copy.
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('ru')];
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearLocalesTestValue();
  });

  const channel = MethodChannel('plugins.flutter.io/url_launcher');

  Widget app() {
    LaunchIntro.enabled = false;
    return LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: DiagnosticApp(dataset: dataset),
    );
  }

  Future<void> openAbout(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('navigation-about')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    // The about list is lazy: drag until the support section is on screen.
    for (
      var i = 0;
      i < 40 && find.text('Поддержать проект').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    expect(find.text('Поддержать проект'), findsOneWidget);
    // The section title can sit at the viewport edge while the button is
    // still below the fold: scroll the button into view (jump — a timed
    // ensureVisible deadlocks in widget tests) before tapping it.
    final buttonFinder = find.byType(FilledButton);
    expect(buttonFinder, findsOneWidget);
    tester.ensureVisible(buttonFinder);
    await tester.pumpAndSettle();
  }

  Future<void> pumpApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Об устройстве').evaluate().isNotEmpty) break;
    }
    await openAbout(tester);
  }

  testWidgets('the support button opens the Boosty URL externally', (
    tester,
  ) async {
    final launchedUrls = <Uri>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      expect(call.method, 'launch');
      launchedUrls.add(Uri.parse(call.arguments['url'] as String));
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await pumpApp(tester);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.text('Поддержать на Boosty'), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(launchedUrls, [Uri.parse(kBoostyUrl)]);
    // Success shows no error message.
    expect(find.text('Не удалось открыть ссылку'), findsNothing);
  });

  testWidgets('a failed launch shows a short message and does not throw', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      // url_launcher reports false when the platform cannot open the URL.
      return false;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await pumpApp(tester);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Не удалось открыть ссылку. Проверьте, что доступен '
        'браузер, и попробуйте снова.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a platform exception during launch is caught', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      throw PlatformException(code: 'platform', message: 'no browser');
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await pumpApp(tester);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Не удалось открыть ссылку. Проверьте, что доступен '
        'браузер, и попробуйте снова.',
      ),
      findsOneWidget,
    );
  });
}
