# Лицензии сторонних компонентов device-info

Полная таблица пакетов — `THIRD_PARTY.md`; здесь — компоненты модуля чтения
информации об устройствах и рекомендации по распространению.

## Встроенные бинари (Contents/Resources/bin)

| Компонент | Лицензия | Способ поставки | Рекомендация |
|---|---|---|---|
| libimobiledevice (ideviceinfo, idevice_id, idevicediagnostics, idevicecrashreport, irecovery, …) | **LGPL-2.1** | неизменённые бинари отдельными процессами | Допустимо для закрытого приложения: модульность через process boundary, исходники и тексты лицензий прилагаются (`Contents/Resources/licenses/`). Не линковать и не модифицировать без пересборки с открытыми исходниками |
| libirecovery | LGPL-2.1 | то же | то же |
| adb (Android platform-tools) | **Apache-2.0** | бинарь в bundle + SHA256SUMS | Свободно; исходники по требованию Apache-2.0, текст лицензии прилагается |

## Не встраиваются

| Компонент | Лицензия | Причина |
|---|---|---|
| pymobiledevice3 | **GPL-3.0** | Решение пользователя 2026-12-18 (THIRD_PARTY.md): GPL-компоненты в приложение не попадают. Не используется ни как sidecar, ни как зависимость |
| Apple Mobile Device Support (Windows) | проприетарное | Не распространяем вместе с приложением; пользователь ставит сам (см. README) |
| platform-tools целиком (fastboot и пр.) | Apache-2.0 | В бандл кладётся только adb |

## dart-пакеты модуля

Лицензии всех pub-пакетов — в THIRD_PARTY.md (аудит `scripts/third-party-audit.sh`,
0 нераспознанных). Прямые зависимости device-модуля: только Flutter SDK и
`file_picker` (MIT, диалог сохранения экспорта).

## Обязательства при распространении

1. `Contents/Resources/licenses/` содержит тексты LGPL/Apache для каждого
   встроенного бинаря — собирается `scripts/collect-device-tools.sh`.
2. При изменении набора бинарей — обновить этот файл и THIRD_PARTY.md
   (`pub-license-audit` для dart-части).
3. Ссылка на исходники libimobiledevice в README приложения.
