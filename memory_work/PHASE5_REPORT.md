# Фаза 5 — Актуализация навыков и плагинов (2026-12-23)

## Частотная карта задач (из 340 фактов / 39 сессий)

| Тема | Признаки | Оценка |
|---|---|---|
| Релизы/каналы/откат | release 21, beta 14, updater 9, versionCode | максимум повторов; процедуры менялись во времени |
| Установка/обновление/удаление плагинов DSH | plugins 11+10, PowerContext×5, context-graph×5, EAC-Pack | ≥6 независимых сессий |
| Android QA/диагностика на устройстве | qa 19, adb 14, Honor LNA-NX1 ×8 | постоянный поток; навыки существуют и обновлялись |
| Навыки DSH: создание/обновление SKILL.md | SKILL.md 7–9, dsh 29 | повторяющийся мета-процесс; skill-creator + практика |
| Boosty/Drive (публикация и бэкап) | boosty 13 | постоянный канал распространения |
| Стекло/дизайн-система | glass 8, ui 21 | покрыто навыками flutter-fluid-* и glass-visual-regression |

## Инвентаризация навыков

* Глобальные (`~/.dsh/skills`): 21 навык + 2 служебных workspace-каталога
  (`android-on-device-manual-qa-workspace`, `flutter-fluid-motion-refactor-workspace` — не навыки, не тронуты).
* Проектные (`.dsh/skills`): android-device-check, glass-visual-regression, release, update-channel-test.
* Встроенные в каталоге сессии: dsh-doc, dsh-upgrade-plugin, memory-curate, official-plugins и др.

## Таблица изменений

| Действие | Файл | Причина | Подтверждающие сессии |
|---|---|---|---|
| Добавить | `~/.dsh/skills/dsh-plugin-lifecycle/SKILL.md` (новый) | Установка/обновление/двухэтапное удаление плагинов повторялись ≥6 раз; повторяющиеся ошибки: правка app-managed профиля без lockfile, удаление без инвентаризации | 062d2cbd (PowerContext install), 5237e7e0 (полное удаление), 4130ec38+d18d2abe (EAC-Pack), 705df519 (context-graph), «Создай плагин (bundle)» 15–16.12 |
| Обновить | `.dsh/skills/release/SKILL.md` | Процедура бет изменилась 21–23.12: GitHub только stable; беты — Drive+Boosty; снятие пререлиза и возврат main отработаны на практике | 2dadf3b7 (приватизация), 1bc08e56 (Drive+Boosty), d919b3e0 (снятие 2.4.3), 5b6d5012 (бета-бэкап) |
| Обновить | `.dsh/skills/android-device-check/SKILL.md` | Утечка серийника устройства в индекс Mneko — правило маскирования идентификаторов в отчётах | mneko recall probe (текущая сессия), a12f9eb0 (создание навыка), e270793a |
| Не создавать | навык «memory-sync-конвейер» | Единственный независимый случай (текущая сессия); правило ≥2 сессий. Кандидат на будущее — скрипты уже в `memory_work/scripts/` | — |
| Без изменений | flutter-on-device-performance-testing, android-on-device-manual-qa, android-display-refresh-rate-debugging, flutter-ui-feature-implementation, flutter-fluid-motion-refactor, ios-device-provider и др. | Уже обновлялись по своей истории в декабре (версии 1.1–1.2.1), факты не противоречат | — |
| Не тронуты | `*-workspace` каталоги в ~/.dsh/skills | Служебные, не SKILL.md | — |

## Применение

* Бэкап: `memory_work/backup/dsh-skills-20261223.tar.gz` (222 файла ~/.dsh/skills,
  SHA256 `55f17afd…`), до любых правок.
* Ветка `chore/memory-sync-20261223`, коммит **e80134c**:
  `android-device-check` (+6 строк), `release` (152 строки, **впервые в git**),
  `.gitignore` (+3: `!.dsh/skills/release/`).
* Обнаружено и исправлено попутно: правило `release/` в `.gitignore` (строка 23)
  молча скрывало `.dsh/skills/release/` от git — навык никогда не был закоммичен.
* Новый глобальный навык `dsh-plugin-lifecycle` создан файлом; каталог навыков
  DSH подхватил его без перезапуска.
* Валидация frontmatter (name/description) — пройдена для всех трёх файлов.
* Чужие незакоммиченные изменения рабочей параллельной работы (lib/, test/,
  docs/boosty/, AGENTS.md) не тронуты и не закоммичены.

## Откат Фазы 5

```sh
git switch main && git branch -D chore/memory-sync-20261223   # откат коммитов навыков
# или: git revert e80134c
tar xzf memory_work/backup/dsh-skills-20261223.tar.gz -C ~/.dsh  # вернуть глобальные навыки
rm -rf ~/.dsh/skills/dsh-plugin-lifecycle                      # удалить новый навык
```
