// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Диагностика';

  @override
  String get tabIntake => 'Приёмка';

  @override
  String get tabJournal => 'Журнал';

  @override
  String get tabStatistics => 'Статистика';

  @override
  String get tabAbout => 'О тестере';

  @override
  String get tabDevice => 'Устройство';

  @override
  String get menuLabel => 'Меню';

  @override
  String get menuCollapse => 'Свернуть меню';

  @override
  String get menuExpand => 'Развернуть меню';

  @override
  String get deviceHeaderSubtitle => 'Подключите устройство';

  @override
  String get deviceSectionTitle => 'Информация об устройствах';

  @override
  String get deviceFirmwareSectionTitle => 'Прошивка';

  @override
  String get deviceSegmentInfo => 'Информация';

  @override
  String get deviceSegmentFirmware => 'Прошивка';

  @override
  String get deviceEmptyTitle => 'Устройство не подключено';

  @override
  String get deviceEmptyBody =>
      'Подключите Android или iPhone по USB — информация появится здесь автоматически.';

  @override
  String get deviceFirmwareEmptyTitle => 'Прошивка доступна только для iPhone';

  @override
  String get deviceFirmwareEmptyBody =>
      'Подключите iPhone по USB. Для Android-устройств этот раздел недоступен.';

  @override
  String get deviceUnavailable => 'недоступно';

  @override
  String get devicePlatformAndroid => 'Android';

  @override
  String get devicePlatformIos => 'iPhone';

  @override
  String get devicePlatformUnknown => 'Неизвестное устройство';

  @override
  String get deviceModeNormal => 'Обычный режим';

  @override
  String get deviceModeRecovery => 'Recovery';

  @override
  String get deviceModeDfu => 'DFU';

  @override
  String get deviceRowModel => 'Модель';

  @override
  String get deviceRowManufacturer => 'Производитель';

  @override
  String get deviceRowOs => 'Версия ОС';

  @override
  String get deviceRowId => 'Идентификатор';

  @override
  String get deviceRowConnection => 'Подключение';

  @override
  String get deviceStateRow => 'Состояние adb';

  @override
  String get deviceRowBattery => 'Батарея';

  @override
  String get deviceRowCharging => 'Зарядка';

  @override
  String get deviceRowCycles => 'Циклы';

  @override
  String get deviceRowCapacity => 'Текущий заряд';

  @override
  String get deviceRowRam => 'ОЗУ';

  @override
  String get deviceRowStorage => 'Хранилище';

  @override
  String get deviceRowWifi => 'Wi-Fi';

  @override
  String get deviceRowUptime => 'Аптайм';

  @override
  String get deviceConnectionUsb => 'USB';

  @override
  String get deviceConnectionWifi => 'Wi-Fi';

  @override
  String get deviceChargingViaPower => 'от источника питания';

  @override
  String get deviceChargeCharging => 'заряжается';

  @override
  String get deviceChargeDischarging => 'разряжается';

  @override
  String get deviceChargeFull => 'заряжен';

  @override
  String get deviceChargeNotCharging => 'не заряжается';

  @override
  String get deviceChargeUnknown => 'неизвестно';

  @override
  String get deviceHealthGood => 'исправна';

  @override
  String get deviceHealthOverheat => 'перегрев';

  @override
  String get deviceHealthDead => 'изношена';

  @override
  String get deviceHealthOvervoltage => 'перенапряжение';

  @override
  String get deviceHealthFailure => 'сбой';

  @override
  String get deviceHealthCold => 'переохлаждение';

  @override
  String get deviceHealthUnknown => 'состояние неизвестно';

  @override
  String get deviceFreePrefix => 'свободно';

  @override
  String get deviceUnitGb => 'ГБ';

  @override
  String get deviceUnitMb => 'МБ';

  @override
  String get deviceUnitMah => 'мА·ч';

  @override
  String get deviceWifiOff => 'отключён';

  @override
  String deviceUptimeFormat(int hours, int minutes) {
    return '$hours ч $minutes мин';
  }

  @override
  String get deviceIssueUnauthorized =>
      'Подтвердите отладку по USB на экране телефона.';

  @override
  String get deviceIssueNoPermissions =>
      'Linux не даёт доступ к устройству: добавьте udev-правила для adb (см. документацию Android platform-tools).';

  @override
  String get deviceIssueDebuggingDisabled =>
      'Включите отладку по USB в настройках разработчика телефона.';

  @override
  String get deviceIssueTrust =>
      'Нажмите «Доверять» на iPhone и разблокируйте его.';

  @override
  String get deviceIssueToolsMissing =>
      'ADB не найден: установите Android platform-tools или проверьте PATH.';

  @override
  String get deviceReasonAdbNotFound => 'adb не найден в приложении';

  @override
  String get deviceReasonNotAuthorized => 'нет авторизации отладки';

  @override
  String get deviceReasonOffline => 'устройство не в сети';

  @override
  String get deviceReasonTimeout => 'превышено время ожидания';

  @override
  String get deviceReasonCommandFailed => 'команда завершилась с ошибкой';

  @override
  String get deviceReasonNotSupported => 'устройство не отдаёт эти данные';

  @override
  String get deviceReasonShellUnavailable => 'не удалось запустить adb';

  @override
  String get deviceExportDiagnostics => 'Экспорт диагностики';

  @override
  String deviceFirmwareNormal(String device) {
    return '$device подключён в обычном режиме. Восстановление прошивки появится в следующем обновлении приложения.';
  }

  @override
  String deviceFirmwareRecovery(String device) {
    return '$device в режиме Recovery. Прошивка и восстановление станут доступны в следующем обновлении приложения.';
  }

  @override
  String deviceFirmwareDfu(String device) {
    return '$device в режиме DFU. Прошивка и восстановление станут доступны в следующем обновлении приложения.';
  }

  @override
  String get restoreQueryVersion => 'Запросить версию, подписанную Apple';

  @override
  String get restoreLegalNote =>
      'Кастомные прошивки и pwned DFU вне объёма приложения. Activation Lock и пароль не обходятся — приложение только информирует о них.';

  @override
  String get restoreChecking => 'Запрашиваю подписанную версию…';

  @override
  String get restoreLatestLabel => 'Подписанная версия';

  @override
  String get restoreSourceTitle => 'Источник прошивки';

  @override
  String get restoreSourceDownload => 'Скачать с серверов Apple';

  @override
  String get restoreSourceLocal => 'Локальный IPSW';

  @override
  String get restoreModeTitle => 'Режим восстановления';

  @override
  String get restoreModeUpdate => 'Обновить (данные сохраняются)';

  @override
  String get restoreModeErase => 'Стереть и восстановить';

  @override
  String get restoreModeEraseWarning =>
      'Стирание удалит ВСЕ данные устройства безвозвратно.';

  @override
  String get restoreModeUpdateNote =>
      'Обновление сохраняет данные пользователя. Только версии, подписанные Apple; интернет обязателен.';

  @override
  String get restoreEraseConfirmTitle => 'Стереть устройство?';

  @override
  String restoreEraseConfirmBody(String device) {
    return 'Все данные на $device будут удалены безвозвратно. Activation Lock и пароль не обходятся — они остаются.';
  }

  @override
  String get restoreEraseConfirmAction => 'Стереть и восстановить';

  @override
  String get restoreActionStart => 'Начать восстановление';

  @override
  String get restoreActionCancel => 'Отменить';

  @override
  String get restoreCancelDisabled =>
      'Отмена недоступна: идёт запись в устройство';

  @override
  String get restoreCriticalBanner =>
      'Не закрывайте приложение и не отключайте устройство — идёт критический этап восстановления.';

  @override
  String get restoreCriticalTitle => 'Идёт критический этап';

  @override
  String get restoreCriticalBody =>
      'Прервать сейчас нельзя — устройство может не загрузиться. Подождите завершения этапа.';

  @override
  String get restoreCriticalStay => 'Остаться в приложении';

  @override
  String get restoreStagePreparing => 'Подготовка…';

  @override
  String get restoreStageDownloading => 'Загрузка прошивки…';

  @override
  String get restoreStageVerifying => 'Проверка целостности…';

  @override
  String get restoreStageEnteringRecovery => 'Ожидание перевода в Recovery…';

  @override
  String get restoreStageExtracting => 'Распаковка образа…';

  @override
  String get restoreStageRestoring => 'Запись образа в устройство…';

  @override
  String get restoreStageUpdatingBaseband => 'Обновление модема…';

  @override
  String get restoreStageFinishing => 'Завершение…';

  @override
  String get restoreLog => 'Журнал восстановления';

  @override
  String get restoreDoneTitle => 'Восстановление завершено';

  @override
  String get restoreDoneBody =>
      'Устройство перезагрузится. После настройки проверьте активацию: Activation Lock остаётся на устройстве (обход не выполнялся).';

  @override
  String get restoreCancelled =>
      'Восстановление отменено на безопасном этапе — устройство не пострадало.';

  @override
  String get restoreErrorSigningRefused =>
      'Apple больше не подписывает эту версию — восстановите последнюю подписанную.';

  @override
  String get restoreErrorUsbLost =>
      'Соединение с устройством потеряно: замените кабель/порт, переведите iPhone в Recovery и повторите.';

  @override
  String get restoreErrorNetwork =>
      'Ошибка сети при загрузке прошивки — проверьте интернет и повторите.';

  @override
  String get restoreErrorDeviceNotFound =>
      'Устройство не найдено: подключите iPhone и переведите его в Recovery.';

  @override
  String get restoreErrorGeneric =>
      'Восстановление завершилось ошибкой — детали в журнале восстановления.';

  @override
  String get restoreRetry => 'Повторить';

  @override
  String get restoreNormalModeIntro =>
      'Прошивка доступна из режима Recovery или DFU. Переведите iPhone в Recovery и вернитесь в этот раздел.';

  @override
  String get restoreNormalModeSteps =>
      'Как войти в Recovery (Face ID): подключите кабель → нажмите и отпустите «громкость +», затем «громкость −» → удерживайте боковую кнопку до экрана Recovery. Модели с кнопкой Home: удерживайте «Домой» + боковую кнопку.';

  @override
  String get themeLight => 'Светлая тема';

  @override
  String get themeDark => 'Тёмная тема';

  @override
  String get customizationTitle => 'Кастомизация';

  @override
  String customizationSummary(String theme, String accent, String glass) {
    return 'Тема: $theme · Акцент: $accent · Стекло: $glass';
  }

  @override
  String get themeNameLight => 'Светлая';

  @override
  String get themeNameDark => 'Тёмная';

  @override
  String get customizationThemeGroup => 'Тема';

  @override
  String get customizationThemeSystem => 'Система';

  @override
  String get customizationThemeSystemHint =>
      '«Система» — тема следует настройке телефона.';

  @override
  String get customizationColorsGroup => 'Цвета';

  @override
  String get accentDefault => 'По умолчанию';

  @override
  String get accentViolet => 'Фиолетовый';

  @override
  String get accentGreen => 'Зелёный';

  @override
  String get accentTeal => 'Бирюзовый';

  @override
  String get accentOrange => 'Оранжевый';

  @override
  String get accentRed => 'Красный';

  @override
  String get accentPink => 'Розовый';

  @override
  String get accentCyan => 'Циан';

  @override
  String get accentSaveFailed => 'Не удалось сохранить цвет акцента.';

  @override
  String get accentSaveError => 'Ошибка при сохранении цвета акцента.';

  @override
  String get updates => 'Обновления';

  @override
  String get deviceInfoTitle => 'Об устройстве';

  @override
  String get clientInfoTitle => 'Информация о клиенте';

  @override
  String get clientInfoOptional => 'необязательно';

  @override
  String get clientInfoFilled => 'заполнено';

  @override
  String sectionChecks(String complaint) {
    return '3. Проверки: $complaint';
  }

  @override
  String get fieldModel => 'Модель';

  @override
  String get fieldModelHint => 'выберите или введите вручную';

  @override
  String get fieldComplaint => 'Жалоба клиента своими словами';

  @override
  String get fieldComplaintHint =>
      'например: заряжает, только если пошевелить кабель';

  @override
  String get complaintsTitle => 'Обращение клиента';

  @override
  String get fieldPlatform => 'Платформа';

  @override
  String get fieldClient => 'Клиент';

  @override
  String get fieldPhone => 'Телефон';

  @override
  String get fieldImei => 'IMEI / серийный номер';

  @override
  String get fieldLock => 'Блокировка (Find My / FRP / код)';

  @override
  String get fieldKit => 'Комплектация';

  @override
  String get fieldLook => 'Внешний вид';

  @override
  String get fieldPrepay => 'Предоплата';

  @override
  String get fieldConsent => 'Согласие на вскрытие';

  @override
  String get consentGranted => 'Согласие на вскрытие получено';

  @override
  String get consentRefused => 'Клиент отказался от вскрытия';

  @override
  String get platformNone => '—';

  @override
  String get platformOther => 'Другое';

  @override
  String get actionSaveToJournal => 'Сохранить в журнал';

  @override
  String get actionExample => 'Пример';

  @override
  String get actionClear => 'Очистить';

  @override
  String get actionCopyAct => 'Копировать текст акта';

  @override
  String get actionPrint => 'Печать';

  @override
  String get actionCopyActShort => 'Копировать акт';

  @override
  String get actionPrintAct => 'Печать акта';

  @override
  String get actionOpen => 'Открыть';

  @override
  String get actionConfirm => 'Подтвердить';

  @override
  String get actionDelete => 'Удалить';

  @override
  String get actionCancel => 'Отмена';

  @override
  String get actionClose => 'Закрыть';

  @override
  String get actionOpenSettings => 'Открыть настройки';

  @override
  String get actionLater => 'Позже';

  @override
  String get actionNext => 'Далее';

  @override
  String get actionUndo => 'Отменить';

  @override
  String get actionRetry => 'Повторить';

  @override
  String get actionSelect => 'Выбрать';

  @override
  String get actionInstall => 'Установить';

  @override
  String get actionUpdateNow => 'Обновить сейчас';

  @override
  String get actionSkipVersion => 'Пропустить эту версию';

  @override
  String get actionCheckNow => 'Проверить сейчас';

  @override
  String get actionCheckUpdates => 'Проверить обновления';

  @override
  String get actionGoToIntake => 'Перейти к приёмке';

  @override
  String get actionMore => 'Действия с журналом';

  @override
  String get journalTitle => 'Журнал';

  @override
  String get journalExportJson => 'Экспорт JSON';

  @override
  String get journalExportCsv => 'Экспорт CSV';

  @override
  String get journalImportJson => 'Импорт JSON';

  @override
  String get journalSearchHint => 'Поиск по модели, обращению, жалобе...';

  @override
  String get journalFilterStatus => 'Статус';

  @override
  String get journalFilterComplaint => 'Обращение';

  @override
  String get journalStatusAll => 'Все';

  @override
  String get journalStatusOpen => 'Открытые';

  @override
  String get journalStatusConfirmed => 'Подтверждённые';

  @override
  String get journalAllComplaints => 'Все обращения';

  @override
  String get journalSelectRecords => 'Выбрать записи';

  @override
  String get journalClear => 'Очистить журнал';

  @override
  String journalSelectedCount(int count) {
    return 'Выбрано: $count';
  }

  @override
  String get journalEmptyTitle => 'Журнал пока пуст';

  @override
  String get journalEmptyBody =>
      'Заполните приёмку и нажмите «Сохранить в журнал» — записи появятся здесь, а статистика начнёт собираться.';

  @override
  String get journalFilteredEmptyTitle => 'По фильтрам ничего не найдено';

  @override
  String get journalFilteredEmptyBody =>
      'Измените поиск или сбросьте фильтры, чтобы увидеть записи.';

  @override
  String get journalBackupNever =>
      'Напоминание: резервная копия журнала ещё не создавалась.';

  @override
  String journalBackupDays(int days) {
    return 'Напоминание: сделайте резервную копию — последний экспорт был $days дн. назад.';
  }

  @override
  String get journalStatusOpenBadge => 'открыт';

  @override
  String journalForecast(String complaint, String forecast) {
    return '$complaint · прогноз: $forecast';
  }

  @override
  String journalRowSubtitle(String date, String model) {
    return '$date · $model';
  }

  @override
  String get deleteCaseTitle => 'Удалить обращение?';

  @override
  String deleteCaseMessage(String date, String model) {
    return '$date · $model. Запись будет удалена из журнала и статистики.';
  }

  @override
  String get deleteCaseConfirm => 'Удалить';

  @override
  String get clearJournalTitle => 'Очистить журнал?';

  @override
  String clearJournalMessage(int count) {
    return 'Будет удалено записей: $count. Это действие необратимо: журнал, статистика и связанные данные будут стёрты.';
  }

  @override
  String get clearJournalConfirm => 'Очистить';

  @override
  String get journalAlreadyEmpty => 'Журнал уже пуст.';

  @override
  String get recordDeleted => 'Запись удалена';

  @override
  String recordsDeleted(int count) {
    return 'Удалено записей: $count';
  }

  @override
  String recordsDeletedAnnouncement(int count) {
    return 'Записей удалено: $count';
  }

  @override
  String get deleteUndone => 'Удаление отменено';

  @override
  String selectRecordSemantics(String date) {
    return 'Выбрать запись $date';
  }

  @override
  String get statsTitle => 'Статистика';

  @override
  String get statsEvaluated => 'Оценено случаев';

  @override
  String get statsTop1 => 'Точность Топ-1';

  @override
  String get statsTop2 => 'Точность Топ-2';

  @override
  String get statsScenarios => 'Сценариев';

  @override
  String get statsTotalCases => 'Всего случаев';

  @override
  String get statsConfirmed => 'Подтверждено';

  @override
  String get statsUniqueModels => 'Уникальных моделей';

  @override
  String statsConfirmedCount(int count) {
    return 'Подтверждено: $count';
  }

  @override
  String get statsNoData =>
      'Нет подтверждённых случаев с достаточным числом проверок.';

  @override
  String statsMisses(int count) {
    return 'Промахи ($count)';
  }

  @override
  String statsHitRate(int top1, int top2, int total, int p1, int p2) {
    return 'Попадание тестера: топ-1 — $top1 из $total ($p1%), топ-2 — $top2 из $total ($p2%).';
  }

  @override
  String statsStart(int percent, int observed, int current) {
    return 'Старт $percent% · подтверждено $observed · сейчас $current%';
  }

  @override
  String get aboutTitle => 'О тестере';

  @override
  String get aboutHowItWorks => 'Как это работает';

  @override
  String get aboutDisplayTitle => 'Экран и плавность';

  @override
  String get displayCurrentRate => 'Текущая частота';

  @override
  String get displayMaxRate => 'Максимум экрана';

  @override
  String get displayPowerSave => 'Энергосбережение';

  @override
  String get displayBySystem => 'по системе';

  @override
  String get displayUnknown => 'неизвестно';

  @override
  String get displayOn => 'включено';

  @override
  String get displayOff => 'выключено';

  @override
  String get displayPlatformManaged =>
      'На этой платформе частота задаётся системой.';

  @override
  String get displayLimit60 => 'Ограничить 60 Гц';

  @override
  String get displayLimit60Subtitle =>
      'По умолчанию используется максимальная частота экрана. Ограничение экономит заряд.';

  @override
  String hzValue(int hz) {
    return '$hz Гц';
  }

  @override
  String get languageTitle => 'Язык';

  @override
  String get languageSystem => 'Системный';

  @override
  String get languageRussian => 'Русский';

  @override
  String get languageEnglish => 'English';

  @override
  String get glassModeTitle => 'Жидкое стекло';

  @override
  String get accessibilityReduceMotion => 'Уменьшить движение';

  @override
  String get accessibilityReduceMotionHint =>
      'Короткие кроссфейды вместо пружин и сдвигов. Системная настройка «Уменьшить движение» тоже учитывается.';

  @override
  String get accessibilityReduceTransparency => 'Уменьшить прозрачность';

  @override
  String get accessibilityReduceTransparencyHint =>
      'Стекло становится плотнее, чтобы текст читался контрастнее; размытие сохраняется.';

  @override
  String get glassModeFull => 'Полное';

  @override
  String get glassModeSimplified => 'Упрощённое';

  @override
  String get glassModeFrosted => 'Матовое';

  @override
  String get glassModeOff => 'Выключено';

  @override
  String get glassModeFullDesc =>
      'Жидкое стекло: преломление, блик, кромка и отклик на касание.';

  @override
  String get glassModeSimplifiedDesc =>
      'Стекло без преломления: блеск и кромка, заметно дешевле полного.';

  @override
  String get glassModeFrostedDesc =>
      'Матовое: полупрозрачная заливка и размытие фона без шейдера. Работает на всех платформах.';

  @override
  String get glassModeOffDesc =>
      'Без размытия и стеклянных слоёв: плотная заливка с обводкой.';

  @override
  String get glassLoadHigh => 'высокая';

  @override
  String get glassLoadMedium => 'средняя';

  @override
  String get glassLoadLow => 'низкая';

  @override
  String get glassLoadMinimal => 'минимальная';

  @override
  String glassLoadLabel(String load) {
    return 'нагрузка: $load';
  }

  @override
  String get glassPlatformNote =>
      'На этой платформе полное стекло недоступно — выбрано «Матовое». Полное можно включить вручную, но шейдер преломления здесь может работать нестабильно.';

  @override
  String glassEffectiveQuality(String quality) {
    return 'Фактическое качество отрисовки: $quality. Понижается автоматически, если кадры перестают укладываться в бюджет; настройка сохраняется на устройстве.';
  }

  @override
  String get glassQualityFull => 'полное';

  @override
  String get glassQualityStandard => 'упрощённое';

  @override
  String get glassQualityMinimal => 'минимальное';

  @override
  String get glassQualityPending => 'определяется…';

  @override
  String get updatesTitle => 'Обновления';

  @override
  String get updatesAutoCheck => 'Проверять обновления автоматически';

  @override
  String get updatesAutoCheckSubtitle => 'При запуске и далее каждые 12 часов';

  @override
  String get updatesChannel => 'Канал обновлений';

  @override
  String get updatesChannelStable => 'Стабильный — только проверенные версии';

  @override
  String get updatesChannelBeta =>
      'Бета — новые функции раньше, возможны ошибки';

  @override
  String get updatesCurrentVersion => 'Текущая версия';

  @override
  String get updatesChecking => 'Проверяем…';

  @override
  String get updatesUpToDate => 'Установлена последняя версия';

  @override
  String updatesAvailable(String version) {
    return 'Доступна версия $version';
  }

  @override
  String updatesMeta(String version, String date, String size) {
    return 'Версия $version · $date · $size МБ';
  }

  @override
  String updatesCurrentVersionLine(String version) {
    return 'Текущая версия: $version';
  }

  @override
  String get updatesPreparing => 'Подготовка загрузки…';

  @override
  String updatesProgress(String received, String total) {
    return '$received из $total МБ';
  }

  @override
  String updatesProgressSpeed(String received, String total, String speed) {
    return '$received из $total МБ · $speed МБ/с';
  }

  @override
  String get updatesVerifying => 'Проверяем контрольную сумму…';

  @override
  String get updatesInstalling => 'Передаём обновление установщику…';

  @override
  String get updatesInstallFromDmg =>
      'Образ обновления открыт. Перетащите приложение в папку «Программы», замените старую версию и запустите приложение заново. Если macOS сообщит, что программу открыть не удалось: Системные настройки → Конфиденциальность и безопасность → «Открыть в любом случае».';

  @override
  String get updatesOpenApplications => 'Открыть «Программы»';

  @override
  String get updatesRestartAfterUpdate =>
      'Обновление установлено, запускаем новую версию. Это окно закроется само.';

  @override
  String get updatesDebHandedOff =>
      'Пакет обновления открыт в системном установщике. Завершите установку и запустите приложение заново.';

  @override
  String get updatesBetaWarningTitle => 'Перейти на бету?';

  @override
  String get updatesBetaWarningBody =>
      'Бета-версии выходят раньше и могут работать нестабильно: возможны ошибки и потеря данных. Вернуться на стабильный канал можно в любой момент.';

  @override
  String get updatesBetaConfirm => 'Включить бету';

  @override
  String get updatesChannelHint =>
      'Канал определяет, какие обновления предлагает приложение. Откат на стабильный канал выполняется релиз-откатом с более высоким кодом сборки.';

  @override
  String updatesChannelLatest(String version) {
    return 'Последняя: $version';
  }

  @override
  String updatesBuild(int code) {
    return 'сборка $code';
  }

  @override
  String get updatesChannelStatusUnknown => 'Статус: не проверен';

  @override
  String get updatesChannelStatusUpdate => 'Доступно обновление';

  @override
  String get updatesChannelStatusCurrent => 'Актуальная сборка';

  @override
  String get updatesChannelStatusRollback =>
      'Прямая установка невозможна — нужен релиз-откат';

  @override
  String updatesVersionWithCode(String version, int code) {
    return '$version (сборка $code)';
  }

  @override
  String get updatesRollbackTitle => 'Вернуться на стабильный канал?';

  @override
  String updatesRollbackBody(
    String installed,
    String installedCode,
    String stable,
    String stableCode,
  ) {
    return 'Последняя стабильная версия $stable (сборка $stableCode) ниже установленной $installed (сборка $installedCode). Android отклонит понижение версии. Когда выйдет релиз-откат с более высоким кодом, приложение предложит его как обычное обновление; пока его нет, доступен мастер с сохранением данных.';
  }

  @override
  String get updatesRollbackSwitch => 'Переключиться канал';

  @override
  String get updatesRollbackWizard => 'Мастер отката…';

  @override
  String get rollbackWizardTitle => 'Возврат на стабильную версию';

  @override
  String get rollbackWizardIntroAndroid =>
      'Android не устанавливает понижение версии поверх: приложение придётся удалить. Мастер сохранит данные, скачает выбранный APK с проверкой суммы, поможет удалить приложение и подскажет шаги установки. Ничего не удаляется без вашего подтверждения.';

  @override
  String get rollbackWizardIntroMac =>
      'Образ выбранной версии будет скачан и проверен, затем открыт. Перед заменой приложения мастер сохранит резервную копию данных: старые данные могут быть несовместимы с новой версией.';

  @override
  String get rollbackWizardStart => 'Начать';

  @override
  String get rollbackWizardDone => 'Готово';

  @override
  String get rollbackWizardChooseBuild => 'Выберите версию для скачивания';

  @override
  String get rollbackWizardBackupBody =>
      'Резервная копия — это JSON-файл с журналом и настройками. Сохраните его в Загрузки: после переустановки он импортируется через «Журнал → Импорт JSON».';

  @override
  String get rollbackWizardBackupAction => 'Сохранить резервную копию';

  @override
  String rollbackWizardBackupDone(String path) {
    return 'Сохранено: $path';
  }

  @override
  String rollbackWizardDownloading(String version) {
    return 'Скачивание $version…';
  }

  @override
  String get rollbackWizardSavedDownloads =>
      'Проверенный APK сохранён в Загрузки.';

  @override
  String get rollbackWizardUninstallBody =>
      'При удалении будут потеряны журнал и настройки внутри приложения (резервная копия уже сохранена). Подтвердите удаление в системном диалоге, затем откройте скачанный APK из Загрузок, разрешите установку и при первом запуске импортируйте резервную копию.';

  @override
  String get rollbackWizardUninstallAction => 'Открыть системное удаление';

  @override
  String get rollbackWizardDmgBody =>
      'Образ открыт. Перетащите приложение в «Программы», заменив установленную версию. Резервная копия сохранена: если новая версия изменит данные, импортируйте её заново.';

  @override
  String get updatesDowngradeStay => 'Остаться на бете';

  @override
  String get updatesLoadError => 'Не удалось загрузить обновление.';

  @override
  String get updatesSettingsLoading => 'Настройки обновлений ещё загружаются.';

  @override
  String get screenLoading => 'Экран ещё загружается. Попробуйте снова.';

  @override
  String get errorNetwork =>
      'Нет связи с сервером обновлений. Проверьте интернет и повторите.';

  @override
  String get errorRateLimited =>
      'Сервер обновлений временно ограничил запросы. Попробуйте позже.';

  @override
  String get errorManifest =>
      'Не удалось получить описание обновления. Проверьте адрес манифеста и доступность репозитория релизов.';

  @override
  String get errorNoArtifact =>
      'Для этой платформы обновление не опубликовано.';

  @override
  String get errorHash =>
      'Контрольная сумма файла не совпала. Загрузка отменена.';

  @override
  String get errorSignature =>
      'Подпись файла недействительна. Установка отменена.';

  @override
  String get errorDowngrade =>
      'Опубликованная версия не новее установленной. Обновление не нужно.';

  @override
  String get errorNoSpace =>
      'Недостаточно свободного места для загрузки обновления.';

  @override
  String get errorPermission =>
      'Разрешите установку из этого приложения: Настройки → Приложения → Диагностика → Установка неизвестных приложений.';

  @override
  String get errorInstall => 'Не удалось установить обновление.';

  @override
  String get errorCancelled => 'Загрузка отменена.';

  @override
  String get errorUnknown => 'Неизвестная ошибка обновления.';

  @override
  String get calendarPrevMonth => 'Предыдущий месяц';

  @override
  String get calendarNextMonth => 'Следующий месяц';

  @override
  String get calendarPick => 'Выбрать';

  @override
  String get calendarTitle => 'Выбор даты';

  @override
  String get dateIntake => 'Дата приёма';

  @override
  String get month1 => 'января';

  @override
  String get month2 => 'февраля';

  @override
  String get month3 => 'марта';

  @override
  String get month4 => 'апреля';

  @override
  String get month5 => 'мая';

  @override
  String get month6 => 'июня';

  @override
  String get month7 => 'июля';

  @override
  String get month8 => 'августа';

  @override
  String get month9 => 'сентября';

  @override
  String get month10 => 'октября';

  @override
  String get month11 => 'ноября';

  @override
  String get month12 => 'декабря';

  @override
  String get weekdayShortMon => 'Пн';

  @override
  String get weekdayShortTue => 'Вт';

  @override
  String get weekdayShortWed => 'Ср';

  @override
  String get weekdayShortThu => 'Чт';

  @override
  String get weekdayShortFri => 'Пт';

  @override
  String get weekdayShortSat => 'Сб';

  @override
  String get weekdayShortSun => 'Вс';

  @override
  String get resultsTitle => 'Результат';

  @override
  String get resultsEmpty =>
      'Выберите обращение клиента: появятся нужные проверки и наиболее вероятные причины.';

  @override
  String get resultTopCause => 'Наиболее вероятная причина';

  @override
  String get resultTwoClose => 'Две версии идут вровень';

  @override
  String get resultAlternative => 'Альтернатива';

  @override
  String get resultNextChecks => 'Что проверить следующим для уточнения:';

  @override
  String get resultAllVersions => 'Все версии';

  @override
  String get resultWhyScore => 'Почему такой балл';

  @override
  String get resultScoreNote =>
      'Баллы ранжируют версии; «~%» — относительная доля, не вероятность.';

  @override
  String get actBlockTitle => 'Запись для акта приёмки';

  @override
  String get actSignatureClient =>
      'Клиент: ____________________    Приёмщик: ____________________';

  @override
  String actDate(String date) {
    return 'Дата: $date.';
  }

  @override
  String get storageUnavailable =>
      'Локальное хранилище недоступно на этой платформе.';

  @override
  String get draftUnknownComplaint =>
      'В черновике найдено неизвестное обращение.';

  @override
  String get restoreReadFailed => 'Не удалось прочитать сохранённые данные.';

  @override
  String get restoreCorrupted => 'Формат сохранённых данных повреждён.';

  @override
  String get storageOpenFailed => 'Не удалось открыть локальное хранилище.';

  @override
  String get dataSaveFailed => 'Не удалось сохранить данные на устройстве.';

  @override
  String get dataSaveError => 'Ошибка при записи данных на устройство.';

  @override
  String get themeSaveFailed => 'Не удалось сохранить настройку темы.';

  @override
  String get themeSaveError => 'Ошибка при сохранении настройки темы.';

  @override
  String get glassSaveFailed => 'Не удалось сохранить настройку стекла.';

  @override
  String get glassSaveError => 'Ошибка при сохранении настройки стекла.';

  @override
  String get languageSaveFailed => 'Не удалось сохранить настройку языка.';

  @override
  String get languageSaveError => 'Ошибка при сохранении настройки языка.';

  @override
  String get clearFormTitle => 'Очистить форму?';

  @override
  String get clearFormBody =>
      'Все несохранённые отметки по текущему аппарату будут сброшены.';

  @override
  String get chooseComplaintFirst => 'Сначала выберите обращение клиента.';

  @override
  String get observationSection => '2. Осмотр при клиенте';

  @override
  String get observationHint =>
      'Только то, что видно и проверяется без вскрытия.';

  @override
  String get observationAllNo => 'Всё из осмотра: «нет»';

  @override
  String get filterAll => 'Все';

  @override
  String get filterUnchecked => 'Не проверено';

  @override
  String get filterChecked => 'Отмеченные';

  @override
  String get noChecksForFilter => 'Нет проверок по выбранному фильтру.';

  @override
  String get unitVolt => 'В';

  @override
  String get unitAmp => 'А';

  @override
  String get answerYes => 'да';

  @override
  String get answerNo => 'нет';

  @override
  String get answerUnknown => 'не проверено';

  @override
  String get saveCaseTitle => 'Сохранить и подтвердить причину';

  @override
  String get noModel => 'без модели';

  @override
  String get confirmedCause => 'Подтверждённая причина';

  @override
  String get notConfirmedYet => '— ещё не подтверждена —';

  @override
  String get other => 'Другое';

  @override
  String get basisLabel => 'Чем подтверждено';

  @override
  String get basisHint => 'Например: замена разъёма, тест заряда 1,8 А';

  @override
  String get costLabel => 'Стоимость, ₽';

  @override
  String get hoursLabel => 'Часов работы';

  @override
  String get actionSave => 'Сохранить';

  @override
  String get caseSaved => 'Случай сохранён в журнал.';

  @override
  String get caseUpdated => 'Случай обновлён.';

  @override
  String get actCopied => 'Текст акта скопирован.';

  @override
  String get actCopyFailed => 'Не удалось скопировать текст акта.';

  @override
  String get copyUnavailable => 'Копирование недоступно на этой платформе.';

  @override
  String get printFailed => 'Не удалось открыть окно печати.';

  @override
  String get printUnavailable => 'Печать недоступна на этой платформе.';

  @override
  String get exportBackupTitle => 'Сохранить резервную копию журнала';

  @override
  String get jsonExported => 'JSON экспортирован.';

  @override
  String get jsonSaveFailed => 'Не удалось сохранить файл JSON.';

  @override
  String get fileSaveUnavailable =>
      'Сохранение файлов недоступно на этой платформе.';

  @override
  String get csvExportTitle => 'Экспортировать журнал в CSV';

  @override
  String get csvExported => 'CSV экспортирован.';

  @override
  String get csvSaveFailed => 'Не удалось сохранить CSV-файл.';

  @override
  String get importBackupTitle => 'Выберите резервную копию журнала';

  @override
  String get importExpectedList => 'В JSON ожидался список случаев.';

  @override
  String importedCount(int count) {
    return 'Импортировано случаев: $count.';
  }

  @override
  String get importReadFailed => 'Не удалось прочитать JSON-файл.';

  @override
  String get importUnsupportedRecord =>
      'В JSON найдена запись с неподдерживаемым форматом.';

  @override
  String get importOpenFailed => 'Не удалось открыть выбранный JSON-файл.';

  @override
  String get importUnavailable => 'Импорт файлов недоступен на этой платформе.';

  @override
  String get csvColumnDate => 'дата';

  @override
  String get csvColumnModel => 'модель';

  @override
  String get csvColumnPlatform => 'платформа';

  @override
  String get csvColumnComplaint => 'обращение';

  @override
  String get csvColumnDescription => 'жалоба';

  @override
  String get csvColumnConfirmed => 'подтверждено';

  @override
  String get csvColumnBasis => 'основание';

  @override
  String get csvColumnCost => 'стоимость';

  @override
  String get csvColumnHours => 'часы';

  @override
  String get csvColumnAct => 'акт';

  @override
  String answeredOfTotal(int answered, int total, int minimum) {
    String _temp0 = intl.Intl.pluralLogic(
      minimum,
      locale: localeName,
      other: '$minimum отметки',
      many: '$minimum отметок',
      few: '$minimum отметки',
      one: '$minimum отметка',
    );
    return 'Заполнено $answered из $total. Для вывода нужно минимум $_temp0.';
  }

  @override
  String get cannotDistinguish => 'Пока не различить';

  @override
  String bestVersionHint(String name, String score) {
    return 'Лучшая версия: $name ($score б., порог — 4 б.). Отметьте ещё несколько проверок.';
  }

  @override
  String pointsShort(String value) {
    return '$value б.';
  }

  @override
  String get competitorVersion => 'Конкурирующая версия';

  @override
  String calibrationLine(int count) {
    return 'Калибровка: $count подтверждённых по обращению';
  }

  @override
  String calibrationModel(int count) {
    return ', по модели — $count';
  }

  @override
  String get alertBatterySwollen =>
      '⚠️ Вздутие АКБ: не оставлять на зарядке; предупредить клиента о риске при разборке.';

  @override
  String get alertMoisture =>
      '💧 Следы влаги: согласовать чистку после вскрытия и риск скрытых дефектов; предупредить о сохранности данных.';

  @override
  String nextCheckJump(String name) {
    return 'Перейти к проверке $name';
  }

  @override
  String get deleteRecordTooltip => 'Удалить запись';

  @override
  String get journalStatusOpenFilter => 'Открытые';

  @override
  String get journalStatusConfirmedFilter => 'Подтверждённые';

  @override
  String statsStartLine(int percent, int observed, int current) {
    return 'Старт $percent% · подтверждено $observed · сейчас $current%';
  }

  @override
  String statsMissLine(
    String date,
    String model,
    String tester,
    String confirmed,
  ) {
    return '$date $model: тестер — $tester, подтверждено — $confirmed';
  }

  @override
  String get faultsTitle => 'Неисправности';

  @override
  String faultsGroupsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count группы',
      many: '$count групп',
      few: '$count группы',
      one: '$count группа',
    );
    return '$_temp0';
  }

  @override
  String faultsHypothesesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count версии',
      many: '$count версий',
      few: '$count версии',
      one: '$count версия',
    );
    return '$_temp0';
  }

  @override
  String faultsSummary(int evaluated, int confirmed) {
    return '$evaluated оценено · $confirmed подтверждено';
  }

  @override
  String get aboutIntro =>
      'Это первичный осмотр при клиенте: только то, что видно и проверяется без вскрытия — внешний вид, функции, USB-тестер на зарядке клиента, сервисное меню, SIM в другом аппарате. Замеры ЛБП вне телефона и замена деталей на исправные вносятся при подтверждении причины в журнале.';

  @override
  String aboutFormula(String k, String alpha, String weight) {
    return 'Поправка за частоту в практике: $k · ln(доля × число версий); доля = ($alpha · старт + подтверждённые) / ($alpha + всего подтверждённых). Случаи по той же модели весят $weight×. Версия выводится от 4 баллов, нужно минимум 4 отмеченные проверки.';
  }

  @override
  String get aboutStorage =>
      'Замеры и журнал хранятся локально на этом устройстве. Регулярно сохраняйте резервную копию JSON.';

  @override
  String scenarioSummary(int hypotheses, int questions, int rules) {
    String _temp0 = intl.Intl.pluralLogic(
      hypotheses,
      locale: localeName,
      other: '$hypotheses версии',
      many: '$hypotheses версий',
      few: '$hypotheses версии',
      one: '$hypotheses версия',
    );
    String _temp1 = intl.Intl.pluralLogic(
      questions,
      locale: localeName,
      other: '$hypotheses проверки',
      many: '$hypotheses проверок',
      few: '$hypotheses проверки',
      one: '$hypotheses проверка',
    );
    String _temp2 = intl.Intl.pluralLogic(
      rules,
      locale: localeName,
      other: '$hypotheses правила',
      many: '$hypotheses правил',
      few: '$hypotheses правила',
      one: '$hypotheses правило',
    );
    return '$_temp0 · $_temp1 · $_temp2';
  }

  @override
  String hypothesisStart(int percent, String next) {
    return 'Старт: $percent% · Что делать дальше: $next';
  }

  @override
  String ruleCondition(String text, String condition) {
    return '$text\nУсловие: $condition';
  }

  @override
  String aboutScenarioSummary(String name, int count) {
    return '$name: $count подтверждённых';
  }

  @override
  String get calcTitle => 'Калькулятор тока и мощности';

  @override
  String get calcVoltage => 'Напряжение, В';

  @override
  String get calcCurrentA => 'Ток, А';

  @override
  String get calcCurrentMa => 'Ток, мА';

  @override
  String get calcPower => 'Мощность';

  @override
  String calcWatts(String value) {
    return '$value Вт';
  }

  @override
  String get calcPut => 'Подставить В и А в проверки';

  @override
  String get calcHint => 'Вводите ток в А или мА.';

  @override
  String get calcNoFields => 'В этом обращении нет полей для В и А.';

  @override
  String get calcEnterValue => 'Введите напряжение или ток в калькулятор.';

  @override
  String get calcApplied => 'Значения подставлены в проверки.';

  @override
  String get selfCheckTitle => 'Самопроверка правил';

  @override
  String get selfCheckRun => 'Запустить';

  @override
  String selfCheckLine(
    String status,
    String scenario,
    String expected,
    String actual,
  ) {
    return '$status $scenario: ожидалось «$expected», получено «$actual»';
  }

  @override
  String scenariosLoaded(int count) {
    return 'Загружено сценариев: $count';
  }

  @override
  String resultNext(String next) {
    return 'Что делать дальше: $next';
  }

  @override
  String get exampleDescription => 'заряжает, если пошевелить кабель';

  @override
  String get actTitle => 'АКТ ПРИЁМКИ';

  @override
  String get actSectionData => '1. Данные';

  @override
  String actDevice(String value) {
    return 'Аппарат: $value.';
  }

  @override
  String actPlatform(String value) {
    return 'Платформа: $value.';
  }

  @override
  String actDateLine(String date) {
    return 'Дата приёма: $date.';
  }

  @override
  String actComplaint(String value) {
    return 'Обращение: $value.';
  }

  @override
  String actClientWords(String text) {
    return 'Со слов клиента: «$text».';
  }

  @override
  String get actNotSpecifiedM => 'не указан';

  @override
  String get actNotSpecifiedF => 'не указана';

  @override
  String get actExtraLock => 'Сведения о блокировке';

  @override
  String get actFindMyUnknown => 'Данные Find My / Apple ID не уточнены.';

  @override
  String get actFrfUnknown => 'Данные Google-аккаунта / FRP не уточнены.';

  @override
  String get actSectionInspection => '2. Осмотр при клиенте';

  @override
  String get actNoVisibleDamage =>
      'Видимых признаков вмешательства, влаги и повреждений не обнаружено.';

  @override
  String get actNoDeviations =>
      'По проверенным пунктам отклонений не выявлено.';

  @override
  String actUnchecked(String items) {
    return 'Не проверялись: $items.';
  }

  @override
  String get actSectionResults => '3. Результаты диагностики';

  @override
  String actFindings(String items) {
    return 'Выявлено: $items.';
  }

  @override
  String actMeasurements(String items) {
    return 'Измерения: $items.';
  }

  @override
  String get actNegativeOne => 'Ещё одна проверка — без отклонений.';

  @override
  String actNegativeMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count проверки',
      many: '$count проверок',
      few: '$count проверки',
      one: '$count проверка',
    );
    return 'Ещё $_temp0 — без отклонений.';
  }

  @override
  String actConfirmed(String value) {
    return 'Подтверждённая причина: $value.';
  }

  @override
  String actBasis(String value) {
    return 'Основание подтверждения: $value.';
  }

  @override
  String get actSectionConclusion => '4. Предварительное заключение и риски';

  @override
  String actLikelyCause(String name, int share, String score) {
    return 'Наиболее вероятная причина: $name; относительная оценка около $share% ($score).';
  }

  @override
  String actAlsoConsidered(String name, String score) {
    return 'Также рассматривается причина: $name ($score).';
  }

  @override
  String actNotEnoughData(int answered, int minimum) {
    return 'Для предварительного заключения недостаточно данных: отмечено $answered из $minimum необходимых проверок.';
  }

  @override
  String get actNoExtraRisks =>
      'Дополнительные риски по отмеченным пунктам не выявлены.';

  @override
  String get actSectionSignatures => '5. Подписи';

  @override
  String get actSignatures =>
      'Клиент: ____________________    Приёмщик: ____________________';

  @override
  String actSignatureDate(String date) {
    return 'Дата: $date.';
  }

  @override
  String get actWarningBattery =>
      'Обнаружено вздутие аккумулятора: не оставлять аппарат на зарядке; разборка связана с дополнительным риском.';

  @override
  String get actWarningMoisture =>
      'Зафиксированы признаки влаги: возможны скрытые повреждения; необходимость чистки и риск для сохранности данных следует обсудить с клиентом до вскрытия.';

  @override
  String get actFindingMoisture => 'Обнаружены следы влаги.';

  @override
  String get actFindingDrop => 'Зафиксированы признаки падения или удара.';

  @override
  String get actFindingPreviousRepair =>
      'Имеются сведения о предыдущем ремонте.';

  @override
  String get actFindingAfterUpdate =>
      'Неисправность появилась после обновления или сброса.';

  @override
  String get actFindingMoistureIndicator => 'Сработал индикатор влаги.';

  @override
  String get actFindingSwollen =>
      'Обнаружено вздутие аккумулятора или приподнятие дисплея.';

  @override
  String get actFindingDeformed => 'Обнаружена деформация рамы или корпуса.';

  @override
  String get actFindingOpened =>
      'Обнаружены следы вскрытия или неоригинальные детали.';

  @override
  String actFindingGeneric(String label) {
    return 'Отмечено: $label.';
  }

  @override
  String calibrationReason(int start, int current) {
    return 'частота в практике: старт $start% → с журналом $current%';
  }

  @override
  String calibrationReasonStart(int start) {
    return 'частота в практике: стартовая оценка $start%';
  }

  @override
  String aboutVersion(String version) {
    return 'Версия приложения: $version';
  }

  @override
  String get deviceRecoveryHint => 'Как войти в Recovery';

  @override
  String get deviceChipUnavailable => 'недоступно';

  @override
  String get deviceRowBatteryHealthCapacity =>
      'Состояние батареи (макс. ёмкость)';

  @override
  String get deviceRestrictedAndroid => 'ограничено Android 10+';

  @override
  String deviceUnavailableGroup(int count) {
    return 'Недоступно ($count)';
  }

  @override
  String get deviceChipEstimated => '≈ оценка';

  @override
  String get deviceChipError => 'ошибка чтения';

  @override
  String get deviceRetry => 'Повторить';

  @override
  String get deviceCopy => 'Копировать';

  @override
  String get deviceCopied => 'Скопировано';

  @override
  String get deviceGroupGeneral => 'Общее';

  @override
  String get deviceGroupBattery => 'Батарея';

  @override
  String get deviceGroupMemory => 'Память и сеть';

  @override
  String get deviceRowVoltage => 'Напряжение';

  @override
  String get deviceRowCurrent => 'Ток';

  @override
  String get deviceRowDesignCapacity => 'Паспортная ёмкость';

  @override
  String get deviceRowWear => 'Износ';

  @override
  String get deviceRowTemperature => 'Температура';

  @override
  String get deviceRowImei => 'IMEI';

  @override
  String get deviceRowMeid => 'MEID';

  @override
  String get deviceRowWifiMac => 'MAC Wi-Fi';

  @override
  String get deviceRowBtMac => 'MAC Bluetooth';

  @override
  String get deviceRefresh => 'Обновить';

  @override
  String get deviceExportJson => 'Экспорт в JSON';

  @override
  String get deviceReferenceValue => 'справочное значение';

  @override
  String get deviceRingCharge => 'текущий заряд АКБ';

  @override
  String get probeLabelInstalled => 'Зонд установлен';

  @override
  String get probeLabelNotInstalled => 'Зонд не установлен';

  @override
  String get probeLabelRemoved => 'Зонд удалён';

  @override
  String get probeLabelMaybeLeft =>
      'Зонд мог остаться — удалится при следующем подключении';

  @override
  String get probeRemoveButton => 'Удалить зонд с устройства';

  @override
  String get probeRemoving => 'Удаление…';

  @override
  String get probeRemoveFailed => 'Не удалось удалить зонд';

  @override
  String probeRemoveManual(String command) {
    return 'Выполните вручную: $command';
  }

  @override
  String get probeInstallDisabled =>
      'Установка зонда запрещена на устройстве — включите «Установка через USB» в настройках разработчика (Xiaomi/Honor)';

  @override
  String get probeUnauthorized =>
      'Устройство не авторизовано для ADB — подтвердите отладку на телефоне';

  @override
  String get probeTargetSdkRejected =>
      'Устройство отклонило установку зонда (targetSdk)';

  @override
  String get probeDeviceOffline =>
      'Устройство отключилось во время работы зонда';

  @override
  String get probeDowngrade => 'Устройство отклонило обновление зонда (версия)';

  @override
  String get probeInstallFailed =>
      'Установка зонда не удалась — подробности в журнале';

  @override
  String get probeNoResult => 'Зонд не вернул данные';

  @override
  String get probeUnavailable => 'Зонд недоступен (adb не найден)';

  @override
  String get probeApkMissing => 'APK зонда отсутствует в сборке';

  @override
  String get supportTitle => 'Поддержать проект';

  @override
  String get supportHint =>
      'Если приложение сэкономило вам время, можно поддержать его разработку на Boosty. Кнопка открывает страницу поддержки в браузере.';

  @override
  String get supportBoostyButton => 'Поддержать на Boosty';

  @override
  String get supportOpenFailed =>
      'Не удалось открыть ссылку. Проверьте, что доступен браузер, и попробуйте снова.';

  @override
  String get bottomBarCollapse => 'Свернуть нижнюю панель';

  @override
  String get bottomBarExpand => 'Развернуть нижнюю панель';

  @override
  String get bottomBarHandleHint =>
      'Потяните панель вниз, чтобы свернуть, или вверх, чтобы развернуть. Двойное касание переключает панель.';

  @override
  String deviceHeaderConnected(int count) {
    return 'Подключено устройств: $count';
  }

  @override
  String get deviceNamePending => 'Определение модели…';

  @override
  String get deviceStatusLoading => 'Получение данных…';

  @override
  String get deviceStatusReady => 'Данные получены';

  @override
  String get deviceStatusProbeMissing => 'Зонд не установлен';

  @override
  String get deviceStatusDisconnected => 'Устройство отключилось';

  @override
  String get deviceStatusError => 'Не удалось получить данные';

  @override
  String get deviceUpdatedJustNow => 'обновлено только что';

  @override
  String deviceUpdatedAgo(int count) {
    return 'обновлено $count с назад';
  }

  @override
  String get deviceUnknownValue => 'н/д';

  @override
  String get deviceStatusStale => 'данные устарели';

  @override
  String get journalSearchHintShort => 'Поиск по модели…';

  @override
  String get androidDoctorButton => 'Диагностика Android';

  @override
  String get androidDoctorTitle => 'Диагностика и исправление Android';

  @override
  String get androidDoctorRunning => 'Проверка подключения…';

  @override
  String get androidDoctorAutoFix => 'Исправить автоматически';

  @override
  String get androidDoctorRepairServer => 'Перезапустить ADB-сервер';

  @override
  String get androidDoctorReconnect => 'Запросить авторизацию';

  @override
  String get androidDoctorRestartUsb => 'Перезапустить USB-интерфейс';

  @override
  String get androidDoctorRestartUsbAdmin => 'Перезапустить USB (админ)';

  @override
  String get androidDoctorDeviceManager => 'Диспетчер устройств';

  @override
  String get androidDoctorCopyReport => 'Копировать отчёт';

  @override
  String get androidDoctorCopied => 'Отчёт скопирован (серийники скрыты).';

  @override
  String get androidDoctorRefresh => 'Проверить снова';

  @override
  String get androidDoctorActionOk =>
      'Действие выполнено — состояние подключения обновлено.';

  @override
  String get androidDoctorActionFailed =>
      'Автоматически исправить не удалось — смотрите статус ниже и шаги вручную.';

  @override
  String get androidDoctorNeedsAdmin =>
      'Для перезапуска USB-устройства Windows требует права администратора. Нажмите «Перезапустить USB (админ)» и подтвердите окно UAC.';

  @override
  String get androidDoctorLabelAdb => 'Файл adb.exe';

  @override
  String get androidDoctorLabelServer => 'ADB-сервер на ПК';

  @override
  String get androidDoctorServerOk => 'работает';

  @override
  String get androidDoctorServerDown => 'не отвечает или не запущен';

  @override
  String get androidDoctorLabelUsb => 'Перечисление USB в Windows';

  @override
  String get androidDoctorUsbOk => 'доступно';

  @override
  String get androidDoctorUsbFailed => 'ошибка чтения PnP (WMI/реестр)';

  @override
  String get androidDoctorLabelDevices => 'Устройства в adb';

  @override
  String get androidDoctorProblemCodePrefix => 'Код ошибки Windows';

  @override
  String get androidFindingAdbMissingTitle => 'Не найден adb.exe';

  @override
  String get androidFindingAdbMissingBody =>
      'Встроенный инструмент не найден в папке bin рядом с программой и не найден в PATH/ANDROID_HOME. Переустановите приложение или установите Android platform-tools.';

  @override
  String get androidFindingServerRemoteHostBlockedTitle =>
      'ADB-сервер заблокирован настройкой окружения';

  @override
  String get androidFindingServerRemoteHostBlockedBody =>
      'Переменная ADB_SERVER_SOCKET задаёт tcp-адрес — adb считает сервер удалённым и отказывается запускать локальный демон («cannot start server on remote host»). Исправление запускает демон с очищенной переменной.';

  @override
  String get androidFindingServerNotRunningTitle =>
      'ADB-сервер на компьютере не работает';

  @override
  String get androidFindingServerNotRunningBody =>
      'Клиенту не удаётся подключиться к 127.0.0.1:5037, поэтому Android-устройства не передаются приложению. «Исправить автоматически» или «Перезапустить ADB-сервер» запустит встроенный демон и переподключит мониторинг.';

  @override
  String get androidFindingServerVersionMismatchTitle =>
      'Конфликт версий ADB-серверов';

  @override
  String get androidFindingServerVersionMismatchBody =>
      'Порт 5037 занят другим adb.exe другой версии (сторонняя программа, эмулятор или Android SDK). Нажмите «Перезапустить ADB-сервер», чтобы перейти на встроенный adb, и закройте сторонние программы, перехватывающие ADB (HiSuite, scrcpy, эмуляторы).';

  @override
  String get androidFindingUsbEnumerationFailedTitle =>
      'Не удалось получить список USB-устройств';

  @override
  String get androidFindingUsbEnumerationFailedBody =>
      'Windows не вернула данные PnP-перечисления (сбой WMI/реестра или превышено время ожидания). Нажмите «Проверить снова» или откройте «Диспетчер устройств».';

  @override
  String get androidFindingUsbDriverProblemTitle =>
      'Проблема с USB-драйвером Android / ADB';

  @override
  String get androidFindingUsbDriverProblemBody =>
      'Интерфейс Android или ADB сообщает об ошибке драйвера (код 28 — драйвер не установлен, код 43 — сбой устройства, код 10 — не запускается). Попробуйте перезапустить USB-интерфейс, сменить порт/кабель, а в «Диспетчере устройств» вручную выбрать драйвер «Android ADB Interface» (WinUSB).';

  @override
  String get androidFindingUnauthorizedTitle =>
      'Подтвердите отладку на экране телефона';

  @override
  String get androidFindingUnauthorizedBody =>
      'Телефон подключён и виден ADB, но не доверяет ключу этого ПК. Разблокируйте телефон и нажмите «Разрешить» в окне «Разрешить отладку по USB?» (отметьте «Всегда разрешать с этого компьютера»). Если окна нет — нажмите «Запросить авторизацию» и проверьте шаги ниже.';

  @override
  String get androidFindingOfflineTitle => 'Телефон в состоянии offline';

  @override
  String get androidFindingOfflineBody =>
      'Соединение adb зависло (часто после переключения USB-режима, сна телефона или перезагрузки). Нажмите «Исправить автоматически» или «Перезапустить ADB-сервер», затем при необходимости переподключите кабель.';

  @override
  String get androidFindingDebuggingDisabledTitle =>
      'Телефон виден на USB, но ADB его не показывает';

  @override
  String get androidFindingDebuggingDisabledBody =>
      'Возможные причины: выключена «Отладка по USB», стоит режим «Только зарядка» или Windows не подхватила драйвер ADB-интерфейса. Включите отладку, выберите «Передача файлов (MTP)» в шторке USB и проверьте «Диспетчер устройств».';

  @override
  String get androidFindingNoPhoneOnUsbTitle =>
      'Телефон не определяется на шине USB';

  @override
  String get androidFindingNoPhoneOnUsbBody =>
      'Проверьте, что кабель передаёт данные (многие кабели — только зарядка), вставьте его напрямую в USB-порт без хаба (лучше USB 2.0), откройте на телефоне уведомление USB и выберите «Передача файлов / MTP». Для полной диагностики затем включите «Отладку по USB».';

  @override
  String get androidFindingHealthyTitle => 'Android подключён и авторизован';

  @override
  String get androidFindingHealthyBody =>
      'ADB-сервер работает, устройство отвечает в штатном состоянии. Исправление не требуется — можно закрыть панель.';

  @override
  String get androidDoctorManualTitle =>
      'Инструкция: как включить и подтвердить отладку';

  @override
  String get androidDoctorManualSteps =>
      '1. На телефоне откройте «Настройки → О телефоне» и 7 раз нажмите «Номер сборки» (для Honor/MagicOS: «О телефоне → Номер сборки»), чтобы включить режим разработчика.\n2. Откройте «Настройки → Система и обновления → Для разработчиков» (на части прошивок: «Система → Для разработчиков»).\n3. Включите переключатель «Отладка по USB». Если там есть «Отладка по USB (настройки безопасности)» — для чтения статистики достаточно обычной отладки.\n4. Не закрывая этот экран, нажмите в приложении «Запросить авторизацию» и сразу смотрите на экран телефона: появится окно «Разрешить отладку по USB?». Отметьте «Всегда разрешать с этого компьютера» и нажмите «ОК».\n5. Если окно не появляется: в меню «Для разработчиков» нажмите «Отозвать разрешения отладки по USB», переключите «Отладку по USB» выкл/вкл и отключите/подключите кабель.\n6. На телефоне в уведомлении USB (по умолчанию «Зарядка через USB») выберите режим «Передача файлов / MTP» или «Передача фото (PTP)». На Honor/MagicOS отладка также может не запускаться, пока активен режим только HDB/HiSuite — выключите «Разрешить HDB» в настройках безопасности, если он перехватывает USB.\n7. Попробуйте другой кабель или порт USB 2.0 на задней панели ПК (без USB-хаба), разблокированный экран телефона и отключённый режим питания «Экономия энергии».';

  @override
  String get androidDoctorDriverSteps =>
      'Как проверить драйвер ADB в Windows вручную:\n1. Откройте «Диспетчер устройств» кнопкой ниже и разделы «Другие устройства» и «Переносные устройства».\n2. Если у телефона стоит восклицательный знак или «Неизвестное USB-устройство» — кликните правой кнопкой → «Обновить драйвер» → «Найти драйверы вручную» → «Выбрать драйвер из списка» → «Android Device» → «Android ADB Interface».\n3. Если «Android ADB Interface» в списке нет, установите Google USB Driver (пакет platform-tools / usb_driver) или драйвер производителя телефона, затем повторите проверку кнопкой «Проверить снова».';

  @override
  String get monitorCpuTitle => 'Процессор (CPU)';

  @override
  String get monitorCoresTitle => 'Ядра';

  @override
  String get monitorRamTitle => 'ОЗУ';

  @override
  String get monitorRamBatteryTitle => 'Память и батарея';

  @override
  String get monitorWindowLabel => '60 с';

  @override
  String get monitorCollecting => 'Сбор данных с устройства…';

  @override
  String get monitorBatteryCharging => 'Заряжается';

  @override
  String get monitorBatteryDischarging => 'Разряд';

  @override
  String get monitorBatteryFull => 'Заряжено';

  @override
  String get monitorFreqUnit => 'МГц';

  @override
  String get monitorToggleButton => 'Мониторинг устройства';

  @override
  String get androidFindingUsbAdbSilentTitle =>
      'USB ADB-интерфейс есть, но adb не может его открыть';

  @override
  String get androidFindingUsbAdbSilentBody =>
      'Windows видит ADB Interface с рабочим драйвером, однако adb-серверу закрыт доступ к устройству (ошибка доступа к USB-дескриптору). Чаще всего интерфейс удерживает служба VMware USB Arbitrator / «Связь с телефоном» или порт завис после сна ПК. Нажмите «Перезапустить USB (админ)» и подтвердите UAC — либо физически переподключите кабель в другой порт USB на ПК. Затем на разблокированном телефоне проверьте, что «Отладка по USB» включена.';

  @override
  String get androidDoctorProgressDone =>
      'Выполнение шагов завершено — результат ниже';

  @override
  String get androidDoctorFixedSuccess =>
      'Готово: телефон определён и авторизован — данные загружаются в карточку устройства.';

  @override
  String get doctorStepStateDone => 'выполнено';

  @override
  String get doctorStepStateFailed => 'ошибка шага';

  @override
  String get doctorStepStateRunning => 'выполняется…';

  @override
  String get doctorStepDiagnose =>
      'Проверка состояния ADB и USB перед выбором действия';

  @override
  String get doctorStepKillServer => 'Остановка предыдущего ADB-сервера';

  @override
  String get doctorStepStartServer =>
      'Запуск локального ADB-сервера с чистым окружением';

  @override
  String get doctorStepWaitDevices =>
      'Проверка списка устройств через adb devices';

  @override
  String get doctorStepReconnectTrack =>
      'Переподключение живого мониторинга устройств приложения';

  @override
  String get doctorStepSendReconnect =>
      'Отправка телефону запроса повторного подключения (adb reconnect)';

  @override
  String get doctorStepRestartUsb =>
      'Перезапуск USB ADB-интерфейса в Windows (pnputil)';

  @override
  String get doctorStepWaitUsb =>
      'Ожидание повторного появления USB-интерфейса в Windows';

  @override
  String get doctorStepVerify =>
      'Итоговая проверка: видит ли приложение и ADB телефон';

  @override
  String get monitorStartButton => 'Начать мониторинг';

  @override
  String get monitorStopButton => 'Остановить мониторинг';

  @override
  String get monitorStoppedNote => 'Мониторинг остановлен';

  @override
  String get monitorIntervalLabel => 'Интервал';

  @override
  String get monitorSecShort => 'с';

  @override
  String get monitorGpuTitle => 'GPU';

  @override
  String get monitorGpuUnavailable =>
      'Узел GPU найден, но не публикует счётчики нагрузки (на этой прошивке данные о загрузке GPU для shell недоступны).';

  @override
  String get monitorSensorsTitle => 'Температуры';

  @override
  String get monitorSensorColumn => 'Сенсор';

  @override
  String get monitorTempColumn => 'Температура';

  @override
  String get monitorTempsEmpty => 'Температуры недоступны';

  @override
  String get monitorProcessesTitle => 'Топ процессов';

  @override
  String get monitorProcessesEmpty => 'Список процессов пока недоступен';

  @override
  String get monitorProcessNameHeader => 'Процесс';

  @override
  String get monitorProcessMemHeader => 'ОЗУ %';
}
