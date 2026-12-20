import "dart:io";

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/app_logger.dart';
import 'package:phone_intake_flutter/core/semver.dart';
import 'package:phone_intake_flutter/theme/liquid_glass_theme.dart';
import 'package:phone_intake_flutter/widgets/glass_surface.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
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

/// Every [UpdateErrorKind] shown by `updateErrorLabel` must have a Russian
/// explanation, never a bare technical `error.message`.
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('update-error-test');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  UpdateController controller(UpdateErrorKind kind) {
    final service = GithubUpdateService(
      manifestUrl: '',
      currentVersion: AppVersion.parse('2.3.1'),
      platformKey: 'macos-aarch64',
      installer: _FakeInstaller(),
      cache: MemoryUpdateCacheStore(),
      logger: AppLogger(directory: Directory('${temp.path}/logs')),
      downloadDirectory: temp,
    );
    final controller =
        UpdateController(
            service: service,
            logger: AppLogger(directory: Directory('${temp.path}/logs')),
          )
          ..phase = UpdatePhase.failed
          ..error = UpdateException(kind, 'technical detail');
    return controller;
  }

  Widget app(UpdateController controller) => MaterialApp(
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

  testWidgets('rate limiting shows the Russian explanation', (tester) async {
    await tester.pumpWidget(app(controller(UpdateErrorKind.rateLimited)));
    await settle(tester);

    expect(find.textContaining('ограничил запросы'), findsOneWidget);
    // The technical message is a secondary line, not the title.
    expect(find.text('technical detail'), findsOneWidget);
  });

  testWidgets('every error kind resolves to a non-empty Russian label', (
    tester,
  ) async {
    for (final kind in UpdateErrorKind.values) {
      await tester.pumpWidget(app(controller(kind)));
      await settle(tester);
      final context = tester.element(find.byType(UpdateDialog));
      final label = updateErrorLabel(AppLocalizations.of(context), kind);
      expect(label, isNotEmpty, reason: '${kind.name} has no label');
      final exception = UpdateException(kind, 'technical detail');
      expect(label, isNot(equals(exception.message)));
      // The label must be localized, not the English exception text.
      expect(label, isNot(equals(exception.userMessage)));
    }
  });

  testWidgets('the Linux hand-off shows the restart note and a close button', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final handedOff = controller(UpdateErrorKind.unknown)
      ..phase = UpdatePhase.installing
      ..error = null
      ..installHandedOff = true
      ..installHandedOffAppImage = true;
    await tester.pumpWidget(app(handedOff));
    await settle(tester);

    final context = tester.element(find.byType(UpdateDialog));
    final l10n = AppLocalizations.of(context);
    expect(find.text(l10n.updatesRestartAfterUpdate), findsOneWidget);
    // The phase stays `installing` after the hand-off; the dialog must
    // still offer a way out.
    expect(find.text(l10n.actionClose), findsOneWidget);
    // «Открыть Программы» is macOS-only.
    expect(find.text(l10n.updatesOpenApplications), findsNothing);
  });

  testWidgets('the macOS hand-off keeps the DMG note and the folder button', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final handedOff = controller(UpdateErrorKind.unknown)
      ..phase = UpdatePhase.installing
      ..error = null
      ..installHandedOff = true;
    await tester.pumpWidget(app(handedOff));
    await settle(tester);

    final context = tester.element(find.byType(UpdateDialog));
    final l10n = AppLocalizations.of(context);
    expect(find.text(l10n.updatesInstallFromDmg), findsOneWidget);
    expect(find.text(l10n.actionClose), findsOneWidget);
    expect(find.text(l10n.updatesOpenApplications), findsOneWidget);
  });
}
