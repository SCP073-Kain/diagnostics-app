import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_intake_flutter/core/locale_controller.dart';
import 'package:phone_intake_flutter/l10n/app_localizations.dart';
import 'package:phone_intake_flutter/l10n/dataset_text.dart';
import 'package:phone_intake_flutter/models/intake_case.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guards the localization layer: key parity, dataset coverage, plurals and
/// reading of records written before the interface was bilingual.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> readArb(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

  Set<String> messageKeys(Map<String, dynamic> arb) =>
      arb.keys.where((key) => !key.startsWith('@')).toSet();

  group('ARB catalogs', () {
    test('Russian and English declare the same keys', () {
      final ru = messageKeys(readArb('lib/l10n/app_ru.arb'));
      final en = messageKeys(readArb('lib/l10n/app_en.arb'));
      expect(en.difference(ru), isEmpty, reason: 'missing in ru');
      expect(ru.difference(en), isEmpty, reason: 'missing in en');
      expect(ru.length, greaterThan(300));
    });

    test('the English catalog has no Cyrillic left', () {
      final en = readArb('lib/l10n/app_en.arb');
      final cyrillic = RegExp('[А-Яа-яЁё]');
      for (final entry in en.entries) {
        if (entry.key.startsWith('@')) continue;
        final value = entry.value;
        if (value is! String) continue;
        // The language name is intentionally shown in its own language.
        if (entry.key == 'languageRussian') continue;
        expect(
          cyrillic.hasMatch(value),
          isFalse,
          reason: '${entry.key} still contains Cyrillic: $value',
        );
      }
    });

    test('placeholders match between locales', () {
      final ru = readArb('lib/l10n/app_ru.arb');
      final en = readArb('lib/l10n/app_en.arb');
      final placeholder = RegExp(r'\{(\w+)[,}]');
      for (final key in messageKeys(ru)) {
        final ruNames = placeholder
            .allMatches(ru[key] as String)
            .map((m) => m.group(1))
            .toSet();
        final enNames = placeholder
            .allMatches(en[key] as String)
            .map((m) => m.group(1))
            .toSet();
        expect(enNames, ruNames, reason: 'placeholders differ for $key');
      }
    });
  });

  group('pluralization', () {
    test('Russian uses one/few/many forms', () {
      final ru = lookupAppLocalizations(const Locale('ru'));
      expect(ru.answeredOfTotal(0, 5, 1), contains('1 отметка'));
      expect(ru.answeredOfTotal(0, 5, 3), contains('3 отметки'));
      expect(ru.answeredOfTotal(0, 5, 5), contains('5 отметок'));
      expect(ru.actNegativeMany(1), contains('1 проверка'));
      expect(ru.actNegativeMany(4), contains('4 проверки'));
      expect(ru.actNegativeMany(11), contains('11 проверок'));
    });

    test('English uses singular and plural', () {
      final en = lookupAppLocalizations(const Locale('en'));
      expect(en.answeredOfTotal(0, 5, 1), contains('1 mark'));
      expect(en.answeredOfTotal(0, 5, 5), contains('5 marks'));
      expect(en.actNegativeMany(1), contains('1 check'));
      expect(en.actNegativeMany(2), contains('2 checks'));
    });
  });

  group('language resolution', () {
    test('Russian for a Russian system, English otherwise', () {
      expect(
        LocaleController.resolveSystem(const [Locale('ru', 'RU')]),
        const Locale('ru'),
      );
      expect(
        LocaleController.resolveSystem(const [Locale('de', 'DE')]),
        const Locale('en'),
      );
      expect(LocaleController.resolveSystem(null), const Locale('en'));
      expect(
        LocaleController.resolveSystem(const [
          Locale('de', 'DE'),
          Locale('ru', 'RU'),
        ]),
        const Locale('ru'),
      );
    });

    test('the saved choice round-trips through preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      expect(LocaleController.read(preferences), AppLanguage.system);
      await LocaleController.write(preferences, AppLanguage.english);
      expect(LocaleController.read(preferences), AppLanguage.english);
      // An unknown stored value never breaks the launch.
      await preferences.setString('app.language', 'klingon');
      expect(LocaleController.read(preferences), AppLanguage.system);
    });

    test('the controller notifies without a restart', () {
      final controller = LocaleController();
      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.setLanguage(AppLanguage.english);
      expect(notifications, 1);
      expect(controller.locale, const Locale('en'));
      controller.setLanguage(AppLanguage.english);
      expect(notifications, 1, reason: 'no rebuild for the same value');
      controller.dispose();
    });
  });

  group('dataset translation', () {
    late Map<String, dynamic> source;
    late Map<String, dynamic> english;

    setUpAll(() {
      source = jsonDecode(
        File('assets/data/diagnostics.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      english = jsonDecode(
        File('assets/data/diagnostics_en.json').readAsStringSync(),
      ) as Map<String, dynamic>;
    });

    test('the English dataset mirrors the Russian structure', () {
      final ruScenarios = source['scenarios'] as Map<String, dynamic>;
      final enScenarios = english['scenarios'] as Map<String, dynamic>;
      expect(enScenarios.keys.toSet(), ruScenarios.keys.toSet());
      for (final name in ruScenarios.keys) {
        final ru = ruScenarios[name] as Map<String, dynamic>;
        final en = enScenarios[name] as Map<String, dynamic>;
        expect((en['H'] as List).length, (ru['H'] as List).length);
        expect((en['F'] as List).length, (ru['F'] as List).length);
        expect((en['R'] as List).length, (ru['R'] as List).length);
        // The engine reads these, so they must stay byte-identical.
        for (var index = 0; index < (ru['R'] as List).length; index++) {
          expect(
            ((en['R'] as List)[index] as List)[0],
            ((ru['R'] as List)[index] as List)[0],
          );
          expect(
            ((en['R'] as List)[index] as List)[2],
            ((ru['R'] as List)[index] as List)[2],
          );
        }
      }
      expect(
        (english['shared'] as List).length,
        (source['shared'] as List).length,
      );
      expect(
        (english['emptyValues'] as List).length,
        (source['emptyValues'] as List).length,
      );
    });

    test('every scenario, hypothesis and check has an English label', () {
      final ruScenarios = source['scenarios'] as Map<String, dynamic>;
      final enScenarios = english['scenarios'] as Map<String, dynamic>;
      final cyrillic = RegExp('[А-Яа-яЁё]');
      for (final name in ruScenarios.keys) {
        final ru = ruScenarios[name] as Map<String, dynamic>;
        final en = enScenarios[name] as Map<String, dynamic>;
        expect(cyrillic.hasMatch(en['H'][0][0] as String), isFalse);
        expect(cyrillic.hasMatch(en['H'][0][2] as String), isFalse);
        expect(cyrillic.hasMatch(en['F'][0][0] as String), isFalse);
        expect(cyrillic.hasMatch(en['R'][0][1] as String), isFalse);
        expect((ru['F'] as List).length, (en['F'] as List).length);
      }
    });

    test('the lookup table translates both directions of content', () async {
      final text = await DatasetText.loadEnglish();
      expect(text.isEnglish, isTrue);
      expect(text('Не заряжается'), 'Not charging');
      expect(text('Разъём'), 'Port');
      expect(text('да'), 'да', reason: 'answer values stay canonical');
      expect(text('неизвестная строка'), 'неизвестная строка');
    });
  });

  group('records written before localization', () {
    test(
      'a Russian record keeps its keys and gets English display text',
      () async {
        final text = await DatasetText.loadEnglish();
        final record = IntakeCase.fromJson({
          'id': 'c1',
          'complaint': 'Не заряжается',
          'model': 'Redmi 9',
          'desc': 'заряжает, если пошевелить кабель',
          'date': '2026-01-02',
          'st': {
            'Мусор или окисление в разъёме': 'да',
            'Определяется на ПК': 'нет',
          },
          'confirmed': 'Разъём',
          'basis': 'замена разъёма',
          'platform': 'Android',
          'ex': {'client': 'Иван'},
          'cost': '2500',
          'hours': '1.5',
        });

        // Stored data is untouched: the engine and the journal still read it.
        expect(record.complaint, 'Не заряжается');
        expect(record.confirmed, 'Разъём');
        expect(record.answers['Мусор или окисление в разъёме'], 'да');
        expect(record.extra['client'], 'Иван');

        // Only the display is translated.
        expect(text(record.complaint), 'Not charging');
        expect(text(record.confirmed), 'Port');
        expect(
          text('Мусор или окисление в разъёме'),
          'Debris or corrosion in the port',
        );

        // And the record survives a JSON round-trip unchanged.
        final restored = IntakeCase.fromJson(record.toJson());
        expect(restored.complaint, record.complaint);
        expect(restored.answers, record.answers);
        expect(restored.confirmed, record.confirmed);
      },
    );

    test('unknown strings fall back to the canonical text', () async {
      final text = await DatasetText.loadEnglish();
      expect(text('Совсем новый сценарий'), 'Совсем новый сценарий');
    });
  });
}
