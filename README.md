# Диагностика приёмки

Кроссплатформенное Flutter-приложение для первичной приёмки телефонов.

## Правка сценариев без изменения кода

Причины, исходные приоритеты, вопросы и правила начисления баллов находятся в
`assets/data/diagnostics.json`. Условия используют разделители ` И ` и ` ИЛИ `,
а сравнения чисел — `<`, `<=`, `>` и `>=`. Общие константы и список подсказок
моделей находятся в начале того же файла.

После правки JSON проверьте его корректность и запустите тесты приложения.

## Запуск

Нужны Flutter 3.33 или новее и Xcode. Создайте нативные папки платформ из
корня проекта, затем получите пакеты и запустите проверки:

```sh
flutter create --platforms=android,macos,windows,linux .
flutter pub get
flutter analyze
flutter test
flutter run -d macos
```

Для macOS включите доступ к выбранным пользователем файлам в
`macos/Runner/DebugProfile.entitlements` и
`macos/Runner/Release.entitlements` (`com.apple.security.files.user-selected.read-write`),
чтобы импорт и экспорт работали в sandbox.
