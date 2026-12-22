# Бэкапы версий на Google Drive

Полный бэкап всех публичных релизов Diagnostics (диагностика приёмки) лежит на
Google Drive в папке
[«Диагностика приёмки — бэкапы версий»](https://drive.google.com/drive/folders/1GoZXqDs78orhBffCWBPHe9AqwynNSCQ3):

```
Диагностика приёмки — бэкапы версий/
  README.md                  # корневой: каналы публикации и таблица версий
  v1.1.2/ … v2.4.3/          # по папке на версию (16 версий, включая v2.4.3-beta.2)
    README.md                # пометки канала, versionCode, список файлов, заметки релиза
    diagnostics-…            # установщики (APK, DMG, AppImage, deb, tar.gz)
    latest.json, SHA256SUMS, device-tools-SHA256SUMS
```

## Что внутри и как помечено

- **Stable (публично)** — релизы v1.1.2 … v2.4.2: GitHub Releases обоих
  репозиториев (`diagnostics-app`, зеркало `diagnostics-app-releases`).
- **Бета (закрыто)** — v2.4.3: помечен `prerelease` в GitHub (stable-клиенты
  его не видят) и опубликован закрытым постом Boosty для «База»+:
  <https://boosty.to/scp073kain/posts/0d776c6f-6807-4427-b6e7-fb613dd64d0a>
- **Бета v2.4.3-beta.2 (сборка 32, 2026-12-22)** — приватная: в публичных
  Releases не публиковалась, папка `v2.4.3-beta.2` в Drive + черновик
  закрытого поста Boosty; Linux-артефакты собраны через `workflow_dispatch`
  с `publish=false`.
- **Бета-теги без артефактов** — `v1.1.0-beta.1`, `v1.2.0-beta.1`…`v1.2.0-beta.6`,
  `v2.1.0-beta.1`, `v2.2.0-beta.1`: сборки шли приватно (Boosty/TG), в
  публичных Releases их нет — сохранились только теги в git.
- В каждой папке версии — `README.md` с датой, каналом, versionCode,
  перечнем файлов и текстом заметок релиза.
- Целостность: `shasum -a 256 -c SHA256SUMS` внутри папки версии
  (проверено при загрузке, все 15 версий сходятся).

## Правила при обновлении бэкапа

- Источник — `gh release download vX.Y.Z -R SCP073-Kain/diagnostics-app`.
- В папку версии кладём все ассеты релиза + `README.md`.
- Закрытые бета-сборки в публичный Drive-бэкап не кладём; v2.4.3 — исключение:
  бинарники совпадают с prerelease-релизом GitHub.
- После изменений — обновить корневой `README.md` (таблица версий).
