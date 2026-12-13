import 'package:material_ui/material_ui.dart';

/// Supported interface languages.
///
/// Adding a language means adding an ARB file and one entry here.
enum AppLanguage {
  system,
  russian,
  english;

  /// Locale used for this option, or `null` for the system default.
  Locale? get locale => switch (this) {
    AppLanguage.system => null,
    AppLanguage.russian => const Locale('ru'),
    AppLanguage.english => const Locale('en'),
  };

  static AppLanguage fromName(String? name) {
    for (final value in AppLanguage.values) {
      if (value.name == name) return value;
    }
    return AppLanguage.system;
  }
}

/// Holds the chosen interface language.
///
/// The value is stored as the enum name, so adding a language never breaks a
/// saved choice. When the choice is [AppLanguage.system], the first launch
/// resolves to Russian for `ru` and English for everything else.
class LocaleController extends ChangeNotifier {
  LocaleController({this.language = AppLanguage.system});

  static const _storageKey = 'app.language';

  AppLanguage language;

  /// Locale handed to `MaterialApp`; `null` means "follow the system".
  Locale? get locale => language.locale;

  /// Languages offered in the settings.
  static const List<Locale> supportedLocales = [Locale('ru'), Locale('en')];

  /// Resolves the language for a system locale list.
  ///
  /// Russian for `ru`, English for anything else.
  static Locale resolveSystem(List<Locale>? systemLocales) {
    for (final locale in systemLocales ?? const <Locale>[]) {
      if (locale.languageCode == 'ru') return const Locale('ru');
    }
    return const Locale('en');
  }

  void setLanguage(AppLanguage value) {
    if (language == value) return;
    language = value;
    notifyListeners();
  }

  /// Reads the saved language; a missing value means "system".
  static AppLanguage read(dynamic preferences) {
    try {
      return AppLanguage.fromName(
        preferences?.getString(_storageKey) as String?,
      );
    } on Object {
      return AppLanguage.system;
    }
  }

  static Future<void> write(dynamic preferences, AppLanguage value) async {
    try {
      await preferences?.setString(_storageKey, value.name);
    } on Object {
      // A failed write only loses the preference, never the session.
    }
  }
}
