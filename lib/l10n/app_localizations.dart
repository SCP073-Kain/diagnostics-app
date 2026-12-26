import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In ru, this message translates to:
  /// **'Диагностика'**
  String get appTitle;

  /// No description provided for @tabIntake.
  ///
  /// In ru, this message translates to:
  /// **'Приёмка'**
  String get tabIntake;

  /// No description provided for @tabJournal.
  ///
  /// In ru, this message translates to:
  /// **'Журнал'**
  String get tabJournal;

  /// No description provided for @tabStatistics.
  ///
  /// In ru, this message translates to:
  /// **'Статистика'**
  String get tabStatistics;

  /// No description provided for @tabAbout.
  ///
  /// In ru, this message translates to:
  /// **'О тестере'**
  String get tabAbout;

  /// No description provided for @tabDevice.
  ///
  /// In ru, this message translates to:
  /// **'Устройство'**
  String get tabDevice;

  /// No description provided for @menuLabel.
  ///
  /// In ru, this message translates to:
  /// **'Меню'**
  String get menuLabel;

  /// No description provided for @menuCollapse.
  ///
  /// In ru, this message translates to:
  /// **'Свернуть меню'**
  String get menuCollapse;

  /// No description provided for @menuExpand.
  ///
  /// In ru, this message translates to:
  /// **'Развернуть меню'**
  String get menuExpand;

  /// No description provided for @deviceHeaderSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Подключите устройство'**
  String get deviceHeaderSubtitle;

  /// No description provided for @deviceSectionTitle.
  ///
  /// In ru, this message translates to:
  /// **'Информация об устройствах'**
  String get deviceSectionTitle;

  /// No description provided for @deviceFirmwareSectionTitle.
  ///
  /// In ru, this message translates to:
  /// **'Прошивка'**
  String get deviceFirmwareSectionTitle;

  /// No description provided for @deviceSegmentInfo.
  ///
  /// In ru, this message translates to:
  /// **'Информация'**
  String get deviceSegmentInfo;

  /// No description provided for @deviceSegmentFirmware.
  ///
  /// In ru, this message translates to:
  /// **'Прошивка'**
  String get deviceSegmentFirmware;

  /// No description provided for @deviceEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Устройство не подключено'**
  String get deviceEmptyTitle;

  /// No description provided for @deviceEmptyBody.
  ///
  /// In ru, this message translates to:
  /// **'Подключите Android или iPhone по USB — информация появится здесь автоматически.'**
  String get deviceEmptyBody;

  /// No description provided for @deviceFirmwareEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Прошивка доступна только для iPhone'**
  String get deviceFirmwareEmptyTitle;

  /// No description provided for @deviceFirmwareEmptyBody.
  ///
  /// In ru, this message translates to:
  /// **'Подключите iPhone по USB. Для Android-устройств этот раздел недоступен.'**
  String get deviceFirmwareEmptyBody;

  /// No description provided for @deviceUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'недоступно'**
  String get deviceUnavailable;

  /// No description provided for @devicePlatformAndroid.
  ///
  /// In ru, this message translates to:
  /// **'Android'**
  String get devicePlatformAndroid;

  /// No description provided for @devicePlatformIos.
  ///
  /// In ru, this message translates to:
  /// **'iPhone'**
  String get devicePlatformIos;

  /// No description provided for @devicePlatformUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Неизвестное устройство'**
  String get devicePlatformUnknown;

  /// No description provided for @deviceModeNormal.
  ///
  /// In ru, this message translates to:
  /// **'Обычный режим'**
  String get deviceModeNormal;

  /// No description provided for @deviceModeRecovery.
  ///
  /// In ru, this message translates to:
  /// **'Recovery'**
  String get deviceModeRecovery;

  /// No description provided for @deviceModeDfu.
  ///
  /// In ru, this message translates to:
  /// **'DFU'**
  String get deviceModeDfu;

  /// No description provided for @deviceRowModel.
  ///
  /// In ru, this message translates to:
  /// **'Модель'**
  String get deviceRowModel;

  /// No description provided for @deviceRowManufacturer.
  ///
  /// In ru, this message translates to:
  /// **'Производитель'**
  String get deviceRowManufacturer;

  /// No description provided for @deviceRowOs.
  ///
  /// In ru, this message translates to:
  /// **'Версия ОС'**
  String get deviceRowOs;

  /// No description provided for @deviceRowId.
  ///
  /// In ru, this message translates to:
  /// **'Идентификатор'**
  String get deviceRowId;

  /// No description provided for @deviceRowConnection.
  ///
  /// In ru, this message translates to:
  /// **'Подключение'**
  String get deviceRowConnection;

  /// No description provided for @deviceStateRow.
  ///
  /// In ru, this message translates to:
  /// **'Состояние adb'**
  String get deviceStateRow;

  /// No description provided for @deviceRowBattery.
  ///
  /// In ru, this message translates to:
  /// **'Батарея'**
  String get deviceRowBattery;

  /// No description provided for @deviceRowCharging.
  ///
  /// In ru, this message translates to:
  /// **'Зарядка'**
  String get deviceRowCharging;

  /// No description provided for @deviceRowCycles.
  ///
  /// In ru, this message translates to:
  /// **'Циклы'**
  String get deviceRowCycles;

  /// No description provided for @deviceRowCapacity.
  ///
  /// In ru, this message translates to:
  /// **'Текущий заряд'**
  String get deviceRowCapacity;

  /// No description provided for @deviceRowRam.
  ///
  /// In ru, this message translates to:
  /// **'ОЗУ'**
  String get deviceRowRam;

  /// No description provided for @deviceRowStorage.
  ///
  /// In ru, this message translates to:
  /// **'Хранилище'**
  String get deviceRowStorage;

  /// No description provided for @deviceRowWifi.
  ///
  /// In ru, this message translates to:
  /// **'Wi-Fi'**
  String get deviceRowWifi;

  /// No description provided for @deviceRowUptime.
  ///
  /// In ru, this message translates to:
  /// **'Аптайм'**
  String get deviceRowUptime;

  /// No description provided for @deviceConnectionUsb.
  ///
  /// In ru, this message translates to:
  /// **'USB'**
  String get deviceConnectionUsb;

  /// No description provided for @deviceConnectionWifi.
  ///
  /// In ru, this message translates to:
  /// **'Wi-Fi'**
  String get deviceConnectionWifi;

  /// No description provided for @deviceChargingViaPower.
  ///
  /// In ru, this message translates to:
  /// **'от источника питания'**
  String get deviceChargingViaPower;

  /// No description provided for @deviceChargeCharging.
  ///
  /// In ru, this message translates to:
  /// **'заряжается'**
  String get deviceChargeCharging;

  /// No description provided for @deviceChargeDischarging.
  ///
  /// In ru, this message translates to:
  /// **'разряжается'**
  String get deviceChargeDischarging;

  /// No description provided for @deviceChargeFull.
  ///
  /// In ru, this message translates to:
  /// **'заряжен'**
  String get deviceChargeFull;

  /// No description provided for @deviceChargeNotCharging.
  ///
  /// In ru, this message translates to:
  /// **'не заряжается'**
  String get deviceChargeNotCharging;

  /// No description provided for @deviceChargeUnknown.
  ///
  /// In ru, this message translates to:
  /// **'неизвестно'**
  String get deviceChargeUnknown;

  /// No description provided for @deviceHealthGood.
  ///
  /// In ru, this message translates to:
  /// **'исправна'**
  String get deviceHealthGood;

  /// No description provided for @deviceHealthOverheat.
  ///
  /// In ru, this message translates to:
  /// **'перегрев'**
  String get deviceHealthOverheat;

  /// No description provided for @deviceHealthDead.
  ///
  /// In ru, this message translates to:
  /// **'изношена'**
  String get deviceHealthDead;

  /// No description provided for @deviceHealthOvervoltage.
  ///
  /// In ru, this message translates to:
  /// **'перенапряжение'**
  String get deviceHealthOvervoltage;

  /// No description provided for @deviceHealthFailure.
  ///
  /// In ru, this message translates to:
  /// **'сбой'**
  String get deviceHealthFailure;

  /// No description provided for @deviceHealthCold.
  ///
  /// In ru, this message translates to:
  /// **'переохлаждение'**
  String get deviceHealthCold;

  /// No description provided for @deviceHealthUnknown.
  ///
  /// In ru, this message translates to:
  /// **'состояние неизвестно'**
  String get deviceHealthUnknown;

  /// No description provided for @deviceFreePrefix.
  ///
  /// In ru, this message translates to:
  /// **'свободно'**
  String get deviceFreePrefix;

  /// No description provided for @deviceUnitGb.
  ///
  /// In ru, this message translates to:
  /// **'ГБ'**
  String get deviceUnitGb;

  /// No description provided for @deviceUnitMb.
  ///
  /// In ru, this message translates to:
  /// **'МБ'**
  String get deviceUnitMb;

  /// No description provided for @deviceUnitMah.
  ///
  /// In ru, this message translates to:
  /// **'мА·ч'**
  String get deviceUnitMah;

  /// No description provided for @deviceWifiOff.
  ///
  /// In ru, this message translates to:
  /// **'отключён'**
  String get deviceWifiOff;

  /// No description provided for @deviceUptimeFormat.
  ///
  /// In ru, this message translates to:
  /// **'{hours} ч {minutes} мин'**
  String deviceUptimeFormat(int hours, int minutes);

  /// No description provided for @deviceIssueUnauthorized.
  ///
  /// In ru, this message translates to:
  /// **'Подтвердите отладку по USB на экране телефона.'**
  String get deviceIssueUnauthorized;

  /// No description provided for @deviceIssueNoPermissions.
  ///
  /// In ru, this message translates to:
  /// **'Linux не даёт доступ к устройству: добавьте udev-правила для adb (см. документацию Android platform-tools).'**
  String get deviceIssueNoPermissions;

  /// No description provided for @deviceIssueDebuggingDisabled.
  ///
  /// In ru, this message translates to:
  /// **'Включите отладку по USB в настройках разработчика телефона.'**
  String get deviceIssueDebuggingDisabled;

  /// No description provided for @deviceIssueTrust.
  ///
  /// In ru, this message translates to:
  /// **'Нажмите «Доверять» на iPhone и разблокируйте его.'**
  String get deviceIssueTrust;

  /// No description provided for @deviceIssueToolsMissing.
  ///
  /// In ru, this message translates to:
  /// **'ADB не найден: установите Android platform-tools или проверьте PATH.'**
  String get deviceIssueToolsMissing;

  /// No description provided for @deviceReasonAdbNotFound.
  ///
  /// In ru, this message translates to:
  /// **'adb не найден в приложении'**
  String get deviceReasonAdbNotFound;

  /// No description provided for @deviceReasonNotAuthorized.
  ///
  /// In ru, this message translates to:
  /// **'нет авторизации отладки'**
  String get deviceReasonNotAuthorized;

  /// No description provided for @deviceReasonOffline.
  ///
  /// In ru, this message translates to:
  /// **'устройство не в сети'**
  String get deviceReasonOffline;

  /// No description provided for @deviceReasonTimeout.
  ///
  /// In ru, this message translates to:
  /// **'превышено время ожидания'**
  String get deviceReasonTimeout;

  /// No description provided for @deviceReasonCommandFailed.
  ///
  /// In ru, this message translates to:
  /// **'команда завершилась с ошибкой'**
  String get deviceReasonCommandFailed;

  /// No description provided for @deviceReasonNotSupported.
  ///
  /// In ru, this message translates to:
  /// **'устройство не отдаёт эти данные'**
  String get deviceReasonNotSupported;

  /// No description provided for @deviceReasonShellUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'не удалось запустить adb'**
  String get deviceReasonShellUnavailable;

  /// No description provided for @deviceExportDiagnostics.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт диагностики'**
  String get deviceExportDiagnostics;

  /// No description provided for @deviceFirmwareNormal.
  ///
  /// In ru, this message translates to:
  /// **'{device} подключён в обычном режиме. Восстановление прошивки появится в следующем обновлении приложения.'**
  String deviceFirmwareNormal(String device);

  /// No description provided for @deviceFirmwareRecovery.
  ///
  /// In ru, this message translates to:
  /// **'{device} в режиме Recovery. Прошивка и восстановление станут доступны в следующем обновлении приложения.'**
  String deviceFirmwareRecovery(String device);

  /// No description provided for @deviceFirmwareDfu.
  ///
  /// In ru, this message translates to:
  /// **'{device} в режиме DFU. Прошивка и восстановление станут доступны в следующем обновлении приложения.'**
  String deviceFirmwareDfu(String device);

  /// No description provided for @restoreQueryVersion.
  ///
  /// In ru, this message translates to:
  /// **'Запросить версию, подписанную Apple'**
  String get restoreQueryVersion;

  /// No description provided for @restoreLegalNote.
  ///
  /// In ru, this message translates to:
  /// **'Кастомные прошивки и pwned DFU вне объёма приложения. Activation Lock и пароль не обходятся — приложение только информирует о них.'**
  String get restoreLegalNote;

  /// No description provided for @restoreChecking.
  ///
  /// In ru, this message translates to:
  /// **'Запрашиваю подписанную версию…'**
  String get restoreChecking;

  /// No description provided for @restoreLatestLabel.
  ///
  /// In ru, this message translates to:
  /// **'Подписанная версия'**
  String get restoreLatestLabel;

  /// No description provided for @restoreSourceTitle.
  ///
  /// In ru, this message translates to:
  /// **'Источник прошивки'**
  String get restoreSourceTitle;

  /// No description provided for @restoreSourceDownload.
  ///
  /// In ru, this message translates to:
  /// **'Скачать с серверов Apple'**
  String get restoreSourceDownload;

  /// No description provided for @restoreSourceLocal.
  ///
  /// In ru, this message translates to:
  /// **'Локальный IPSW'**
  String get restoreSourceLocal;

  /// No description provided for @restoreModeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Режим восстановления'**
  String get restoreModeTitle;

  /// No description provided for @restoreModeUpdate.
  ///
  /// In ru, this message translates to:
  /// **'Обновить (данные сохраняются)'**
  String get restoreModeUpdate;

  /// No description provided for @restoreModeErase.
  ///
  /// In ru, this message translates to:
  /// **'Стереть и восстановить'**
  String get restoreModeErase;

  /// No description provided for @restoreModeEraseWarning.
  ///
  /// In ru, this message translates to:
  /// **'Стирание удалит ВСЕ данные устройства безвозвратно.'**
  String get restoreModeEraseWarning;

  /// No description provided for @restoreModeUpdateNote.
  ///
  /// In ru, this message translates to:
  /// **'Обновление сохраняет данные пользователя. Только версии, подписанные Apple; интернет обязателен.'**
  String get restoreModeUpdateNote;

  /// No description provided for @restoreEraseConfirmTitle.
  ///
  /// In ru, this message translates to:
  /// **'Стереть устройство?'**
  String get restoreEraseConfirmTitle;

  /// No description provided for @restoreEraseConfirmBody.
  ///
  /// In ru, this message translates to:
  /// **'Все данные на {device} будут удалены безвозвратно. Activation Lock и пароль не обходятся — они остаются.'**
  String restoreEraseConfirmBody(String device);

  /// No description provided for @restoreEraseConfirmAction.
  ///
  /// In ru, this message translates to:
  /// **'Стереть и восстановить'**
  String get restoreEraseConfirmAction;

  /// No description provided for @restoreActionStart.
  ///
  /// In ru, this message translates to:
  /// **'Начать восстановление'**
  String get restoreActionStart;

  /// No description provided for @restoreActionCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get restoreActionCancel;

  /// No description provided for @restoreCancelDisabled.
  ///
  /// In ru, this message translates to:
  /// **'Отмена недоступна: идёт запись в устройство'**
  String get restoreCancelDisabled;

  /// No description provided for @restoreCriticalBanner.
  ///
  /// In ru, this message translates to:
  /// **'Не закрывайте приложение и не отключайте устройство — идёт критический этап восстановления.'**
  String get restoreCriticalBanner;

  /// No description provided for @restoreCriticalTitle.
  ///
  /// In ru, this message translates to:
  /// **'Идёт критический этап'**
  String get restoreCriticalTitle;

  /// No description provided for @restoreCriticalBody.
  ///
  /// In ru, this message translates to:
  /// **'Прервать сейчас нельзя — устройство может не загрузиться. Подождите завершения этапа.'**
  String get restoreCriticalBody;

  /// No description provided for @restoreCriticalStay.
  ///
  /// In ru, this message translates to:
  /// **'Остаться в приложении'**
  String get restoreCriticalStay;

  /// No description provided for @restoreStagePreparing.
  ///
  /// In ru, this message translates to:
  /// **'Подготовка…'**
  String get restoreStagePreparing;

  /// No description provided for @restoreStageDownloading.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка прошивки…'**
  String get restoreStageDownloading;

  /// No description provided for @restoreStageVerifying.
  ///
  /// In ru, this message translates to:
  /// **'Проверка целостности…'**
  String get restoreStageVerifying;

  /// No description provided for @restoreStageEnteringRecovery.
  ///
  /// In ru, this message translates to:
  /// **'Ожидание перевода в Recovery…'**
  String get restoreStageEnteringRecovery;

  /// No description provided for @restoreStageExtracting.
  ///
  /// In ru, this message translates to:
  /// **'Распаковка образа…'**
  String get restoreStageExtracting;

  /// No description provided for @restoreStageRestoring.
  ///
  /// In ru, this message translates to:
  /// **'Запись образа в устройство…'**
  String get restoreStageRestoring;

  /// No description provided for @restoreStageUpdatingBaseband.
  ///
  /// In ru, this message translates to:
  /// **'Обновление модема…'**
  String get restoreStageUpdatingBaseband;

  /// No description provided for @restoreStageFinishing.
  ///
  /// In ru, this message translates to:
  /// **'Завершение…'**
  String get restoreStageFinishing;

  /// No description provided for @restoreLog.
  ///
  /// In ru, this message translates to:
  /// **'Журнал восстановления'**
  String get restoreLog;

  /// No description provided for @restoreDoneTitle.
  ///
  /// In ru, this message translates to:
  /// **'Восстановление завершено'**
  String get restoreDoneTitle;

  /// No description provided for @restoreDoneBody.
  ///
  /// In ru, this message translates to:
  /// **'Устройство перезагрузится. После настройки проверьте активацию: Activation Lock остаётся на устройстве (обход не выполнялся).'**
  String get restoreDoneBody;

  /// No description provided for @restoreCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Восстановление отменено на безопасном этапе — устройство не пострадало.'**
  String get restoreCancelled;

  /// No description provided for @restoreErrorSigningRefused.
  ///
  /// In ru, this message translates to:
  /// **'Apple больше не подписывает эту версию — восстановите последнюю подписанную.'**
  String get restoreErrorSigningRefused;

  /// No description provided for @restoreErrorUsbLost.
  ///
  /// In ru, this message translates to:
  /// **'Соединение с устройством потеряно: замените кабель/порт, переведите iPhone в Recovery и повторите.'**
  String get restoreErrorUsbLost;

  /// No description provided for @restoreErrorNetwork.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка сети при загрузке прошивки — проверьте интернет и повторите.'**
  String get restoreErrorNetwork;

  /// No description provided for @restoreErrorDeviceNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Устройство не найдено: подключите iPhone и переведите его в Recovery.'**
  String get restoreErrorDeviceNotFound;

  /// No description provided for @restoreErrorGeneric.
  ///
  /// In ru, this message translates to:
  /// **'Восстановление завершилось ошибкой — детали в журнале восстановления.'**
  String get restoreErrorGeneric;

  /// No description provided for @restoreRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get restoreRetry;

  /// No description provided for @restoreNormalModeIntro.
  ///
  /// In ru, this message translates to:
  /// **'Прошивка доступна из режима Recovery или DFU. Переведите iPhone в Recovery и вернитесь в этот раздел.'**
  String get restoreNormalModeIntro;

  /// No description provided for @restoreNormalModeSteps.
  ///
  /// In ru, this message translates to:
  /// **'Как войти в Recovery (Face ID): подключите кабель → нажмите и отпустите «громкость +», затем «громкость −» → удерживайте боковую кнопку до экрана Recovery. Модели с кнопкой Home: удерживайте «Домой» + боковую кнопку.'**
  String get restoreNormalModeSteps;

  /// No description provided for @themeLight.
  ///
  /// In ru, this message translates to:
  /// **'Светлая тема'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In ru, this message translates to:
  /// **'Тёмная тема'**
  String get themeDark;

  /// No description provided for @customizationTitle.
  ///
  /// In ru, this message translates to:
  /// **'Кастомизация'**
  String get customizationTitle;

  /// No description provided for @customizationSummary.
  ///
  /// In ru, this message translates to:
  /// **'Тема: {theme} · Акцент: {accent} · Стекло: {glass}'**
  String customizationSummary(String theme, String accent, String glass);

  /// No description provided for @themeNameLight.
  ///
  /// In ru, this message translates to:
  /// **'Светлая'**
  String get themeNameLight;

  /// No description provided for @themeNameDark.
  ///
  /// In ru, this message translates to:
  /// **'Тёмная'**
  String get themeNameDark;

  /// No description provided for @customizationThemeGroup.
  ///
  /// In ru, this message translates to:
  /// **'Тема'**
  String get customizationThemeGroup;

  /// No description provided for @customizationThemeSystem.
  ///
  /// In ru, this message translates to:
  /// **'Система'**
  String get customizationThemeSystem;

  /// No description provided for @customizationThemeSystemHint.
  ///
  /// In ru, this message translates to:
  /// **'«Система» — тема следует настройке телефона.'**
  String get customizationThemeSystemHint;

  /// No description provided for @customizationColorsGroup.
  ///
  /// In ru, this message translates to:
  /// **'Цвета'**
  String get customizationColorsGroup;

  /// No description provided for @accentDefault.
  ///
  /// In ru, this message translates to:
  /// **'По умолчанию'**
  String get accentDefault;

  /// No description provided for @accentViolet.
  ///
  /// In ru, this message translates to:
  /// **'Фиолетовый'**
  String get accentViolet;

  /// No description provided for @accentGreen.
  ///
  /// In ru, this message translates to:
  /// **'Зелёный'**
  String get accentGreen;

  /// No description provided for @accentTeal.
  ///
  /// In ru, this message translates to:
  /// **'Бирюзовый'**
  String get accentTeal;

  /// No description provided for @accentOrange.
  ///
  /// In ru, this message translates to:
  /// **'Оранжевый'**
  String get accentOrange;

  /// No description provided for @accentRed.
  ///
  /// In ru, this message translates to:
  /// **'Красный'**
  String get accentRed;

  /// No description provided for @accentPink.
  ///
  /// In ru, this message translates to:
  /// **'Розовый'**
  String get accentPink;

  /// No description provided for @accentCyan.
  ///
  /// In ru, this message translates to:
  /// **'Циан'**
  String get accentCyan;

  /// No description provided for @accentSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить цвет акцента.'**
  String get accentSaveFailed;

  /// No description provided for @accentSaveError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка при сохранении цвета акцента.'**
  String get accentSaveError;

  /// No description provided for @updates.
  ///
  /// In ru, this message translates to:
  /// **'Обновления'**
  String get updates;

  /// No description provided for @deviceInfoTitle.
  ///
  /// In ru, this message translates to:
  /// **'Об устройстве'**
  String get deviceInfoTitle;

  /// No description provided for @clientInfoTitle.
  ///
  /// In ru, this message translates to:
  /// **'Информация о клиенте'**
  String get clientInfoTitle;

  /// No description provided for @clientInfoOptional.
  ///
  /// In ru, this message translates to:
  /// **'необязательно'**
  String get clientInfoOptional;

  /// No description provided for @clientInfoFilled.
  ///
  /// In ru, this message translates to:
  /// **'заполнено'**
  String get clientInfoFilled;

  /// No description provided for @sectionChecks.
  ///
  /// In ru, this message translates to:
  /// **'3. Проверки: {complaint}'**
  String sectionChecks(String complaint);

  /// No description provided for @fieldModel.
  ///
  /// In ru, this message translates to:
  /// **'Модель'**
  String get fieldModel;

  /// No description provided for @fieldModelHint.
  ///
  /// In ru, this message translates to:
  /// **'выберите или введите вручную'**
  String get fieldModelHint;

  /// No description provided for @fieldComplaint.
  ///
  /// In ru, this message translates to:
  /// **'Жалоба клиента своими словами'**
  String get fieldComplaint;

  /// No description provided for @fieldComplaintHint.
  ///
  /// In ru, this message translates to:
  /// **'например: заряжает, только если пошевелить кабель'**
  String get fieldComplaintHint;

  /// No description provided for @complaintsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Обращение клиента'**
  String get complaintsTitle;

  /// No description provided for @fieldPlatform.
  ///
  /// In ru, this message translates to:
  /// **'Платформа'**
  String get fieldPlatform;

  /// No description provided for @fieldClient.
  ///
  /// In ru, this message translates to:
  /// **'Клиент'**
  String get fieldClient;

  /// No description provided for @fieldPhone.
  ///
  /// In ru, this message translates to:
  /// **'Телефон'**
  String get fieldPhone;

  /// No description provided for @fieldImei.
  ///
  /// In ru, this message translates to:
  /// **'IMEI / серийный номер'**
  String get fieldImei;

  /// No description provided for @fieldLock.
  ///
  /// In ru, this message translates to:
  /// **'Блокировка (Find My / FRP / код)'**
  String get fieldLock;

  /// No description provided for @fieldKit.
  ///
  /// In ru, this message translates to:
  /// **'Комплектация'**
  String get fieldKit;

  /// No description provided for @fieldLook.
  ///
  /// In ru, this message translates to:
  /// **'Внешний вид'**
  String get fieldLook;

  /// No description provided for @fieldPrepay.
  ///
  /// In ru, this message translates to:
  /// **'Предоплата'**
  String get fieldPrepay;

  /// No description provided for @fieldConsent.
  ///
  /// In ru, this message translates to:
  /// **'Согласие на вскрытие'**
  String get fieldConsent;

  /// No description provided for @consentGranted.
  ///
  /// In ru, this message translates to:
  /// **'Согласие на вскрытие получено'**
  String get consentGranted;

  /// No description provided for @consentRefused.
  ///
  /// In ru, this message translates to:
  /// **'Клиент отказался от вскрытия'**
  String get consentRefused;

  /// No description provided for @platformNone.
  ///
  /// In ru, this message translates to:
  /// **'—'**
  String get platformNone;

  /// No description provided for @platformOther.
  ///
  /// In ru, this message translates to:
  /// **'Другое'**
  String get platformOther;

  /// No description provided for @actionSaveToJournal.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить в журнал'**
  String get actionSaveToJournal;

  /// No description provided for @actionExample.
  ///
  /// In ru, this message translates to:
  /// **'Пример'**
  String get actionExample;

  /// No description provided for @actionClear.
  ///
  /// In ru, this message translates to:
  /// **'Очистить'**
  String get actionClear;

  /// No description provided for @actionCopyAct.
  ///
  /// In ru, this message translates to:
  /// **'Копировать текст акта'**
  String get actionCopyAct;

  /// No description provided for @actionPrint.
  ///
  /// In ru, this message translates to:
  /// **'Печать'**
  String get actionPrint;

  /// No description provided for @actionCopyActShort.
  ///
  /// In ru, this message translates to:
  /// **'Копировать акт'**
  String get actionCopyActShort;

  /// No description provided for @actionPrintAct.
  ///
  /// In ru, this message translates to:
  /// **'Печать акта'**
  String get actionPrintAct;

  /// No description provided for @actionOpen.
  ///
  /// In ru, this message translates to:
  /// **'Открыть'**
  String get actionOpen;

  /// No description provided for @actionConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Подтвердить'**
  String get actionConfirm;

  /// No description provided for @actionDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get actionDelete;

  /// No description provided for @actionCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get actionCancel;

  /// No description provided for @actionClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get actionClose;

  /// No description provided for @actionOpenSettings.
  ///
  /// In ru, this message translates to:
  /// **'Открыть настройки'**
  String get actionOpenSettings;

  /// No description provided for @actionLater.
  ///
  /// In ru, this message translates to:
  /// **'Позже'**
  String get actionLater;

  /// No description provided for @actionNext.
  ///
  /// In ru, this message translates to:
  /// **'Далее'**
  String get actionNext;

  /// No description provided for @actionUndo.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get actionUndo;

  /// No description provided for @actionRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get actionRetry;

  /// No description provided for @actionSelect.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать'**
  String get actionSelect;

  /// No description provided for @actionInstall.
  ///
  /// In ru, this message translates to:
  /// **'Установить'**
  String get actionInstall;

  /// No description provided for @actionUpdateNow.
  ///
  /// In ru, this message translates to:
  /// **'Обновить сейчас'**
  String get actionUpdateNow;

  /// No description provided for @actionSkipVersion.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить эту версию'**
  String get actionSkipVersion;

  /// No description provided for @actionCheckNow.
  ///
  /// In ru, this message translates to:
  /// **'Проверить сейчас'**
  String get actionCheckNow;

  /// No description provided for @actionCheckUpdates.
  ///
  /// In ru, this message translates to:
  /// **'Проверить обновления'**
  String get actionCheckUpdates;

  /// No description provided for @actionGoToIntake.
  ///
  /// In ru, this message translates to:
  /// **'Перейти к приёмке'**
  String get actionGoToIntake;

  /// No description provided for @actionMore.
  ///
  /// In ru, this message translates to:
  /// **'Действия с журналом'**
  String get actionMore;

  /// No description provided for @journalTitle.
  ///
  /// In ru, this message translates to:
  /// **'Журнал'**
  String get journalTitle;

  /// No description provided for @journalExportJson.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт JSON'**
  String get journalExportJson;

  /// No description provided for @journalExportCsv.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт CSV'**
  String get journalExportCsv;

  /// No description provided for @journalImportJson.
  ///
  /// In ru, this message translates to:
  /// **'Импорт JSON'**
  String get journalImportJson;

  /// No description provided for @journalSearchHint.
  ///
  /// In ru, this message translates to:
  /// **'Поиск по модели, обращению, жалобе...'**
  String get journalSearchHint;

  /// No description provided for @journalFilterStatus.
  ///
  /// In ru, this message translates to:
  /// **'Статус'**
  String get journalFilterStatus;

  /// No description provided for @journalFilterComplaint.
  ///
  /// In ru, this message translates to:
  /// **'Обращение'**
  String get journalFilterComplaint;

  /// No description provided for @journalStatusAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get journalStatusAll;

  /// No description provided for @journalStatusOpen.
  ///
  /// In ru, this message translates to:
  /// **'Открытые'**
  String get journalStatusOpen;

  /// No description provided for @journalStatusConfirmed.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждённые'**
  String get journalStatusConfirmed;

  /// No description provided for @journalAllComplaints.
  ///
  /// In ru, this message translates to:
  /// **'Все обращения'**
  String get journalAllComplaints;

  /// No description provided for @journalSelectRecords.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать записи'**
  String get journalSelectRecords;

  /// No description provided for @journalClear.
  ///
  /// In ru, this message translates to:
  /// **'Очистить журнал'**
  String get journalClear;

  /// No description provided for @journalSelectedCount.
  ///
  /// In ru, this message translates to:
  /// **'Выбрано: {count}'**
  String journalSelectedCount(int count);

  /// No description provided for @journalEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Журнал пока пуст'**
  String get journalEmptyTitle;

  /// No description provided for @journalEmptyBody.
  ///
  /// In ru, this message translates to:
  /// **'Заполните приёмку и нажмите «Сохранить в журнал» — записи появятся здесь, а статистика начнёт собираться.'**
  String get journalEmptyBody;

  /// No description provided for @journalFilteredEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'По фильтрам ничего не найдено'**
  String get journalFilteredEmptyTitle;

  /// No description provided for @journalFilteredEmptyBody.
  ///
  /// In ru, this message translates to:
  /// **'Измените поиск или сбросьте фильтры, чтобы увидеть записи.'**
  String get journalFilteredEmptyBody;

  /// No description provided for @journalBackupNever.
  ///
  /// In ru, this message translates to:
  /// **'Напоминание: резервная копия журнала ещё не создавалась.'**
  String get journalBackupNever;

  /// No description provided for @journalBackupDays.
  ///
  /// In ru, this message translates to:
  /// **'Напоминание: сделайте резервную копию — последний экспорт был {days} дн. назад.'**
  String journalBackupDays(int days);

  /// No description provided for @journalStatusOpenBadge.
  ///
  /// In ru, this message translates to:
  /// **'открыт'**
  String get journalStatusOpenBadge;

  /// No description provided for @journalForecast.
  ///
  /// In ru, this message translates to:
  /// **'{complaint} · прогноз: {forecast}'**
  String journalForecast(String complaint, String forecast);

  /// No description provided for @journalRowSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'{date} · {model}'**
  String journalRowSubtitle(String date, String model);

  /// No description provided for @deleteCaseTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить обращение?'**
  String get deleteCaseTitle;

  /// No description provided for @deleteCaseMessage.
  ///
  /// In ru, this message translates to:
  /// **'{date} · {model}. Запись будет удалена из журнала и статистики.'**
  String deleteCaseMessage(String date, String model);

  /// No description provided for @deleteCaseConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get deleteCaseConfirm;

  /// No description provided for @clearJournalTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очистить журнал?'**
  String get clearJournalTitle;

  /// No description provided for @clearJournalMessage.
  ///
  /// In ru, this message translates to:
  /// **'Будет удалено записей: {count}. Это действие необратимо: журнал, статистика и связанные данные будут стёрты.'**
  String clearJournalMessage(int count);

  /// No description provided for @clearJournalConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Очистить'**
  String get clearJournalConfirm;

  /// No description provided for @journalAlreadyEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Журнал уже пуст.'**
  String get journalAlreadyEmpty;

  /// No description provided for @recordDeleted.
  ///
  /// In ru, this message translates to:
  /// **'Запись удалена'**
  String get recordDeleted;

  /// No description provided for @recordsDeleted.
  ///
  /// In ru, this message translates to:
  /// **'Удалено записей: {count}'**
  String recordsDeleted(int count);

  /// No description provided for @recordsDeletedAnnouncement.
  ///
  /// In ru, this message translates to:
  /// **'Записей удалено: {count}'**
  String recordsDeletedAnnouncement(int count);

  /// No description provided for @deleteUndone.
  ///
  /// In ru, this message translates to:
  /// **'Удаление отменено'**
  String get deleteUndone;

  /// No description provided for @selectRecordSemantics.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать запись {date}'**
  String selectRecordSemantics(String date);

  /// No description provided for @statsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Статистика'**
  String get statsTitle;

  /// No description provided for @statsEvaluated.
  ///
  /// In ru, this message translates to:
  /// **'Оценено случаев'**
  String get statsEvaluated;

  /// No description provided for @statsTop1.
  ///
  /// In ru, this message translates to:
  /// **'Точность Топ-1'**
  String get statsTop1;

  /// No description provided for @statsTop2.
  ///
  /// In ru, this message translates to:
  /// **'Точность Топ-2'**
  String get statsTop2;

  /// No description provided for @statsScenarios.
  ///
  /// In ru, this message translates to:
  /// **'Сценариев'**
  String get statsScenarios;

  /// No description provided for @statsTotalCases.
  ///
  /// In ru, this message translates to:
  /// **'Всего случаев'**
  String get statsTotalCases;

  /// No description provided for @statsConfirmed.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждено'**
  String get statsConfirmed;

  /// No description provided for @statsUniqueModels.
  ///
  /// In ru, this message translates to:
  /// **'Уникальных моделей'**
  String get statsUniqueModels;

  /// No description provided for @statsConfirmedCount.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждено: {count}'**
  String statsConfirmedCount(int count);

  /// No description provided for @statsNoData.
  ///
  /// In ru, this message translates to:
  /// **'Нет подтверждённых случаев с достаточным числом проверок.'**
  String get statsNoData;

  /// No description provided for @statsMisses.
  ///
  /// In ru, this message translates to:
  /// **'Промахи ({count})'**
  String statsMisses(int count);

  /// No description provided for @statsHitRate.
  ///
  /// In ru, this message translates to:
  /// **'Попадание тестера: топ-1 — {top1} из {total} ({p1}%), топ-2 — {top2} из {total} ({p2}%).'**
  String statsHitRate(int top1, int top2, int total, int p1, int p2);

  /// No description provided for @statsStart.
  ///
  /// In ru, this message translates to:
  /// **'Старт {percent}% · подтверждено {observed} · сейчас {current}%'**
  String statsStart(int percent, int observed, int current);

  /// No description provided for @aboutTitle.
  ///
  /// In ru, this message translates to:
  /// **'О тестере'**
  String get aboutTitle;

  /// No description provided for @aboutHowItWorks.
  ///
  /// In ru, this message translates to:
  /// **'Как это работает'**
  String get aboutHowItWorks;

  /// No description provided for @aboutDisplayTitle.
  ///
  /// In ru, this message translates to:
  /// **'Экран и плавность'**
  String get aboutDisplayTitle;

  /// No description provided for @displayCurrentRate.
  ///
  /// In ru, this message translates to:
  /// **'Текущая частота'**
  String get displayCurrentRate;

  /// No description provided for @displayMaxRate.
  ///
  /// In ru, this message translates to:
  /// **'Максимум экрана'**
  String get displayMaxRate;

  /// No description provided for @displayPowerSave.
  ///
  /// In ru, this message translates to:
  /// **'Энергосбережение'**
  String get displayPowerSave;

  /// No description provided for @displayBySystem.
  ///
  /// In ru, this message translates to:
  /// **'по системе'**
  String get displayBySystem;

  /// No description provided for @displayUnknown.
  ///
  /// In ru, this message translates to:
  /// **'неизвестно'**
  String get displayUnknown;

  /// No description provided for @displayOn.
  ///
  /// In ru, this message translates to:
  /// **'включено'**
  String get displayOn;

  /// No description provided for @displayOff.
  ///
  /// In ru, this message translates to:
  /// **'выключено'**
  String get displayOff;

  /// No description provided for @displayPlatformManaged.
  ///
  /// In ru, this message translates to:
  /// **'На этой платформе частота задаётся системой.'**
  String get displayPlatformManaged;

  /// No description provided for @displayLimit60.
  ///
  /// In ru, this message translates to:
  /// **'Ограничить 60 Гц'**
  String get displayLimit60;

  /// No description provided for @displayLimit60Subtitle.
  ///
  /// In ru, this message translates to:
  /// **'По умолчанию используется максимальная частота экрана. Ограничение экономит заряд.'**
  String get displayLimit60Subtitle;

  /// No description provided for @hzValue.
  ///
  /// In ru, this message translates to:
  /// **'{hz} Гц'**
  String hzValue(int hz);

  /// No description provided for @languageTitle.
  ///
  /// In ru, this message translates to:
  /// **'Язык'**
  String get languageTitle;

  /// No description provided for @languageSystem.
  ///
  /// In ru, this message translates to:
  /// **'Системный'**
  String get languageSystem;

  /// No description provided for @languageRussian.
  ///
  /// In ru, this message translates to:
  /// **'Русский'**
  String get languageRussian;

  /// No description provided for @languageEnglish.
  ///
  /// In ru, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @glassModeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Жидкое стекло'**
  String get glassModeTitle;

  /// No description provided for @accessibilityReduceMotion.
  ///
  /// In ru, this message translates to:
  /// **'Уменьшить движение'**
  String get accessibilityReduceMotion;

  /// No description provided for @accessibilityReduceMotionHint.
  ///
  /// In ru, this message translates to:
  /// **'Короткие кроссфейды вместо пружин и сдвигов. Системная настройка «Уменьшить движение» тоже учитывается.'**
  String get accessibilityReduceMotionHint;

  /// No description provided for @accessibilityReduceTransparency.
  ///
  /// In ru, this message translates to:
  /// **'Уменьшить прозрачность'**
  String get accessibilityReduceTransparency;

  /// No description provided for @accessibilityReduceTransparencyHint.
  ///
  /// In ru, this message translates to:
  /// **'Стекло становится плотнее, чтобы текст читался контрастнее; размытие сохраняется.'**
  String get accessibilityReduceTransparencyHint;

  /// No description provided for @glassModeFull.
  ///
  /// In ru, this message translates to:
  /// **'Полное'**
  String get glassModeFull;

  /// No description provided for @glassModeSimplified.
  ///
  /// In ru, this message translates to:
  /// **'Упрощённое'**
  String get glassModeSimplified;

  /// No description provided for @glassModeFrosted.
  ///
  /// In ru, this message translates to:
  /// **'Матовое'**
  String get glassModeFrosted;

  /// No description provided for @glassModeOff.
  ///
  /// In ru, this message translates to:
  /// **'Выключено'**
  String get glassModeOff;

  /// No description provided for @glassModeFullDesc.
  ///
  /// In ru, this message translates to:
  /// **'Жидкое стекло: преломление, блик, кромка и отклик на касание.'**
  String get glassModeFullDesc;

  /// No description provided for @glassModeSimplifiedDesc.
  ///
  /// In ru, this message translates to:
  /// **'Стекло без преломления: блеск и кромка, заметно дешевле полного.'**
  String get glassModeSimplifiedDesc;

  /// No description provided for @glassModeFrostedDesc.
  ///
  /// In ru, this message translates to:
  /// **'Матовое: полупрозрачная заливка и размытие фона без шейдера. Работает на всех платформах.'**
  String get glassModeFrostedDesc;

  /// No description provided for @glassModeOffDesc.
  ///
  /// In ru, this message translates to:
  /// **'Без размытия и стеклянных слоёв: плотная заливка с обводкой.'**
  String get glassModeOffDesc;

  /// No description provided for @glassLoadHigh.
  ///
  /// In ru, this message translates to:
  /// **'высокая'**
  String get glassLoadHigh;

  /// No description provided for @glassLoadMedium.
  ///
  /// In ru, this message translates to:
  /// **'средняя'**
  String get glassLoadMedium;

  /// No description provided for @glassLoadLow.
  ///
  /// In ru, this message translates to:
  /// **'низкая'**
  String get glassLoadLow;

  /// No description provided for @glassLoadMinimal.
  ///
  /// In ru, this message translates to:
  /// **'минимальная'**
  String get glassLoadMinimal;

  /// No description provided for @glassLoadLabel.
  ///
  /// In ru, this message translates to:
  /// **'нагрузка: {load}'**
  String glassLoadLabel(String load);

  /// No description provided for @glassPlatformNote.
  ///
  /// In ru, this message translates to:
  /// **'На этой платформе полное стекло недоступно — выбрано «Матовое». Полное можно включить вручную, но шейдер преломления здесь может работать нестабильно.'**
  String get glassPlatformNote;

  /// No description provided for @glassEffectiveQuality.
  ///
  /// In ru, this message translates to:
  /// **'Фактическое качество отрисовки: {quality}. Понижается автоматически, если кадры перестают укладываться в бюджет; настройка сохраняется на устройстве.'**
  String glassEffectiveQuality(String quality);

  /// No description provided for @glassQualityFull.
  ///
  /// In ru, this message translates to:
  /// **'полное'**
  String get glassQualityFull;

  /// No description provided for @glassQualityStandard.
  ///
  /// In ru, this message translates to:
  /// **'упрощённое'**
  String get glassQualityStandard;

  /// No description provided for @glassQualityMinimal.
  ///
  /// In ru, this message translates to:
  /// **'минимальное'**
  String get glassQualityMinimal;

  /// No description provided for @glassQualityPending.
  ///
  /// In ru, this message translates to:
  /// **'определяется…'**
  String get glassQualityPending;

  /// No description provided for @updatesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Обновления'**
  String get updatesTitle;

  /// No description provided for @updatesAutoCheck.
  ///
  /// In ru, this message translates to:
  /// **'Проверять обновления автоматически'**
  String get updatesAutoCheck;

  /// No description provided for @updatesAutoCheckSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'При запуске и далее каждые 12 часов'**
  String get updatesAutoCheckSubtitle;

  /// No description provided for @updatesChannel.
  ///
  /// In ru, this message translates to:
  /// **'Канал обновлений'**
  String get updatesChannel;

  /// No description provided for @updatesChannelStable.
  ///
  /// In ru, this message translates to:
  /// **'Стабильный — только проверенные версии'**
  String get updatesChannelStable;

  /// No description provided for @updatesChannelBeta.
  ///
  /// In ru, this message translates to:
  /// **'Бета — новые функции раньше, возможны ошибки'**
  String get updatesChannelBeta;

  /// No description provided for @updatesCurrentVersion.
  ///
  /// In ru, this message translates to:
  /// **'Текущая версия'**
  String get updatesCurrentVersion;

  /// No description provided for @updatesChecking.
  ///
  /// In ru, this message translates to:
  /// **'Проверяем…'**
  String get updatesChecking;

  /// No description provided for @updatesUpToDate.
  ///
  /// In ru, this message translates to:
  /// **'Установлена последняя версия'**
  String get updatesUpToDate;

  /// No description provided for @updatesAvailable.
  ///
  /// In ru, this message translates to:
  /// **'Доступна версия {version}'**
  String updatesAvailable(String version);

  /// No description provided for @updatesMeta.
  ///
  /// In ru, this message translates to:
  /// **'Версия {version} · {date} · {size} МБ'**
  String updatesMeta(String version, String date, String size);

  /// No description provided for @updatesCurrentVersionLine.
  ///
  /// In ru, this message translates to:
  /// **'Текущая версия: {version}'**
  String updatesCurrentVersionLine(String version);

  /// No description provided for @updatesPreparing.
  ///
  /// In ru, this message translates to:
  /// **'Подготовка загрузки…'**
  String get updatesPreparing;

  /// No description provided for @updatesProgress.
  ///
  /// In ru, this message translates to:
  /// **'{received} из {total} МБ'**
  String updatesProgress(String received, String total);

  /// No description provided for @updatesProgressSpeed.
  ///
  /// In ru, this message translates to:
  /// **'{received} из {total} МБ · {speed} МБ/с'**
  String updatesProgressSpeed(String received, String total, String speed);

  /// No description provided for @updatesVerifying.
  ///
  /// In ru, this message translates to:
  /// **'Проверяем контрольную сумму…'**
  String get updatesVerifying;

  /// No description provided for @updatesInstalling.
  ///
  /// In ru, this message translates to:
  /// **'Передаём обновление установщику…'**
  String get updatesInstalling;

  /// No description provided for @updatesInstallFromDmg.
  ///
  /// In ru, this message translates to:
  /// **'Образ обновления открыт. Перетащите приложение в папку «Программы», замените старую версию и запустите приложение заново. Если macOS сообщит, что программу открыть не удалось: Системные настройки → Конфиденциальность и безопасность → «Открыть в любом случае».'**
  String get updatesInstallFromDmg;

  /// No description provided for @updatesOpenApplications.
  ///
  /// In ru, this message translates to:
  /// **'Открыть «Программы»'**
  String get updatesOpenApplications;

  /// No description provided for @updatesRestartAfterUpdate.
  ///
  /// In ru, this message translates to:
  /// **'Обновление установлено, запускаем новую версию. Это окно закроется само.'**
  String get updatesRestartAfterUpdate;

  /// No description provided for @updatesDebHandedOff.
  ///
  /// In ru, this message translates to:
  /// **'Пакет обновления открыт в системном установщике. Завершите установку и запустите приложение заново.'**
  String get updatesDebHandedOff;

  /// No description provided for @updatesBetaWarningTitle.
  ///
  /// In ru, this message translates to:
  /// **'Перейти на бету?'**
  String get updatesBetaWarningTitle;

  /// No description provided for @updatesBetaWarningBody.
  ///
  /// In ru, this message translates to:
  /// **'Бета-версии выходят раньше и могут работать нестабильно: возможны ошибки и потеря данных. Вернуться на стабильный канал можно в любой момент.'**
  String get updatesBetaWarningBody;

  /// No description provided for @updatesBetaConfirm.
  ///
  /// In ru, this message translates to:
  /// **'Включить бету'**
  String get updatesBetaConfirm;

  /// No description provided for @updatesChannelHint.
  ///
  /// In ru, this message translates to:
  /// **'Канал определяет, какие обновления предлагает приложение. Откат на стабильный канал выполняется релиз-откатом с более высоким кодом сборки.'**
  String get updatesChannelHint;

  /// No description provided for @updatesChannelLatest.
  ///
  /// In ru, this message translates to:
  /// **'Последняя: {version}'**
  String updatesChannelLatest(String version);

  /// No description provided for @updatesBuild.
  ///
  /// In ru, this message translates to:
  /// **'сборка {code}'**
  String updatesBuild(int code);

  /// No description provided for @updatesChannelStatusUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Статус: не проверен'**
  String get updatesChannelStatusUnknown;

  /// No description provided for @updatesChannelStatusUpdate.
  ///
  /// In ru, this message translates to:
  /// **'Доступно обновление'**
  String get updatesChannelStatusUpdate;

  /// No description provided for @updatesChannelStatusCurrent.
  ///
  /// In ru, this message translates to:
  /// **'Актуальная сборка'**
  String get updatesChannelStatusCurrent;

  /// No description provided for @updatesChannelStatusRollback.
  ///
  /// In ru, this message translates to:
  /// **'Прямая установка невозможна — нужен релиз-откат'**
  String get updatesChannelStatusRollback;

  /// No description provided for @updatesVersionWithCode.
  ///
  /// In ru, this message translates to:
  /// **'{version} (сборка {code})'**
  String updatesVersionWithCode(String version, int code);

  /// No description provided for @updatesRollbackTitle.
  ///
  /// In ru, this message translates to:
  /// **'Вернуться на стабильный канал?'**
  String get updatesRollbackTitle;

  /// No description provided for @updatesRollbackBody.
  ///
  /// In ru, this message translates to:
  /// **'Последняя стабильная версия {stable} (сборка {stableCode}) ниже установленной {installed} (сборка {installedCode}). Android отклонит понижение версии. Когда выйдет релиз-откат с более высоким кодом, приложение предложит его как обычное обновление; пока его нет, доступен мастер с сохранением данных.'**
  String updatesRollbackBody(
    String installed,
    String installedCode,
    String stable,
    String stableCode,
  );

  /// No description provided for @updatesRollbackSwitch.
  ///
  /// In ru, this message translates to:
  /// **'Переключиться канал'**
  String get updatesRollbackSwitch;

  /// No description provided for @updatesRollbackWizard.
  ///
  /// In ru, this message translates to:
  /// **'Мастер отката…'**
  String get updatesRollbackWizard;

  /// No description provided for @rollbackWizardTitle.
  ///
  /// In ru, this message translates to:
  /// **'Возврат на стабильную версию'**
  String get rollbackWizardTitle;

  /// No description provided for @rollbackWizardIntroAndroid.
  ///
  /// In ru, this message translates to:
  /// **'Android не устанавливает понижение версии поверх: приложение придётся удалить. Мастер сохранит данные, скачает выбранный APK с проверкой суммы, поможет удалить приложение и подскажет шаги установки. Ничего не удаляется без вашего подтверждения.'**
  String get rollbackWizardIntroAndroid;

  /// No description provided for @rollbackWizardIntroMac.
  ///
  /// In ru, this message translates to:
  /// **'Образ выбранной версии будет скачан и проверен, затем открыт. Перед заменой приложения мастер сохранит резервную копию данных: старые данные могут быть несовместимы с новой версией.'**
  String get rollbackWizardIntroMac;

  /// No description provided for @rollbackWizardStart.
  ///
  /// In ru, this message translates to:
  /// **'Начать'**
  String get rollbackWizardStart;

  /// No description provided for @rollbackWizardDone.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get rollbackWizardDone;

  /// No description provided for @rollbackWizardChooseBuild.
  ///
  /// In ru, this message translates to:
  /// **'Выберите версию для скачивания'**
  String get rollbackWizardChooseBuild;

  /// No description provided for @rollbackWizardBackupBody.
  ///
  /// In ru, this message translates to:
  /// **'Резервная копия — это JSON-файл с журналом и настройками. Сохраните его в Загрузки: после переустановки он импортируется через «Журнал → Импорт JSON».'**
  String get rollbackWizardBackupBody;

  /// No description provided for @rollbackWizardBackupAction.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить резервную копию'**
  String get rollbackWizardBackupAction;

  /// No description provided for @rollbackWizardBackupDone.
  ///
  /// In ru, this message translates to:
  /// **'Сохранено: {path}'**
  String rollbackWizardBackupDone(String path);

  /// No description provided for @rollbackWizardDownloading.
  ///
  /// In ru, this message translates to:
  /// **'Скачивание {version}…'**
  String rollbackWizardDownloading(String version);

  /// No description provided for @rollbackWizardSavedDownloads.
  ///
  /// In ru, this message translates to:
  /// **'Проверенный APK сохранён в Загрузки.'**
  String get rollbackWizardSavedDownloads;

  /// No description provided for @rollbackWizardUninstallBody.
  ///
  /// In ru, this message translates to:
  /// **'При удалении будут потеряны журнал и настройки внутри приложения (резервная копия уже сохранена). Подтвердите удаление в системном диалоге, затем откройте скачанный APK из Загрузок, разрешите установку и при первом запуске импортируйте резервную копию.'**
  String get rollbackWizardUninstallBody;

  /// No description provided for @rollbackWizardUninstallAction.
  ///
  /// In ru, this message translates to:
  /// **'Открыть системное удаление'**
  String get rollbackWizardUninstallAction;

  /// No description provided for @rollbackWizardDmgBody.
  ///
  /// In ru, this message translates to:
  /// **'Образ открыт. Перетащите приложение в «Программы», заменив установленную версию. Резервная копия сохранена: если новая версия изменит данные, импортируйте её заново.'**
  String get rollbackWizardDmgBody;

  /// No description provided for @updatesDowngradeStay.
  ///
  /// In ru, this message translates to:
  /// **'Остаться на бете'**
  String get updatesDowngradeStay;

  /// No description provided for @updatesLoadError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось загрузить обновление.'**
  String get updatesLoadError;

  /// No description provided for @updatesSettingsLoading.
  ///
  /// In ru, this message translates to:
  /// **'Настройки обновлений ещё загружаются.'**
  String get updatesSettingsLoading;

  /// No description provided for @screenLoading.
  ///
  /// In ru, this message translates to:
  /// **'Экран ещё загружается. Попробуйте снова.'**
  String get screenLoading;

  /// No description provided for @errorNetwork.
  ///
  /// In ru, this message translates to:
  /// **'Нет связи с сервером обновлений. Проверьте интернет и повторите.'**
  String get errorNetwork;

  /// No description provided for @errorRateLimited.
  ///
  /// In ru, this message translates to:
  /// **'Сервер обновлений временно ограничил запросы. Попробуйте позже.'**
  String get errorRateLimited;

  /// No description provided for @errorManifest.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось получить описание обновления. Проверьте адрес манифеста и доступность репозитория релизов.'**
  String get errorManifest;

  /// No description provided for @errorNoArtifact.
  ///
  /// In ru, this message translates to:
  /// **'Для этой платформы обновление не опубликовано.'**
  String get errorNoArtifact;

  /// No description provided for @errorHash.
  ///
  /// In ru, this message translates to:
  /// **'Контрольная сумма файла не совпала. Загрузка отменена.'**
  String get errorHash;

  /// No description provided for @errorSignature.
  ///
  /// In ru, this message translates to:
  /// **'Подпись файла недействительна. Установка отменена.'**
  String get errorSignature;

  /// No description provided for @errorDowngrade.
  ///
  /// In ru, this message translates to:
  /// **'Опубликованная версия не новее установленной. Обновление не нужно.'**
  String get errorDowngrade;

  /// No description provided for @errorNoSpace.
  ///
  /// In ru, this message translates to:
  /// **'Недостаточно свободного места для загрузки обновления.'**
  String get errorNoSpace;

  /// No description provided for @errorPermission.
  ///
  /// In ru, this message translates to:
  /// **'Разрешите установку из этого приложения: Настройки → Приложения → Диагностика → Установка неизвестных приложений.'**
  String get errorPermission;

  /// No description provided for @errorInstall.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось установить обновление.'**
  String get errorInstall;

  /// No description provided for @errorCancelled.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка отменена.'**
  String get errorCancelled;

  /// No description provided for @errorUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Неизвестная ошибка обновления.'**
  String get errorUnknown;

  /// No description provided for @calendarPrevMonth.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущий месяц'**
  String get calendarPrevMonth;

  /// No description provided for @calendarNextMonth.
  ///
  /// In ru, this message translates to:
  /// **'Следующий месяц'**
  String get calendarNextMonth;

  /// No description provided for @calendarPick.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать'**
  String get calendarPick;

  /// No description provided for @calendarTitle.
  ///
  /// In ru, this message translates to:
  /// **'Выбор даты'**
  String get calendarTitle;

  /// No description provided for @dateIntake.
  ///
  /// In ru, this message translates to:
  /// **'Дата приёма'**
  String get dateIntake;

  /// No description provided for @month1.
  ///
  /// In ru, this message translates to:
  /// **'января'**
  String get month1;

  /// No description provided for @month2.
  ///
  /// In ru, this message translates to:
  /// **'февраля'**
  String get month2;

  /// No description provided for @month3.
  ///
  /// In ru, this message translates to:
  /// **'марта'**
  String get month3;

  /// No description provided for @month4.
  ///
  /// In ru, this message translates to:
  /// **'апреля'**
  String get month4;

  /// No description provided for @month5.
  ///
  /// In ru, this message translates to:
  /// **'мая'**
  String get month5;

  /// No description provided for @month6.
  ///
  /// In ru, this message translates to:
  /// **'июня'**
  String get month6;

  /// No description provided for @month7.
  ///
  /// In ru, this message translates to:
  /// **'июля'**
  String get month7;

  /// No description provided for @month8.
  ///
  /// In ru, this message translates to:
  /// **'августа'**
  String get month8;

  /// No description provided for @month9.
  ///
  /// In ru, this message translates to:
  /// **'сентября'**
  String get month9;

  /// No description provided for @month10.
  ///
  /// In ru, this message translates to:
  /// **'октября'**
  String get month10;

  /// No description provided for @month11.
  ///
  /// In ru, this message translates to:
  /// **'ноября'**
  String get month11;

  /// No description provided for @month12.
  ///
  /// In ru, this message translates to:
  /// **'декабря'**
  String get month12;

  /// No description provided for @weekdayShortMon.
  ///
  /// In ru, this message translates to:
  /// **'Пн'**
  String get weekdayShortMon;

  /// No description provided for @weekdayShortTue.
  ///
  /// In ru, this message translates to:
  /// **'Вт'**
  String get weekdayShortTue;

  /// No description provided for @weekdayShortWed.
  ///
  /// In ru, this message translates to:
  /// **'Ср'**
  String get weekdayShortWed;

  /// No description provided for @weekdayShortThu.
  ///
  /// In ru, this message translates to:
  /// **'Чт'**
  String get weekdayShortThu;

  /// No description provided for @weekdayShortFri.
  ///
  /// In ru, this message translates to:
  /// **'Пт'**
  String get weekdayShortFri;

  /// No description provided for @weekdayShortSat.
  ///
  /// In ru, this message translates to:
  /// **'Сб'**
  String get weekdayShortSat;

  /// No description provided for @weekdayShortSun.
  ///
  /// In ru, this message translates to:
  /// **'Вс'**
  String get weekdayShortSun;

  /// No description provided for @resultsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Результат'**
  String get resultsTitle;

  /// No description provided for @resultsEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Выберите обращение клиента: появятся нужные проверки и наиболее вероятные причины.'**
  String get resultsEmpty;

  /// No description provided for @resultTopCause.
  ///
  /// In ru, this message translates to:
  /// **'Наиболее вероятная причина'**
  String get resultTopCause;

  /// No description provided for @resultTwoClose.
  ///
  /// In ru, this message translates to:
  /// **'Две версии идут вровень'**
  String get resultTwoClose;

  /// No description provided for @resultAlternative.
  ///
  /// In ru, this message translates to:
  /// **'Альтернатива'**
  String get resultAlternative;

  /// No description provided for @resultNextChecks.
  ///
  /// In ru, this message translates to:
  /// **'Что проверить следующим для уточнения:'**
  String get resultNextChecks;

  /// No description provided for @resultAllVersions.
  ///
  /// In ru, this message translates to:
  /// **'Все версии'**
  String get resultAllVersions;

  /// No description provided for @resultWhyScore.
  ///
  /// In ru, this message translates to:
  /// **'Почему такой балл'**
  String get resultWhyScore;

  /// No description provided for @resultScoreNote.
  ///
  /// In ru, this message translates to:
  /// **'Баллы ранжируют версии; «~%» — относительная доля, не вероятность.'**
  String get resultScoreNote;

  /// No description provided for @actBlockTitle.
  ///
  /// In ru, this message translates to:
  /// **'Запись для акта приёмки'**
  String get actBlockTitle;

  /// No description provided for @actSignatureClient.
  ///
  /// In ru, this message translates to:
  /// **'Клиент: ____________________    Приёмщик: ____________________'**
  String get actSignatureClient;

  /// No description provided for @actDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата: {date}.'**
  String actDate(String date);

  /// No description provided for @storageUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Локальное хранилище недоступно на этой платформе.'**
  String get storageUnavailable;

  /// No description provided for @draftUnknownComplaint.
  ///
  /// In ru, this message translates to:
  /// **'В черновике найдено неизвестное обращение.'**
  String get draftUnknownComplaint;

  /// No description provided for @restoreReadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать сохранённые данные.'**
  String get restoreReadFailed;

  /// No description provided for @restoreCorrupted.
  ///
  /// In ru, this message translates to:
  /// **'Формат сохранённых данных повреждён.'**
  String get restoreCorrupted;

  /// No description provided for @storageOpenFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть локальное хранилище.'**
  String get storageOpenFailed;

  /// No description provided for @dataSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить данные на устройстве.'**
  String get dataSaveFailed;

  /// No description provided for @dataSaveError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка при записи данных на устройство.'**
  String get dataSaveError;

  /// No description provided for @themeSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить настройку темы.'**
  String get themeSaveFailed;

  /// No description provided for @themeSaveError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка при сохранении настройки темы.'**
  String get themeSaveError;

  /// No description provided for @glassSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить настройку стекла.'**
  String get glassSaveFailed;

  /// No description provided for @glassSaveError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка при сохранении настройки стекла.'**
  String get glassSaveError;

  /// No description provided for @languageSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить настройку языка.'**
  String get languageSaveFailed;

  /// No description provided for @languageSaveError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка при сохранении настройки языка.'**
  String get languageSaveError;

  /// No description provided for @clearFormTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очистить форму?'**
  String get clearFormTitle;

  /// No description provided for @clearFormBody.
  ///
  /// In ru, this message translates to:
  /// **'Все несохранённые отметки по текущему аппарату будут сброшены.'**
  String get clearFormBody;

  /// No description provided for @chooseComplaintFirst.
  ///
  /// In ru, this message translates to:
  /// **'Сначала выберите обращение клиента.'**
  String get chooseComplaintFirst;

  /// No description provided for @observationSection.
  ///
  /// In ru, this message translates to:
  /// **'2. Осмотр при клиенте'**
  String get observationSection;

  /// No description provided for @observationHint.
  ///
  /// In ru, this message translates to:
  /// **'Только то, что видно и проверяется без вскрытия.'**
  String get observationHint;

  /// No description provided for @observationAllNo.
  ///
  /// In ru, this message translates to:
  /// **'Всё из осмотра: «нет»'**
  String get observationAllNo;

  /// No description provided for @filterAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get filterAll;

  /// No description provided for @filterUnchecked.
  ///
  /// In ru, this message translates to:
  /// **'Не проверено'**
  String get filterUnchecked;

  /// No description provided for @filterChecked.
  ///
  /// In ru, this message translates to:
  /// **'Отмеченные'**
  String get filterChecked;

  /// No description provided for @noChecksForFilter.
  ///
  /// In ru, this message translates to:
  /// **'Нет проверок по выбранному фильтру.'**
  String get noChecksForFilter;

  /// No description provided for @unitVolt.
  ///
  /// In ru, this message translates to:
  /// **'В'**
  String get unitVolt;

  /// No description provided for @unitAmp.
  ///
  /// In ru, this message translates to:
  /// **'А'**
  String get unitAmp;

  /// No description provided for @answerYes.
  ///
  /// In ru, this message translates to:
  /// **'да'**
  String get answerYes;

  /// No description provided for @answerNo.
  ///
  /// In ru, this message translates to:
  /// **'нет'**
  String get answerNo;

  /// No description provided for @answerUnknown.
  ///
  /// In ru, this message translates to:
  /// **'не проверено'**
  String get answerUnknown;

  /// No description provided for @saveCaseTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить и подтвердить причину'**
  String get saveCaseTitle;

  /// No description provided for @noModel.
  ///
  /// In ru, this message translates to:
  /// **'без модели'**
  String get noModel;

  /// No description provided for @confirmedCause.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждённая причина'**
  String get confirmedCause;

  /// No description provided for @notConfirmedYet.
  ///
  /// In ru, this message translates to:
  /// **'— ещё не подтверждена —'**
  String get notConfirmedYet;

  /// No description provided for @other.
  ///
  /// In ru, this message translates to:
  /// **'Другое'**
  String get other;

  /// No description provided for @basisLabel.
  ///
  /// In ru, this message translates to:
  /// **'Чем подтверждено'**
  String get basisLabel;

  /// No description provided for @basisHint.
  ///
  /// In ru, this message translates to:
  /// **'Например: замена разъёма, тест заряда 1,8 А'**
  String get basisHint;

  /// No description provided for @costLabel.
  ///
  /// In ru, this message translates to:
  /// **'Стоимость, ₽'**
  String get costLabel;

  /// No description provided for @hoursLabel.
  ///
  /// In ru, this message translates to:
  /// **'Часов работы'**
  String get hoursLabel;

  /// No description provided for @actionSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get actionSave;

  /// No description provided for @caseSaved.
  ///
  /// In ru, this message translates to:
  /// **'Случай сохранён в журнал.'**
  String get caseSaved;

  /// No description provided for @caseUpdated.
  ///
  /// In ru, this message translates to:
  /// **'Случай обновлён.'**
  String get caseUpdated;

  /// No description provided for @actCopied.
  ///
  /// In ru, this message translates to:
  /// **'Текст акта скопирован.'**
  String get actCopied;

  /// No description provided for @actCopyFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось скопировать текст акта.'**
  String get actCopyFailed;

  /// No description provided for @copyUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Копирование недоступно на этой платформе.'**
  String get copyUnavailable;

  /// No description provided for @printFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть окно печати.'**
  String get printFailed;

  /// No description provided for @printUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Печать недоступна на этой платформе.'**
  String get printUnavailable;

  /// No description provided for @exportBackupTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить резервную копию журнала'**
  String get exportBackupTitle;

  /// No description provided for @jsonExported.
  ///
  /// In ru, this message translates to:
  /// **'JSON экспортирован.'**
  String get jsonExported;

  /// No description provided for @jsonSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить файл JSON.'**
  String get jsonSaveFailed;

  /// No description provided for @fileSaveUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение файлов недоступно на этой платформе.'**
  String get fileSaveUnavailable;

  /// No description provided for @csvExportTitle.
  ///
  /// In ru, this message translates to:
  /// **'Экспортировать журнал в CSV'**
  String get csvExportTitle;

  /// No description provided for @csvExported.
  ///
  /// In ru, this message translates to:
  /// **'CSV экспортирован.'**
  String get csvExported;

  /// No description provided for @csvSaveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить CSV-файл.'**
  String get csvSaveFailed;

  /// No description provided for @importBackupTitle.
  ///
  /// In ru, this message translates to:
  /// **'Выберите резервную копию журнала'**
  String get importBackupTitle;

  /// No description provided for @importExpectedList.
  ///
  /// In ru, this message translates to:
  /// **'В JSON ожидался список случаев.'**
  String get importExpectedList;

  /// No description provided for @importedCount.
  ///
  /// In ru, this message translates to:
  /// **'Импортировано случаев: {count}.'**
  String importedCount(int count);

  /// No description provided for @importReadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать JSON-файл.'**
  String get importReadFailed;

  /// No description provided for @importUnsupportedRecord.
  ///
  /// In ru, this message translates to:
  /// **'В JSON найдена запись с неподдерживаемым форматом.'**
  String get importUnsupportedRecord;

  /// No description provided for @importOpenFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть выбранный JSON-файл.'**
  String get importOpenFailed;

  /// No description provided for @importUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Импорт файлов недоступен на этой платформе.'**
  String get importUnavailable;

  /// No description provided for @csvColumnDate.
  ///
  /// In ru, this message translates to:
  /// **'дата'**
  String get csvColumnDate;

  /// No description provided for @csvColumnModel.
  ///
  /// In ru, this message translates to:
  /// **'модель'**
  String get csvColumnModel;

  /// No description provided for @csvColumnPlatform.
  ///
  /// In ru, this message translates to:
  /// **'платформа'**
  String get csvColumnPlatform;

  /// No description provided for @csvColumnComplaint.
  ///
  /// In ru, this message translates to:
  /// **'обращение'**
  String get csvColumnComplaint;

  /// No description provided for @csvColumnDescription.
  ///
  /// In ru, this message translates to:
  /// **'жалоба'**
  String get csvColumnDescription;

  /// No description provided for @csvColumnConfirmed.
  ///
  /// In ru, this message translates to:
  /// **'подтверждено'**
  String get csvColumnConfirmed;

  /// No description provided for @csvColumnBasis.
  ///
  /// In ru, this message translates to:
  /// **'основание'**
  String get csvColumnBasis;

  /// No description provided for @csvColumnCost.
  ///
  /// In ru, this message translates to:
  /// **'стоимость'**
  String get csvColumnCost;

  /// No description provided for @csvColumnHours.
  ///
  /// In ru, this message translates to:
  /// **'часы'**
  String get csvColumnHours;

  /// No description provided for @csvColumnAct.
  ///
  /// In ru, this message translates to:
  /// **'акт'**
  String get csvColumnAct;

  /// No description provided for @answeredOfTotal.
  ///
  /// In ru, this message translates to:
  /// **'Заполнено {answered} из {total}. Для вывода нужно минимум {minimum, plural, one{{minimum} отметка} few{{minimum} отметки} many{{minimum} отметок} other{{minimum} отметки}}.'**
  String answeredOfTotal(int answered, int total, int minimum);

  /// No description provided for @cannotDistinguish.
  ///
  /// In ru, this message translates to:
  /// **'Пока не различить'**
  String get cannotDistinguish;

  /// No description provided for @bestVersionHint.
  ///
  /// In ru, this message translates to:
  /// **'Лучшая версия: {name} ({score} б., порог — 4 б.). Отметьте ещё несколько проверок.'**
  String bestVersionHint(String name, String score);

  /// No description provided for @pointsShort.
  ///
  /// In ru, this message translates to:
  /// **'{value} б.'**
  String pointsShort(String value);

  /// No description provided for @competitorVersion.
  ///
  /// In ru, this message translates to:
  /// **'Конкурирующая версия'**
  String get competitorVersion;

  /// No description provided for @calibrationLine.
  ///
  /// In ru, this message translates to:
  /// **'Калибровка: {count} подтверждённых по обращению'**
  String calibrationLine(int count);

  /// No description provided for @calibrationModel.
  ///
  /// In ru, this message translates to:
  /// **', по модели — {count}'**
  String calibrationModel(int count);

  /// No description provided for @alertBatterySwollen.
  ///
  /// In ru, this message translates to:
  /// **'⚠️ Вздутие АКБ: не оставлять на зарядке; предупредить клиента о риске при разборке.'**
  String get alertBatterySwollen;

  /// No description provided for @alertMoisture.
  ///
  /// In ru, this message translates to:
  /// **'💧 Следы влаги: согласовать чистку после вскрытия и риск скрытых дефектов; предупредить о сохранности данных.'**
  String get alertMoisture;

  /// No description provided for @nextCheckJump.
  ///
  /// In ru, this message translates to:
  /// **'Перейти к проверке {name}'**
  String nextCheckJump(String name);

  /// No description provided for @deleteRecordTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Удалить запись'**
  String get deleteRecordTooltip;

  /// No description provided for @journalStatusOpenFilter.
  ///
  /// In ru, this message translates to:
  /// **'Открытые'**
  String get journalStatusOpenFilter;

  /// No description provided for @journalStatusConfirmedFilter.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждённые'**
  String get journalStatusConfirmedFilter;

  /// No description provided for @statsStartLine.
  ///
  /// In ru, this message translates to:
  /// **'Старт {percent}% · подтверждено {observed} · сейчас {current}%'**
  String statsStartLine(int percent, int observed, int current);

  /// No description provided for @statsMissLine.
  ///
  /// In ru, this message translates to:
  /// **'{date} {model}: тестер — {tester}, подтверждено — {confirmed}'**
  String statsMissLine(
    String date,
    String model,
    String tester,
    String confirmed,
  );

  /// No description provided for @faultsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Неисправности'**
  String get faultsTitle;

  /// No description provided for @faultsGroupsCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} группа} few{{count} группы} many{{count} групп} other{{count} группы}}'**
  String faultsGroupsCount(int count);

  /// No description provided for @faultsHypothesesCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} версия} few{{count} версии} many{{count} версий} other{{count} версии}}'**
  String faultsHypothesesCount(int count);

  /// No description provided for @faultsSummary.
  ///
  /// In ru, this message translates to:
  /// **'{evaluated} оценено · {confirmed} подтверждено'**
  String faultsSummary(int evaluated, int confirmed);

  /// No description provided for @aboutIntro.
  ///
  /// In ru, this message translates to:
  /// **'Это первичный осмотр при клиенте: только то, что видно и проверяется без вскрытия — внешний вид, функции, USB-тестер на зарядке клиента, сервисное меню, SIM в другом аппарате. Замеры ЛБП вне телефона и замена деталей на исправные вносятся при подтверждении причины в журнале.'**
  String get aboutIntro;

  /// No description provided for @aboutFormula.
  ///
  /// In ru, this message translates to:
  /// **'Поправка за частоту в практике: {k} · ln(доля × число версий); доля = ({alpha} · старт + подтверждённые) / ({alpha} + всего подтверждённых). Случаи по той же модели весят {weight}×. Версия выводится от 4 баллов, нужно минимум 4 отмеченные проверки.'**
  String aboutFormula(String k, String alpha, String weight);

  /// No description provided for @aboutStorage.
  ///
  /// In ru, this message translates to:
  /// **'Замеры и журнал хранятся локально на этом устройстве. Регулярно сохраняйте резервную копию JSON.'**
  String get aboutStorage;

  /// No description provided for @scenarioSummary.
  ///
  /// In ru, this message translates to:
  /// **'{hypotheses, plural, one{{hypotheses} версия} few{{hypotheses} версии} many{{hypotheses} версий} other{{hypotheses} версии}} · {questions, plural, one{{hypotheses} проверка} few{{hypotheses} проверки} many{{hypotheses} проверок} other{{hypotheses} проверки}} · {rules, plural, one{{hypotheses} правило} few{{hypotheses} правила} many{{hypotheses} правил} other{{hypotheses} правила}}'**
  String scenarioSummary(int hypotheses, int questions, int rules);

  /// No description provided for @hypothesisStart.
  ///
  /// In ru, this message translates to:
  /// **'Старт: {percent}% · Что делать дальше: {next}'**
  String hypothesisStart(int percent, String next);

  /// No description provided for @ruleCondition.
  ///
  /// In ru, this message translates to:
  /// **'{text}\nУсловие: {condition}'**
  String ruleCondition(String text, String condition);

  /// No description provided for @aboutScenarioSummary.
  ///
  /// In ru, this message translates to:
  /// **'{name}: {count} подтверждённых'**
  String aboutScenarioSummary(String name, int count);

  /// No description provided for @calcTitle.
  ///
  /// In ru, this message translates to:
  /// **'Калькулятор тока и мощности'**
  String get calcTitle;

  /// No description provided for @calcVoltage.
  ///
  /// In ru, this message translates to:
  /// **'Напряжение, В'**
  String get calcVoltage;

  /// No description provided for @calcCurrentA.
  ///
  /// In ru, this message translates to:
  /// **'Ток, А'**
  String get calcCurrentA;

  /// No description provided for @calcCurrentMa.
  ///
  /// In ru, this message translates to:
  /// **'Ток, мА'**
  String get calcCurrentMa;

  /// No description provided for @calcPower.
  ///
  /// In ru, this message translates to:
  /// **'Мощность'**
  String get calcPower;

  /// No description provided for @calcWatts.
  ///
  /// In ru, this message translates to:
  /// **'{value} Вт'**
  String calcWatts(String value);

  /// No description provided for @calcPut.
  ///
  /// In ru, this message translates to:
  /// **'Подставить В и А в проверки'**
  String get calcPut;

  /// No description provided for @calcHint.
  ///
  /// In ru, this message translates to:
  /// **'Вводите ток в А или мА.'**
  String get calcHint;

  /// No description provided for @calcNoFields.
  ///
  /// In ru, this message translates to:
  /// **'В этом обращении нет полей для В и А.'**
  String get calcNoFields;

  /// No description provided for @calcEnterValue.
  ///
  /// In ru, this message translates to:
  /// **'Введите напряжение или ток в калькулятор.'**
  String get calcEnterValue;

  /// No description provided for @calcApplied.
  ///
  /// In ru, this message translates to:
  /// **'Значения подставлены в проверки.'**
  String get calcApplied;

  /// No description provided for @selfCheckTitle.
  ///
  /// In ru, this message translates to:
  /// **'Самопроверка правил'**
  String get selfCheckTitle;

  /// No description provided for @selfCheckRun.
  ///
  /// In ru, this message translates to:
  /// **'Запустить'**
  String get selfCheckRun;

  /// No description provided for @selfCheckLine.
  ///
  /// In ru, this message translates to:
  /// **'{status} {scenario}: ожидалось «{expected}», получено «{actual}»'**
  String selfCheckLine(
    String status,
    String scenario,
    String expected,
    String actual,
  );

  /// No description provided for @scenariosLoaded.
  ///
  /// In ru, this message translates to:
  /// **'Загружено сценариев: {count}'**
  String scenariosLoaded(int count);

  /// No description provided for @resultNext.
  ///
  /// In ru, this message translates to:
  /// **'Что делать дальше: {next}'**
  String resultNext(String next);

  /// No description provided for @exampleDescription.
  ///
  /// In ru, this message translates to:
  /// **'заряжает, если пошевелить кабель'**
  String get exampleDescription;

  /// No description provided for @actTitle.
  ///
  /// In ru, this message translates to:
  /// **'АКТ ПРИЁМКИ'**
  String get actTitle;

  /// No description provided for @actSectionData.
  ///
  /// In ru, this message translates to:
  /// **'1. Данные'**
  String get actSectionData;

  /// No description provided for @actDevice.
  ///
  /// In ru, this message translates to:
  /// **'Аппарат: {value}.'**
  String actDevice(String value);

  /// No description provided for @actPlatform.
  ///
  /// In ru, this message translates to:
  /// **'Платформа: {value}.'**
  String actPlatform(String value);

  /// No description provided for @actDateLine.
  ///
  /// In ru, this message translates to:
  /// **'Дата приёма: {date}.'**
  String actDateLine(String date);

  /// No description provided for @actComplaint.
  ///
  /// In ru, this message translates to:
  /// **'Обращение: {value}.'**
  String actComplaint(String value);

  /// No description provided for @actClientWords.
  ///
  /// In ru, this message translates to:
  /// **'Со слов клиента: «{text}».'**
  String actClientWords(String text);

  /// No description provided for @actNotSpecifiedM.
  ///
  /// In ru, this message translates to:
  /// **'не указан'**
  String get actNotSpecifiedM;

  /// No description provided for @actNotSpecifiedF.
  ///
  /// In ru, this message translates to:
  /// **'не указана'**
  String get actNotSpecifiedF;

  /// No description provided for @actExtraLock.
  ///
  /// In ru, this message translates to:
  /// **'Сведения о блокировке'**
  String get actExtraLock;

  /// No description provided for @actFindMyUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Данные Find My / Apple ID не уточнены.'**
  String get actFindMyUnknown;

  /// No description provided for @actFrfUnknown.
  ///
  /// In ru, this message translates to:
  /// **'Данные Google-аккаунта / FRP не уточнены.'**
  String get actFrfUnknown;

  /// No description provided for @actSectionInspection.
  ///
  /// In ru, this message translates to:
  /// **'2. Осмотр при клиенте'**
  String get actSectionInspection;

  /// No description provided for @actNoVisibleDamage.
  ///
  /// In ru, this message translates to:
  /// **'Видимых признаков вмешательства, влаги и повреждений не обнаружено.'**
  String get actNoVisibleDamage;

  /// No description provided for @actNoDeviations.
  ///
  /// In ru, this message translates to:
  /// **'По проверенным пунктам отклонений не выявлено.'**
  String get actNoDeviations;

  /// No description provided for @actUnchecked.
  ///
  /// In ru, this message translates to:
  /// **'Не проверялись: {items}.'**
  String actUnchecked(String items);

  /// No description provided for @actSectionResults.
  ///
  /// In ru, this message translates to:
  /// **'3. Результаты диагностики'**
  String get actSectionResults;

  /// No description provided for @actFindings.
  ///
  /// In ru, this message translates to:
  /// **'Выявлено: {items}.'**
  String actFindings(String items);

  /// No description provided for @actMeasurements.
  ///
  /// In ru, this message translates to:
  /// **'Измерения: {items}.'**
  String actMeasurements(String items);

  /// No description provided for @actNegativeOne.
  ///
  /// In ru, this message translates to:
  /// **'Ещё одна проверка — без отклонений.'**
  String get actNegativeOne;

  /// No description provided for @actNegativeMany.
  ///
  /// In ru, this message translates to:
  /// **'Ещё {count, plural, one{{count} проверка} few{{count} проверки} many{{count} проверок} other{{count} проверки}} — без отклонений.'**
  String actNegativeMany(int count);

  /// No description provided for @actConfirmed.
  ///
  /// In ru, this message translates to:
  /// **'Подтверждённая причина: {value}.'**
  String actConfirmed(String value);

  /// No description provided for @actBasis.
  ///
  /// In ru, this message translates to:
  /// **'Основание подтверждения: {value}.'**
  String actBasis(String value);

  /// No description provided for @actSectionConclusion.
  ///
  /// In ru, this message translates to:
  /// **'4. Предварительное заключение и риски'**
  String get actSectionConclusion;

  /// No description provided for @actLikelyCause.
  ///
  /// In ru, this message translates to:
  /// **'Наиболее вероятная причина: {name}; относительная оценка около {share}% ({score}).'**
  String actLikelyCause(String name, int share, String score);

  /// No description provided for @actAlsoConsidered.
  ///
  /// In ru, this message translates to:
  /// **'Также рассматривается причина: {name} ({score}).'**
  String actAlsoConsidered(String name, String score);

  /// No description provided for @actNotEnoughData.
  ///
  /// In ru, this message translates to:
  /// **'Для предварительного заключения недостаточно данных: отмечено {answered} из {minimum} необходимых проверок.'**
  String actNotEnoughData(int answered, int minimum);

  /// No description provided for @actNoExtraRisks.
  ///
  /// In ru, this message translates to:
  /// **'Дополнительные риски по отмеченным пунктам не выявлены.'**
  String get actNoExtraRisks;

  /// No description provided for @actSectionSignatures.
  ///
  /// In ru, this message translates to:
  /// **'5. Подписи'**
  String get actSectionSignatures;

  /// No description provided for @actSignatures.
  ///
  /// In ru, this message translates to:
  /// **'Клиент: ____________________    Приёмщик: ____________________'**
  String get actSignatures;

  /// No description provided for @actSignatureDate.
  ///
  /// In ru, this message translates to:
  /// **'Дата: {date}.'**
  String actSignatureDate(String date);

  /// No description provided for @actWarningBattery.
  ///
  /// In ru, this message translates to:
  /// **'Обнаружено вздутие аккумулятора: не оставлять аппарат на зарядке; разборка связана с дополнительным риском.'**
  String get actWarningBattery;

  /// No description provided for @actWarningMoisture.
  ///
  /// In ru, this message translates to:
  /// **'Зафиксированы признаки влаги: возможны скрытые повреждения; необходимость чистки и риск для сохранности данных следует обсудить с клиентом до вскрытия.'**
  String get actWarningMoisture;

  /// No description provided for @actFindingMoisture.
  ///
  /// In ru, this message translates to:
  /// **'Обнаружены следы влаги.'**
  String get actFindingMoisture;

  /// No description provided for @actFindingDrop.
  ///
  /// In ru, this message translates to:
  /// **'Зафиксированы признаки падения или удара.'**
  String get actFindingDrop;

  /// No description provided for @actFindingPreviousRepair.
  ///
  /// In ru, this message translates to:
  /// **'Имеются сведения о предыдущем ремонте.'**
  String get actFindingPreviousRepair;

  /// No description provided for @actFindingAfterUpdate.
  ///
  /// In ru, this message translates to:
  /// **'Неисправность появилась после обновления или сброса.'**
  String get actFindingAfterUpdate;

  /// No description provided for @actFindingMoistureIndicator.
  ///
  /// In ru, this message translates to:
  /// **'Сработал индикатор влаги.'**
  String get actFindingMoistureIndicator;

  /// No description provided for @actFindingSwollen.
  ///
  /// In ru, this message translates to:
  /// **'Обнаружено вздутие аккумулятора или приподнятие дисплея.'**
  String get actFindingSwollen;

  /// No description provided for @actFindingDeformed.
  ///
  /// In ru, this message translates to:
  /// **'Обнаружена деформация рамы или корпуса.'**
  String get actFindingDeformed;

  /// No description provided for @actFindingOpened.
  ///
  /// In ru, this message translates to:
  /// **'Обнаружены следы вскрытия или неоригинальные детали.'**
  String get actFindingOpened;

  /// No description provided for @actFindingGeneric.
  ///
  /// In ru, this message translates to:
  /// **'Отмечено: {label}.'**
  String actFindingGeneric(String label);

  /// No description provided for @calibrationReason.
  ///
  /// In ru, this message translates to:
  /// **'частота в практике: старт {start}% → с журналом {current}%'**
  String calibrationReason(int start, int current);

  /// No description provided for @calibrationReasonStart.
  ///
  /// In ru, this message translates to:
  /// **'частота в практике: стартовая оценка {start}%'**
  String calibrationReasonStart(int start);

  /// No description provided for @aboutVersion.
  ///
  /// In ru, this message translates to:
  /// **'Версия приложения: {version}'**
  String aboutVersion(String version);

  /// No description provided for @deviceRecoveryHint.
  ///
  /// In ru, this message translates to:
  /// **'Как войти в Recovery'**
  String get deviceRecoveryHint;

  /// No description provided for @deviceChipUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'недоступно'**
  String get deviceChipUnavailable;

  /// No description provided for @deviceRowBatteryHealthCapacity.
  ///
  /// In ru, this message translates to:
  /// **'Состояние батареи (макс. ёмкость)'**
  String get deviceRowBatteryHealthCapacity;

  /// No description provided for @deviceRestrictedAndroid.
  ///
  /// In ru, this message translates to:
  /// **'ограничено Android 10+'**
  String get deviceRestrictedAndroid;

  /// No description provided for @deviceUnavailableGroup.
  ///
  /// In ru, this message translates to:
  /// **'Недоступно ({count})'**
  String deviceUnavailableGroup(int count);

  /// No description provided for @deviceChipEstimated.
  ///
  /// In ru, this message translates to:
  /// **'≈ оценка'**
  String get deviceChipEstimated;

  /// No description provided for @deviceChipError.
  ///
  /// In ru, this message translates to:
  /// **'ошибка чтения'**
  String get deviceChipError;

  /// No description provided for @deviceRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить'**
  String get deviceRetry;

  /// No description provided for @deviceCopy.
  ///
  /// In ru, this message translates to:
  /// **'Копировать'**
  String get deviceCopy;

  /// No description provided for @deviceCopied.
  ///
  /// In ru, this message translates to:
  /// **'Скопировано'**
  String get deviceCopied;

  /// No description provided for @deviceGroupGeneral.
  ///
  /// In ru, this message translates to:
  /// **'Общее'**
  String get deviceGroupGeneral;

  /// No description provided for @deviceGroupBattery.
  ///
  /// In ru, this message translates to:
  /// **'Батарея'**
  String get deviceGroupBattery;

  /// No description provided for @deviceGroupMemory.
  ///
  /// In ru, this message translates to:
  /// **'Память и сеть'**
  String get deviceGroupMemory;

  /// No description provided for @deviceRowVoltage.
  ///
  /// In ru, this message translates to:
  /// **'Напряжение'**
  String get deviceRowVoltage;

  /// No description provided for @deviceRowCurrent.
  ///
  /// In ru, this message translates to:
  /// **'Ток'**
  String get deviceRowCurrent;

  /// No description provided for @deviceRowDesignCapacity.
  ///
  /// In ru, this message translates to:
  /// **'Паспортная ёмкость'**
  String get deviceRowDesignCapacity;

  /// No description provided for @deviceRowWear.
  ///
  /// In ru, this message translates to:
  /// **'Износ'**
  String get deviceRowWear;

  /// No description provided for @deviceRowTemperature.
  ///
  /// In ru, this message translates to:
  /// **'Температура'**
  String get deviceRowTemperature;

  /// No description provided for @deviceRowImei.
  ///
  /// In ru, this message translates to:
  /// **'IMEI'**
  String get deviceRowImei;

  /// No description provided for @deviceRowMeid.
  ///
  /// In ru, this message translates to:
  /// **'MEID'**
  String get deviceRowMeid;

  /// No description provided for @deviceRowWifiMac.
  ///
  /// In ru, this message translates to:
  /// **'MAC Wi-Fi'**
  String get deviceRowWifiMac;

  /// No description provided for @deviceRowBtMac.
  ///
  /// In ru, this message translates to:
  /// **'MAC Bluetooth'**
  String get deviceRowBtMac;

  /// No description provided for @deviceRefresh.
  ///
  /// In ru, this message translates to:
  /// **'Обновить'**
  String get deviceRefresh;

  /// No description provided for @deviceExportJson.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт в JSON'**
  String get deviceExportJson;

  /// No description provided for @deviceReferenceValue.
  ///
  /// In ru, this message translates to:
  /// **'справочное значение'**
  String get deviceReferenceValue;

  /// No description provided for @deviceRingCharge.
  ///
  /// In ru, this message translates to:
  /// **'текущий заряд АКБ'**
  String get deviceRingCharge;

  /// No description provided for @probeLabelInstalled.
  ///
  /// In ru, this message translates to:
  /// **'Зонд установлен'**
  String get probeLabelInstalled;

  /// No description provided for @probeLabelNotInstalled.
  ///
  /// In ru, this message translates to:
  /// **'Зонд не установлен'**
  String get probeLabelNotInstalled;

  /// No description provided for @probeLabelRemoved.
  ///
  /// In ru, this message translates to:
  /// **'Зонд удалён'**
  String get probeLabelRemoved;

  /// No description provided for @probeLabelMaybeLeft.
  ///
  /// In ru, this message translates to:
  /// **'Зонд мог остаться — удалится при следующем подключении'**
  String get probeLabelMaybeLeft;

  /// No description provided for @probeRemoveButton.
  ///
  /// In ru, this message translates to:
  /// **'Удалить зонд с устройства'**
  String get probeRemoveButton;

  /// No description provided for @probeRemoving.
  ///
  /// In ru, this message translates to:
  /// **'Удаление…'**
  String get probeRemoving;

  /// No description provided for @probeRemoveFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось удалить зонд'**
  String get probeRemoveFailed;

  /// No description provided for @probeRemoveManual.
  ///
  /// In ru, this message translates to:
  /// **'Выполните вручную: {command}'**
  String probeRemoveManual(String command);

  /// No description provided for @probeInstallDisabled.
  ///
  /// In ru, this message translates to:
  /// **'Установка зонда запрещена на устройстве — включите «Установка через USB» в настройках разработчика (Xiaomi/Honor)'**
  String get probeInstallDisabled;

  /// No description provided for @probeUnauthorized.
  ///
  /// In ru, this message translates to:
  /// **'Устройство не авторизовано для ADB — подтвердите отладку на телефоне'**
  String get probeUnauthorized;

  /// No description provided for @probeTargetSdkRejected.
  ///
  /// In ru, this message translates to:
  /// **'Устройство отклонило установку зонда (targetSdk)'**
  String get probeTargetSdkRejected;

  /// No description provided for @probeDeviceOffline.
  ///
  /// In ru, this message translates to:
  /// **'Устройство отключилось во время работы зонда'**
  String get probeDeviceOffline;

  /// No description provided for @probeDowngrade.
  ///
  /// In ru, this message translates to:
  /// **'Устройство отклонило обновление зонда (версия)'**
  String get probeDowngrade;

  /// No description provided for @probeInstallFailed.
  ///
  /// In ru, this message translates to:
  /// **'Установка зонда не удалась — подробности в журнале'**
  String get probeInstallFailed;

  /// No description provided for @probeNoResult.
  ///
  /// In ru, this message translates to:
  /// **'Зонд не вернул данные'**
  String get probeNoResult;

  /// No description provided for @probeUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Зонд недоступен (adb не найден)'**
  String get probeUnavailable;

  /// No description provided for @probeApkMissing.
  ///
  /// In ru, this message translates to:
  /// **'APK зонда отсутствует в сборке'**
  String get probeApkMissing;

  /// No description provided for @supportTitle.
  ///
  /// In ru, this message translates to:
  /// **'Поддержать проект'**
  String get supportTitle;

  /// No description provided for @supportHint.
  ///
  /// In ru, this message translates to:
  /// **'Если приложение сэкономило вам время, можно поддержать его разработку на Boosty. Кнопка открывает страницу поддержки в браузере.'**
  String get supportHint;

  /// No description provided for @supportBoostyButton.
  ///
  /// In ru, this message translates to:
  /// **'Поддержать на Boosty'**
  String get supportBoostyButton;

  /// No description provided for @supportOpenFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть ссылку. Проверьте, что доступен браузер, и попробуйте снова.'**
  String get supportOpenFailed;

  /// No description provided for @bottomBarCollapse.
  ///
  /// In ru, this message translates to:
  /// **'Свернуть нижнюю панель'**
  String get bottomBarCollapse;

  /// No description provided for @bottomBarExpand.
  ///
  /// In ru, this message translates to:
  /// **'Развернуть нижнюю панель'**
  String get bottomBarExpand;

  /// No description provided for @bottomBarHandleHint.
  ///
  /// In ru, this message translates to:
  /// **'Потяните панель вниз, чтобы свернуть, или вверх, чтобы развернуть. Двойное касание переключает панель.'**
  String get bottomBarHandleHint;

  /// No description provided for @deviceHeaderConnected.
  ///
  /// In ru, this message translates to:
  /// **'Подключено устройств: {count}'**
  String deviceHeaderConnected(int count);

  /// No description provided for @deviceNamePending.
  ///
  /// In ru, this message translates to:
  /// **'Определение модели…'**
  String get deviceNamePending;

  /// No description provided for @deviceStatusLoading.
  ///
  /// In ru, this message translates to:
  /// **'Получение данных…'**
  String get deviceStatusLoading;

  /// No description provided for @deviceStatusReady.
  ///
  /// In ru, this message translates to:
  /// **'Данные получены'**
  String get deviceStatusReady;

  /// No description provided for @deviceStatusProbeMissing.
  ///
  /// In ru, this message translates to:
  /// **'Зонд не установлен'**
  String get deviceStatusProbeMissing;

  /// No description provided for @deviceStatusDisconnected.
  ///
  /// In ru, this message translates to:
  /// **'Устройство отключилось'**
  String get deviceStatusDisconnected;

  /// No description provided for @deviceStatusError.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось получить данные'**
  String get deviceStatusError;

  /// No description provided for @deviceUpdatedJustNow.
  ///
  /// In ru, this message translates to:
  /// **'обновлено только что'**
  String get deviceUpdatedJustNow;

  /// No description provided for @deviceUpdatedAgo.
  ///
  /// In ru, this message translates to:
  /// **'обновлено {count} с назад'**
  String deviceUpdatedAgo(int count);

  /// No description provided for @deviceUnknownValue.
  ///
  /// In ru, this message translates to:
  /// **'н/д'**
  String get deviceUnknownValue;

  /// No description provided for @deviceStatusStale.
  ///
  /// In ru, this message translates to:
  /// **'данные устарели'**
  String get deviceStatusStale;

  /// No description provided for @journalSearchHintShort.
  ///
  /// In ru, this message translates to:
  /// **'Поиск по модели…'**
  String get journalSearchHintShort;

  /// No description provided for @androidDoctorButton.
  ///
  /// In ru, this message translates to:
  /// **'Диагностика Android'**
  String get androidDoctorButton;

  /// No description provided for @androidDoctorTitle.
  ///
  /// In ru, this message translates to:
  /// **'Диагностика и исправление Android'**
  String get androidDoctorTitle;

  /// No description provided for @androidDoctorRunning.
  ///
  /// In ru, this message translates to:
  /// **'Проверка подключения…'**
  String get androidDoctorRunning;

  /// No description provided for @androidDoctorAutoFix.
  ///
  /// In ru, this message translates to:
  /// **'Исправить автоматически'**
  String get androidDoctorAutoFix;

  /// No description provided for @androidDoctorRepairServer.
  ///
  /// In ru, this message translates to:
  /// **'Перезапустить ADB-сервер'**
  String get androidDoctorRepairServer;

  /// No description provided for @androidDoctorReconnect.
  ///
  /// In ru, this message translates to:
  /// **'Запросить авторизацию'**
  String get androidDoctorReconnect;

  /// No description provided for @androidDoctorRestartUsb.
  ///
  /// In ru, this message translates to:
  /// **'Перезапустить USB-интерфейс'**
  String get androidDoctorRestartUsb;

  /// No description provided for @androidDoctorRestartUsbAdmin.
  ///
  /// In ru, this message translates to:
  /// **'Перезапустить USB (админ)'**
  String get androidDoctorRestartUsbAdmin;

  /// No description provided for @androidDoctorDeviceManager.
  ///
  /// In ru, this message translates to:
  /// **'Диспетчер устройств'**
  String get androidDoctorDeviceManager;

  /// No description provided for @androidDoctorCopyReport.
  ///
  /// In ru, this message translates to:
  /// **'Копировать отчёт'**
  String get androidDoctorCopyReport;

  /// No description provided for @androidDoctorCopied.
  ///
  /// In ru, this message translates to:
  /// **'Отчёт скопирован (серийники скрыты).'**
  String get androidDoctorCopied;

  /// No description provided for @androidDoctorRefresh.
  ///
  /// In ru, this message translates to:
  /// **'Проверить снова'**
  String get androidDoctorRefresh;

  /// No description provided for @androidDoctorActionOk.
  ///
  /// In ru, this message translates to:
  /// **'Действие выполнено — состояние подключения обновлено.'**
  String get androidDoctorActionOk;

  /// No description provided for @androidDoctorActionFailed.
  ///
  /// In ru, this message translates to:
  /// **'Автоматически исправить не удалось — смотрите статус ниже и шаги вручную.'**
  String get androidDoctorActionFailed;

  /// No description provided for @androidDoctorNeedsAdmin.
  ///
  /// In ru, this message translates to:
  /// **'Для перезапуска USB-устройства Windows требует права администратора. Нажмите «Перезапустить USB (админ)» и подтвердите окно UAC.'**
  String get androidDoctorNeedsAdmin;

  /// No description provided for @androidDoctorLabelAdb.
  ///
  /// In ru, this message translates to:
  /// **'Файл adb.exe'**
  String get androidDoctorLabelAdb;

  /// No description provided for @androidDoctorLabelServer.
  ///
  /// In ru, this message translates to:
  /// **'ADB-сервер на ПК'**
  String get androidDoctorLabelServer;

  /// No description provided for @androidDoctorServerOk.
  ///
  /// In ru, this message translates to:
  /// **'работает'**
  String get androidDoctorServerOk;

  /// No description provided for @androidDoctorServerDown.
  ///
  /// In ru, this message translates to:
  /// **'не отвечает или не запущен'**
  String get androidDoctorServerDown;

  /// No description provided for @androidDoctorLabelUsb.
  ///
  /// In ru, this message translates to:
  /// **'Перечисление USB в Windows'**
  String get androidDoctorLabelUsb;

  /// No description provided for @androidDoctorUsbOk.
  ///
  /// In ru, this message translates to:
  /// **'доступно'**
  String get androidDoctorUsbOk;

  /// No description provided for @androidDoctorUsbFailed.
  ///
  /// In ru, this message translates to:
  /// **'ошибка чтения PnP (WMI/реестр)'**
  String get androidDoctorUsbFailed;

  /// No description provided for @androidDoctorLabelDevices.
  ///
  /// In ru, this message translates to:
  /// **'Устройства в adb'**
  String get androidDoctorLabelDevices;

  /// No description provided for @androidDoctorProblemCodePrefix.
  ///
  /// In ru, this message translates to:
  /// **'Код ошибки Windows'**
  String get androidDoctorProblemCodePrefix;

  /// No description provided for @androidFindingAdbMissingTitle.
  ///
  /// In ru, this message translates to:
  /// **'Не найден adb.exe'**
  String get androidFindingAdbMissingTitle;

  /// No description provided for @androidFindingAdbMissingBody.
  ///
  /// In ru, this message translates to:
  /// **'Встроенный инструмент не найден в папке bin рядом с программой и не найден в PATH/ANDROID_HOME. Переустановите приложение или установите Android platform-tools.'**
  String get androidFindingAdbMissingBody;

  /// No description provided for @androidFindingServerRemoteHostBlockedTitle.
  ///
  /// In ru, this message translates to:
  /// **'ADB-сервер заблокирован настройкой окружения'**
  String get androidFindingServerRemoteHostBlockedTitle;

  /// No description provided for @androidFindingServerRemoteHostBlockedBody.
  ///
  /// In ru, this message translates to:
  /// **'Переменная ADB_SERVER_SOCKET задаёт tcp-адрес — adb считает сервер удалённым и отказывается запускать локальный демон («cannot start server on remote host»). Исправление запускает демон с очищенной переменной.'**
  String get androidFindingServerRemoteHostBlockedBody;

  /// No description provided for @androidFindingServerNotRunningTitle.
  ///
  /// In ru, this message translates to:
  /// **'ADB-сервер на компьютере не работает'**
  String get androidFindingServerNotRunningTitle;

  /// No description provided for @androidFindingServerNotRunningBody.
  ///
  /// In ru, this message translates to:
  /// **'Клиенту не удаётся подключиться к 127.0.0.1:5037, поэтому Android-устройства не передаются приложению. «Исправить автоматически» или «Перезапустить ADB-сервер» запустит встроенный демон и переподключит мониторинг.'**
  String get androidFindingServerNotRunningBody;

  /// No description provided for @androidFindingServerVersionMismatchTitle.
  ///
  /// In ru, this message translates to:
  /// **'Конфликт версий ADB-серверов'**
  String get androidFindingServerVersionMismatchTitle;

  /// No description provided for @androidFindingServerVersionMismatchBody.
  ///
  /// In ru, this message translates to:
  /// **'Порт 5037 занят другим adb.exe другой версии (сторонняя программа, эмулятор или Android SDK). Нажмите «Перезапустить ADB-сервер», чтобы перейти на встроенный adb, и закройте сторонние программы, перехватывающие ADB (HiSuite, scrcpy, эмуляторы).'**
  String get androidFindingServerVersionMismatchBody;

  /// No description provided for @androidFindingUsbEnumerationFailedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось получить список USB-устройств'**
  String get androidFindingUsbEnumerationFailedTitle;

  /// No description provided for @androidFindingUsbEnumerationFailedBody.
  ///
  /// In ru, this message translates to:
  /// **'Windows не вернула данные PnP-перечисления (сбой WMI/реестра или превышено время ожидания). Нажмите «Проверить снова» или откройте «Диспетчер устройств».'**
  String get androidFindingUsbEnumerationFailedBody;

  /// No description provided for @androidFindingUsbDriverProblemTitle.
  ///
  /// In ru, this message translates to:
  /// **'Проблема с USB-драйвером Android / ADB'**
  String get androidFindingUsbDriverProblemTitle;

  /// No description provided for @androidFindingUsbDriverProblemBody.
  ///
  /// In ru, this message translates to:
  /// **'Интерфейс Android или ADB сообщает об ошибке драйвера (код 28 — драйвер не установлен, код 43 — сбой устройства, код 10 — не запускается). Попробуйте перезапустить USB-интерфейс, сменить порт/кабель, а в «Диспетчере устройств» вручную выбрать драйвер «Android ADB Interface» (WinUSB).'**
  String get androidFindingUsbDriverProblemBody;

  /// No description provided for @androidFindingUnauthorizedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Подтвердите отладку на экране телефона'**
  String get androidFindingUnauthorizedTitle;

  /// No description provided for @androidFindingUnauthorizedBody.
  ///
  /// In ru, this message translates to:
  /// **'Телефон подключён и виден ADB, но не доверяет ключу этого ПК. Разблокируйте телефон и нажмите «Разрешить» в окне «Разрешить отладку по USB?» (отметьте «Всегда разрешать с этого компьютера»). Если окна нет — нажмите «Запросить авторизацию» и проверьте шаги ниже.'**
  String get androidFindingUnauthorizedBody;

  /// No description provided for @androidFindingOfflineTitle.
  ///
  /// In ru, this message translates to:
  /// **'Телефон в состоянии offline'**
  String get androidFindingOfflineTitle;

  /// No description provided for @androidFindingOfflineBody.
  ///
  /// In ru, this message translates to:
  /// **'Соединение adb зависло (часто после переключения USB-режима, сна телефона или перезагрузки). Нажмите «Исправить автоматически» или «Перезапустить ADB-сервер», затем при необходимости переподключите кабель.'**
  String get androidFindingOfflineBody;

  /// No description provided for @androidFindingDebuggingDisabledTitle.
  ///
  /// In ru, this message translates to:
  /// **'Телефон виден на USB, но ADB его не показывает'**
  String get androidFindingDebuggingDisabledTitle;

  /// No description provided for @androidFindingDebuggingDisabledBody.
  ///
  /// In ru, this message translates to:
  /// **'Возможные причины: выключена «Отладка по USB», стоит режим «Только зарядка» или Windows не подхватила драйвер ADB-интерфейса. Включите отладку, выберите «Передача файлов (MTP)» в шторке USB и проверьте «Диспетчер устройств».'**
  String get androidFindingDebuggingDisabledBody;

  /// No description provided for @androidFindingNoPhoneOnUsbTitle.
  ///
  /// In ru, this message translates to:
  /// **'Телефон не определяется на шине USB'**
  String get androidFindingNoPhoneOnUsbTitle;

  /// No description provided for @androidFindingNoPhoneOnUsbBody.
  ///
  /// In ru, this message translates to:
  /// **'Проверьте, что кабель передаёт данные (многие кабели — только зарядка), вставьте его напрямую в USB-порт без хаба (лучше USB 2.0), откройте на телефоне уведомление USB и выберите «Передача файлов / MTP». Для полной диагностики затем включите «Отладку по USB».'**
  String get androidFindingNoPhoneOnUsbBody;

  /// No description provided for @androidFindingHealthyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Android подключён и авторизован'**
  String get androidFindingHealthyTitle;

  /// No description provided for @androidFindingHealthyBody.
  ///
  /// In ru, this message translates to:
  /// **'ADB-сервер работает, устройство отвечает в штатном состоянии. Исправление не требуется — можно закрыть панель.'**
  String get androidFindingHealthyBody;

  /// No description provided for @androidDoctorManualTitle.
  ///
  /// In ru, this message translates to:
  /// **'Инструкция: как включить и подтвердить отладку'**
  String get androidDoctorManualTitle;

  /// No description provided for @androidDoctorManualSteps.
  ///
  /// In ru, this message translates to:
  /// **'1. На телефоне откройте «Настройки → О телефоне» и 7 раз нажмите «Номер сборки» (для Honor/MagicOS: «О телефоне → Номер сборки»), чтобы включить режим разработчика.\n2. Откройте «Настройки → Система и обновления → Для разработчиков» (на части прошивок: «Система → Для разработчиков»).\n3. Включите переключатель «Отладка по USB». Если там есть «Отладка по USB (настройки безопасности)» — для чтения статистики достаточно обычной отладки.\n4. Не закрывая этот экран, нажмите в приложении «Запросить авторизацию» и сразу смотрите на экран телефона: появится окно «Разрешить отладку по USB?». Отметьте «Всегда разрешать с этого компьютера» и нажмите «ОК».\n5. Если окно не появляется: в меню «Для разработчиков» нажмите «Отозвать разрешения отладки по USB», переключите «Отладку по USB» выкл/вкл и отключите/подключите кабель.\n6. На телефоне в уведомлении USB (по умолчанию «Зарядка через USB») выберите режим «Передача файлов / MTP» или «Передача фото (PTP)». На Honor/MagicOS отладка также может не запускаться, пока активен режим только HDB/HiSuite — выключите «Разрешить HDB» в настройках безопасности, если он перехватывает USB.\n7. Попробуйте другой кабель или порт USB 2.0 на задней панели ПК (без USB-хаба), разблокированный экран телефона и отключённый режим питания «Экономия энергии».'**
  String get androidDoctorManualSteps;

  /// No description provided for @androidDoctorDriverSteps.
  ///
  /// In ru, this message translates to:
  /// **'Как проверить драйвер ADB в Windows вручную:\n1. Откройте «Диспетчер устройств» кнопкой ниже и разделы «Другие устройства» и «Переносные устройства».\n2. Если у телефона стоит восклицательный знак или «Неизвестное USB-устройство» — кликните правой кнопкой → «Обновить драйвер» → «Найти драйверы вручную» → «Выбрать драйвер из списка» → «Android Device» → «Android ADB Interface».\n3. Если «Android ADB Interface» в списке нет, установите Google USB Driver (пакет platform-tools / usb_driver) или драйвер производителя телефона, затем повторите проверку кнопкой «Проверить снова».'**
  String get androidDoctorDriverSteps;

  /// No description provided for @monitorCpuTitle.
  ///
  /// In ru, this message translates to:
  /// **'Процессор (CPU)'**
  String get monitorCpuTitle;

  /// No description provided for @monitorCoresTitle.
  ///
  /// In ru, this message translates to:
  /// **'Ядра'**
  String get monitorCoresTitle;

  /// No description provided for @monitorRamTitle.
  ///
  /// In ru, this message translates to:
  /// **'ОЗУ'**
  String get monitorRamTitle;

  /// No description provided for @monitorRamBatteryTitle.
  ///
  /// In ru, this message translates to:
  /// **'Память и батарея'**
  String get monitorRamBatteryTitle;

  /// No description provided for @monitorWindowLabel.
  ///
  /// In ru, this message translates to:
  /// **'60 с'**
  String get monitorWindowLabel;

  /// No description provided for @monitorCollecting.
  ///
  /// In ru, this message translates to:
  /// **'Сбор данных с устройства…'**
  String get monitorCollecting;

  /// No description provided for @monitorBatteryCharging.
  ///
  /// In ru, this message translates to:
  /// **'Заряжается'**
  String get monitorBatteryCharging;

  /// No description provided for @monitorBatteryDischarging.
  ///
  /// In ru, this message translates to:
  /// **'Разряд'**
  String get monitorBatteryDischarging;

  /// No description provided for @monitorBatteryFull.
  ///
  /// In ru, this message translates to:
  /// **'Заряжено'**
  String get monitorBatteryFull;

  /// No description provided for @monitorFreqUnit.
  ///
  /// In ru, this message translates to:
  /// **'МГц'**
  String get monitorFreqUnit;

  /// No description provided for @monitorToggleButton.
  ///
  /// In ru, this message translates to:
  /// **'Мониторинг устройства'**
  String get monitorToggleButton;

  /// No description provided for @androidFindingUsbAdbSilentTitle.
  ///
  /// In ru, this message translates to:
  /// **'USB ADB-интерфейс есть, но adb не может его открыть'**
  String get androidFindingUsbAdbSilentTitle;

  /// No description provided for @androidFindingUsbAdbSilentBody.
  ///
  /// In ru, this message translates to:
  /// **'Windows видит ADB Interface с рабочим драйвером, однако adb-серверу закрыт доступ к устройству (ошибка доступа к USB-дескриптору). Чаще всего интерфейс удерживает служба VMware USB Arbitrator / «Связь с телефоном» или порт завис после сна ПК. Нажмите «Перезапустить USB (админ)» и подтвердите UAC — либо физически переподключите кабель в другой порт USB на ПК. Затем на разблокированном телефоне проверьте, что «Отладка по USB» включена.'**
  String get androidFindingUsbAdbSilentBody;

  /// No description provided for @androidDoctorProgressDone.
  ///
  /// In ru, this message translates to:
  /// **'Выполнение шагов завершено — результат ниже'**
  String get androidDoctorProgressDone;

  /// No description provided for @androidDoctorFixedSuccess.
  ///
  /// In ru, this message translates to:
  /// **'Готово: телефон определён и авторизован — данные загружаются в карточку устройства.'**
  String get androidDoctorFixedSuccess;

  /// No description provided for @doctorStepStateDone.
  ///
  /// In ru, this message translates to:
  /// **'выполнено'**
  String get doctorStepStateDone;

  /// No description provided for @doctorStepStateFailed.
  ///
  /// In ru, this message translates to:
  /// **'ошибка шага'**
  String get doctorStepStateFailed;

  /// No description provided for @doctorStepStateRunning.
  ///
  /// In ru, this message translates to:
  /// **'выполняется…'**
  String get doctorStepStateRunning;

  /// No description provided for @doctorStepDiagnose.
  ///
  /// In ru, this message translates to:
  /// **'Проверка состояния ADB и USB перед выбором действия'**
  String get doctorStepDiagnose;

  /// No description provided for @doctorStepKillServer.
  ///
  /// In ru, this message translates to:
  /// **'Остановка предыдущего ADB-сервера'**
  String get doctorStepKillServer;

  /// No description provided for @doctorStepStartServer.
  ///
  /// In ru, this message translates to:
  /// **'Запуск локального ADB-сервера с чистым окружением'**
  String get doctorStepStartServer;

  /// No description provided for @doctorStepWaitDevices.
  ///
  /// In ru, this message translates to:
  /// **'Проверка списка устройств через adb devices'**
  String get doctorStepWaitDevices;

  /// No description provided for @doctorStepReconnectTrack.
  ///
  /// In ru, this message translates to:
  /// **'Переподключение живого мониторинга устройств приложения'**
  String get doctorStepReconnectTrack;

  /// No description provided for @doctorStepSendReconnect.
  ///
  /// In ru, this message translates to:
  /// **'Отправка телефону запроса повторного подключения (adb reconnect)'**
  String get doctorStepSendReconnect;

  /// No description provided for @doctorStepRestartUsb.
  ///
  /// In ru, this message translates to:
  /// **'Перезапуск USB ADB-интерфейса в Windows (pnputil)'**
  String get doctorStepRestartUsb;

  /// No description provided for @doctorStepWaitUsb.
  ///
  /// In ru, this message translates to:
  /// **'Ожидание повторного появления USB-интерфейса в Windows'**
  String get doctorStepWaitUsb;

  /// No description provided for @doctorStepVerify.
  ///
  /// In ru, this message translates to:
  /// **'Итоговая проверка: видит ли приложение и ADB телефон'**
  String get doctorStepVerify;

  /// No description provided for @monitorStartButton.
  ///
  /// In ru, this message translates to:
  /// **'Начать мониторинг'**
  String get monitorStartButton;

  /// No description provided for @monitorStopButton.
  ///
  /// In ru, this message translates to:
  /// **'Остановить мониторинг'**
  String get monitorStopButton;

  /// No description provided for @monitorStoppedNote.
  ///
  /// In ru, this message translates to:
  /// **'Мониторинг остановлен'**
  String get monitorStoppedNote;

  /// No description provided for @monitorIntervalLabel.
  ///
  /// In ru, this message translates to:
  /// **'Интервал'**
  String get monitorIntervalLabel;

  /// No description provided for @monitorSecShort.
  ///
  /// In ru, this message translates to:
  /// **'с'**
  String get monitorSecShort;

  /// No description provided for @monitorGpuTitle.
  ///
  /// In ru, this message translates to:
  /// **'GPU'**
  String get monitorGpuTitle;

  /// No description provided for @monitorGpuUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'Узел GPU найден, но не публикует счётчики нагрузки (на этой прошивке данные о загрузке GPU для shell недоступны).'**
  String get monitorGpuUnavailable;

  /// No description provided for @monitorSensorsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Температуры'**
  String get monitorSensorsTitle;

  /// No description provided for @monitorSensorColumn.
  ///
  /// In ru, this message translates to:
  /// **'Сенсор'**
  String get monitorSensorColumn;

  /// No description provided for @monitorTempColumn.
  ///
  /// In ru, this message translates to:
  /// **'Температура'**
  String get monitorTempColumn;

  /// No description provided for @monitorTempsEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Температуры недоступны'**
  String get monitorTempsEmpty;

  /// No description provided for @monitorProcessesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Топ процессов'**
  String get monitorProcessesTitle;

  /// No description provided for @monitorProcessesEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Список процессов пока недоступен'**
  String get monitorProcessesEmpty;

  /// No description provided for @monitorProcessNameHeader.
  ///
  /// In ru, this message translates to:
  /// **'Процесс'**
  String get monitorProcessNameHeader;

  /// No description provided for @monitorProcessMemHeader.
  ///
  /// In ru, this message translates to:
  /// **'ОЗУ %'**
  String get monitorProcessMemHeader;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
