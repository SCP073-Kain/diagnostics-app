import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:phone_intake_flutter/services/updater/github_update_service.dart';
import 'package:phone_intake_flutter/services/updater/update_controller.dart';
import 'package:phone_intake_flutter/services/updater/update_service.dart';
import 'package:phone_intake_flutter/widgets/update_ui.dart';

/// Installer stub: the dialog must work with any platform installer.
class _FakeInstaller implements UpdateInstaller {
  @override
  bool get supportsSilentInstall => false;

  @override
  Future<void> install(File file, UpdateInfo info) async {}

  @override
  Future<bool> rollback() async => false;
}

/// Records that the permission dialog asked for the settings screen.
class _SpyController extends UpdateController {
  _SpyController({required super.service, required super.logger});

  bool openedSettings = false;

  @override
  Future<void> openInstallPermissionSettings() async {
    openedSettings = true;
  }
}

/// When the install permission is missing, the dialog must explain the manual
/// path in Russian and offer the way to the settings screen.
void main() {
  late Directory temp;
  late _SpyController controller;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('update-permission-test');
    controller =
        _SpyController(
            service: GithubUpdateService(
              manifestUrl: '',
              currentVersion: AppVersion.parse('1.1.6+14'),
              platformKey: 'android-arm64',
              installer: _FakeInstaller(),
              cache: MemoryUpdateCacheStore(),
              logger: AppLogger(directory: Directory('${temp.path}/logs')),
              downloadDirectory: temp,
            ),
            logger: AppLogger(directory: Directory('${temp.path}/logs')),
          )
          ..phase = UpdatePhase.failed
          ..error = UpdateException(
            UpdateErrorKind.permission,
            'No permission to install from this source',
          );
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Widget app() => MaterialApp(
    locale: const Locale('ru'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: GlassModeScope(
          mode: LiquidGlassMode.off,
          child: UpdateDialog(controller: controller),
        ),
      ),
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('shows the Russian explanation and the settings action', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await settle(tester);

    expect(
      find.textContaining('Разрешите установку из этого приложения'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(FilledButton, 'Открыть настройки'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Позже'), findsOneWidget);
  });

  testWidgets('the settings action asks the controller to open the screen', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await settle(tester);

    await tester.tap(find.text('Открыть настройки'));
    await settle(tester);
    expect(controller.openedSettings, isTrue);
    expect(controller.error?.kind, UpdateErrorKind.permission);
  });

  testWidgets('Позже closes the dialog without losing the explanation', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await settle(tester);

    await tester.tap(find.text('Позже'));
    await settle(tester);
    expect(find.byType(UpdateDialog), findsNothing);
    expect(controller.openedSettings, isFalse);
  });
}
