# Как участвовать

## Ветки

- `main` — релизы, только через PR;
- `develop` — интеграция;
- `feature/<кратко>` — задачи;
- `fix/<кратко>` — исправления.

## Коммиты

[Conventional Commits](https://www.conventionalcommits.org/ru/):
`feat(updater): …`, `fix(glass): …`, `docs: …`, `test: …`, `build: …`.

## Перед PR

```sh
flutter analyze
flutter test
```

Изменения внешнего вида сопровождайте скриншотами и сравнением с
`docs/regression/` (эталон — коммит `796dbaf`).

## Стиль

- комментарии в коде — на английском;
- интерфейс и документация — на русском;
- без лишнего рефакторинга в одном PR с функциональным изменением.

## Секреты

Не коммитьте `*.jks`, `*.keystore`, `android/keystore.properties`, `.env`,
токены и сертификаты. Для релизов используйте GitHub Secrets
(см. `docs/RELEASING.md`).
