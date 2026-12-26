// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Diagnostics';

  @override
  String get tabIntake => 'Intake';

  @override
  String get tabJournal => 'Journal';

  @override
  String get tabStatistics => 'Statistics';

  @override
  String get tabAbout => 'About';

  @override
  String get tabDevice => 'Device';

  @override
  String get menuLabel => 'Menu';

  @override
  String get menuCollapse => 'Collapse menu';

  @override
  String get menuExpand => 'Expand menu';

  @override
  String get deviceHeaderSubtitle => 'Connect a device';

  @override
  String get deviceSectionTitle => 'Device information';

  @override
  String get deviceFirmwareSectionTitle => 'Firmware';

  @override
  String get deviceSegmentInfo => 'Information';

  @override
  String get deviceSegmentFirmware => 'Firmware';

  @override
  String get deviceEmptyTitle => 'No device connected';

  @override
  String get deviceEmptyBody =>
      'Connect an Android phone or an iPhone over USB — its information appears here automatically.';

  @override
  String get deviceFirmwareEmptyTitle =>
      'Firmware is available for iPhone only';

  @override
  String get deviceFirmwareEmptyBody =>
      'Connect an iPhone over USB. This section is not available for Android devices.';

  @override
  String get deviceUnavailable => 'unavailable';

  @override
  String get devicePlatformAndroid => 'Android';

  @override
  String get devicePlatformIos => 'iPhone';

  @override
  String get devicePlatformUnknown => 'Unknown device';

  @override
  String get deviceModeNormal => 'Normal';

  @override
  String get deviceModeRecovery => 'Recovery';

  @override
  String get deviceModeDfu => 'DFU';

  @override
  String get deviceRowModel => 'Model';

  @override
  String get deviceRowManufacturer => 'Manufacturer';

  @override
  String get deviceRowOs => 'OS version';

  @override
  String get deviceRowId => 'Identifier';

  @override
  String get deviceRowConnection => 'Connection';

  @override
  String get deviceStateRow => 'adb state';

  @override
  String get deviceRowBattery => 'Battery';

  @override
  String get deviceRowCharging => 'Charging';

  @override
  String get deviceRowCycles => 'Cycles';

  @override
  String get deviceRowCapacity => 'Current charge';

  @override
  String get deviceRowRam => 'RAM';

  @override
  String get deviceRowStorage => 'Storage';

  @override
  String get deviceRowWifi => 'Wi-Fi';

  @override
  String get deviceRowUptime => 'Uptime';

  @override
  String get deviceConnectionUsb => 'USB';

  @override
  String get deviceConnectionWifi => 'Wi-Fi';

  @override
  String get deviceChargingViaPower => 'on external power';

  @override
  String get deviceChargeCharging => 'charging';

  @override
  String get deviceChargeDischarging => 'discharging';

  @override
  String get deviceChargeFull => 'full';

  @override
  String get deviceChargeNotCharging => 'not charging';

  @override
  String get deviceChargeUnknown => 'unknown';

  @override
  String get deviceHealthGood => 'good';

  @override
  String get deviceHealthOverheat => 'overheat';

  @override
  String get deviceHealthDead => 'dead';

  @override
  String get deviceHealthOvervoltage => 'overvoltage';

  @override
  String get deviceHealthFailure => 'failure';

  @override
  String get deviceHealthCold => 'cold';

  @override
  String get deviceHealthUnknown => 'unknown';

  @override
  String get deviceFreePrefix => 'free';

  @override
  String get deviceUnitGb => 'GB';

  @override
  String get deviceUnitMb => 'MB';

  @override
  String get deviceUnitMah => 'mAh';

  @override
  String get deviceWifiOff => 'off';

  @override
  String deviceUptimeFormat(int hours, int minutes) {
    return '$hours h $minutes m';
  }

  @override
  String get deviceIssueUnauthorized =>
      'Confirm USB debugging on the phone screen.';

  @override
  String get deviceIssueNoPermissions =>
      'Linux denies access to the device: add the adb udev rules (see the Android platform-tools documentation).';

  @override
  String get deviceIssueDebuggingDisabled =>
      'Enable USB debugging in the phone\'s developer settings.';

  @override
  String get deviceIssueTrust => 'Tap \"Trust\" on the iPhone and unlock it.';

  @override
  String get deviceIssueToolsMissing =>
      'ADB was not found: install Android platform-tools or check PATH.';

  @override
  String get deviceReasonAdbNotFound => 'adb not bundled with the app';

  @override
  String get deviceReasonNotAuthorized => 'debugging not authorized';

  @override
  String get deviceReasonOffline => 'device is offline';

  @override
  String get deviceReasonTimeout => 'timed out';

  @override
  String get deviceReasonCommandFailed => 'command failed';

  @override
  String get deviceReasonNotSupported => 'device does not report this data';

  @override
  String get deviceReasonShellUnavailable => 'could not start adb';

  @override
  String get deviceExportDiagnostics => 'Export diagnostics';

  @override
  String deviceFirmwareNormal(String device) {
    return '$device is connected in normal mode. Firmware restore arrives in an upcoming app update.';
  }

  @override
  String deviceFirmwareRecovery(String device) {
    return '$device is in Recovery mode. Firmware restore becomes available in an upcoming app update.';
  }

  @override
  String deviceFirmwareDfu(String device) {
    return '$device is in DFU mode. Firmware restore becomes available in an upcoming app update.';
  }

  @override
  String get restoreQueryVersion => 'Query the Apple-signed version';

  @override
  String get restoreLegalNote =>
      'Custom firmware and pwned DFU are out of scope. Activation Lock and the passcode are not bypassed — the app only informs about them.';

  @override
  String get restoreChecking => 'Querying the signed version…';

  @override
  String get restoreLatestLabel => 'Signed version';

  @override
  String get restoreSourceTitle => 'Firmware source';

  @override
  String get restoreSourceDownload => 'Download from Apple servers';

  @override
  String get restoreSourceLocal => 'Local IPSW';

  @override
  String get restoreModeTitle => 'Restore mode';

  @override
  String get restoreModeUpdate => 'Update (keep data)';

  @override
  String get restoreModeErase => 'Erase and restore';

  @override
  String get restoreModeEraseWarning =>
      'Erasing removes ALL data on the device irreversibly.';

  @override
  String get restoreModeUpdateNote =>
      'Update keeps user data. Only Apple-signed versions; internet required.';

  @override
  String get restoreEraseConfirmTitle => 'Erase the device?';

  @override
  String restoreEraseConfirmBody(String device) {
    return 'All data on $device will be erased irreversibly. Activation Lock and the passcode are not bypassed — they stay.';
  }

  @override
  String get restoreEraseConfirmAction => 'Erase and restore';

  @override
  String get restoreActionStart => 'Start restore';

  @override
  String get restoreActionCancel => 'Cancel';

  @override
  String get restoreCancelDisabled =>
      'Cancel unavailable: writing to the device';

  @override
  String get restoreCriticalBanner =>
      'Do not close the app or disconnect the device — a critical restore stage is running.';

  @override
  String get restoreCriticalTitle => 'Critical stage in progress';

  @override
  String get restoreCriticalBody =>
      'Interrupting now may leave the device unbootable. Wait for the stage to finish.';

  @override
  String get restoreCriticalStay => 'Stay in the app';

  @override
  String get restoreStagePreparing => 'Preparing…';

  @override
  String get restoreStageDownloading => 'Downloading firmware…';

  @override
  String get restoreStageVerifying => 'Verifying integrity…';

  @override
  String get restoreStageEnteringRecovery => 'Waiting for Recovery mode…';

  @override
  String get restoreStageExtracting => 'Extracting image…';

  @override
  String get restoreStageRestoring => 'Writing image to the device…';

  @override
  String get restoreStageUpdatingBaseband => 'Updating baseband…';

  @override
  String get restoreStageFinishing => 'Finishing…';

  @override
  String get restoreLog => 'Restore log';

  @override
  String get restoreDoneTitle => 'Restore finished';

  @override
  String get restoreDoneBody =>
      'The device will reboot. After setup, verify activation: Activation Lock stays on the device (no bypass was performed).';

  @override
  String get restoreCancelled =>
      'Restore cancelled on a safe stage — the device was not harmed.';

  @override
  String get restoreErrorSigningRefused =>
      'Apple no longer signs this version — restore the latest signed one.';

  @override
  String get restoreErrorUsbLost =>
      'The device connection was lost: replace the cable/port, put the iPhone into Recovery and try again.';

  @override
  String get restoreErrorNetwork =>
      'Network error while downloading firmware — check the internet and retry.';

  @override
  String get restoreErrorDeviceNotFound =>
      'Device not found: connect the iPhone and put it into Recovery.';

  @override
  String get restoreErrorGeneric =>
      'The restore failed — details are in the restore log.';

  @override
  String get restoreRetry => 'Retry';

  @override
  String get restoreNormalModeIntro =>
      'Firmware is available from Recovery or DFU mode. Put the iPhone into Recovery and return to this section.';

  @override
  String get restoreNormalModeSteps =>
      'How to enter Recovery (Face ID): connect the cable → press and release Volume up, then Volume down → hold the side button until the Recovery screen. Home-button models: hold Home + the side button.';

  @override
  String get themeLight => 'Light theme';

  @override
  String get themeDark => 'Dark theme';

  @override
  String get customizationTitle => 'Customization';

  @override
  String customizationSummary(String theme, String accent, String glass) {
    return 'Theme: $theme · Accent: $accent · Glass: $glass';
  }

  @override
  String get themeNameLight => 'Light';

  @override
  String get themeNameDark => 'Dark';

  @override
  String get customizationThemeGroup => 'Theme';

  @override
  String get customizationThemeSystem => 'System';

  @override
  String get customizationThemeSystemHint =>
      '“System” — the theme follows the device setting.';

  @override
  String get customizationColorsGroup => 'Colors';

  @override
  String get accentDefault => 'Default';

  @override
  String get accentViolet => 'Violet';

  @override
  String get accentGreen => 'Green';

  @override
  String get accentTeal => 'Teal';

  @override
  String get accentOrange => 'Orange';

  @override
  String get accentRed => 'Red';

  @override
  String get accentPink => 'Pink';

  @override
  String get accentCyan => 'Cyan';

  @override
  String get accentSaveFailed => 'Could not save the accent colour.';

  @override
  String get accentSaveError => 'Error while saving the accent colour.';

  @override
  String get updates => 'Updates';

  @override
  String get deviceInfoTitle => 'About device';

  @override
  String get clientInfoTitle => 'Customer information';

  @override
  String get clientInfoOptional => 'optional';

  @override
  String get clientInfoFilled => 'filled';

  @override
  String sectionChecks(String complaint) {
    return '3. Checks: $complaint';
  }

  @override
  String get fieldModel => 'Model';

  @override
  String get fieldModelHint => 'pick one or type manually';

  @override
  String get fieldComplaint => 'Client complaint in own words';

  @override
  String get fieldComplaintHint => 'e.g. charges only if the cable is wiggled';

  @override
  String get complaintsTitle => 'Client complaint';

  @override
  String get fieldPlatform => 'Platform';

  @override
  String get fieldClient => 'Client';

  @override
  String get fieldPhone => 'Phone';

  @override
  String get fieldImei => 'IMEI / serial number';

  @override
  String get fieldLock => 'Lock (Find My / FRP / passcode)';

  @override
  String get fieldKit => 'Accessories';

  @override
  String get fieldLook => 'Appearance';

  @override
  String get fieldPrepay => 'Prepayment';

  @override
  String get fieldConsent => 'Disassembly consent';

  @override
  String get consentGranted => 'Disassembly consent received';

  @override
  String get consentRefused => 'Client refused disassembly';

  @override
  String get platformNone => '—';

  @override
  String get platformOther => 'Other';

  @override
  String get actionSaveToJournal => 'Save to journal';

  @override
  String get actionExample => 'Example';

  @override
  String get actionClear => 'Clear';

  @override
  String get actionCopyAct => 'Copy act text';

  @override
  String get actionPrint => 'Print';

  @override
  String get actionCopyActShort => 'Copy act';

  @override
  String get actionPrintAct => 'Print act';

  @override
  String get actionOpen => 'Open';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionClose => 'Close';

  @override
  String get actionOpenSettings => 'Open settings';

  @override
  String get actionLater => 'Later';

  @override
  String get actionNext => 'Next';

  @override
  String get actionUndo => 'Undo';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionSelect => 'Select';

  @override
  String get actionInstall => 'Install';

  @override
  String get actionUpdateNow => 'Update now';

  @override
  String get actionSkipVersion => 'Skip this version';

  @override
  String get actionCheckNow => 'Check now';

  @override
  String get actionCheckUpdates => 'Check for updates';

  @override
  String get actionGoToIntake => 'Go to intake';

  @override
  String get actionMore => 'Journal actions';

  @override
  String get journalTitle => 'Journal';

  @override
  String get journalExportJson => 'Export JSON';

  @override
  String get journalExportCsv => 'Export CSV';

  @override
  String get journalImportJson => 'Import JSON';

  @override
  String get journalSearchHint => 'Search by model, complaint, note...';

  @override
  String get journalFilterStatus => 'Status';

  @override
  String get journalFilterComplaint => 'Complaint';

  @override
  String get journalStatusAll => 'All';

  @override
  String get journalStatusOpen => 'Open';

  @override
  String get journalStatusConfirmed => 'Confirmed';

  @override
  String get journalAllComplaints => 'All complaints';

  @override
  String get journalSelectRecords => 'Select records';

  @override
  String get journalClear => 'Clear journal';

  @override
  String journalSelectedCount(int count) {
    return 'Selected: $count';
  }

  @override
  String get journalEmptyTitle => 'The journal is empty';

  @override
  String get journalEmptyBody =>
      'Fill in the intake and tap \"Save to journal\" — records will appear here and statistics will start building.';

  @override
  String get journalFilteredEmptyTitle => 'Nothing matches the filters';

  @override
  String get journalFilteredEmptyBody =>
      'Change the search or reset the filters to see records.';

  @override
  String get journalBackupNever =>
      'Reminder: the journal has not been backed up yet.';

  @override
  String journalBackupDays(int days) {
    return 'Reminder: make a backup — the last export was $days days ago.';
  }

  @override
  String get journalStatusOpenBadge => 'open';

  @override
  String journalForecast(String complaint, String forecast) {
    return '$complaint · forecast: $forecast';
  }

  @override
  String journalRowSubtitle(String date, String model) {
    return '$date · $model';
  }

  @override
  String get deleteCaseTitle => 'Delete this case?';

  @override
  String deleteCaseMessage(String date, String model) {
    return '$date · $model. The record will be removed from the journal and statistics.';
  }

  @override
  String get deleteCaseConfirm => 'Delete';

  @override
  String get clearJournalTitle => 'Clear the journal?';

  @override
  String clearJournalMessage(int count) {
    return 'Records to delete: $count. This cannot be undone: the journal, statistics and related data will be erased.';
  }

  @override
  String get clearJournalConfirm => 'Clear';

  @override
  String get journalAlreadyEmpty => 'The journal is already empty.';

  @override
  String get recordDeleted => 'Record deleted';

  @override
  String recordsDeleted(int count) {
    return 'Records deleted: $count';
  }

  @override
  String recordsDeletedAnnouncement(int count) {
    return 'Records deleted: $count';
  }

  @override
  String get deleteUndone => 'Deletion undone';

  @override
  String selectRecordSemantics(String date) {
    return 'Select record $date';
  }

  @override
  String get statsTitle => 'Statistics';

  @override
  String get statsEvaluated => 'Cases evaluated';

  @override
  String get statsTop1 => 'Top-1 accuracy';

  @override
  String get statsTop2 => 'Top-2 accuracy';

  @override
  String get statsScenarios => 'Scenarios';

  @override
  String get statsTotalCases => 'Total cases';

  @override
  String get statsConfirmed => 'Confirmed';

  @override
  String get statsUniqueModels => 'Unique models';

  @override
  String statsConfirmedCount(int count) {
    return 'Confirmed: $count';
  }

  @override
  String get statsNoData => 'No confirmed cases with enough checks.';

  @override
  String statsMisses(int count) {
    return 'Misses ($count)';
  }

  @override
  String statsHitRate(int top1, int top2, int total, int p1, int p2) {
    return 'Tester hit rate: top-1 — $top1 of $total ($p1%), top-2 — $top2 of $total ($p2%).';
  }

  @override
  String statsStart(int percent, int observed, int current) {
    return 'Start $percent% · confirmed $observed · now $current%';
  }

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutHowItWorks => 'How it works';

  @override
  String get aboutDisplayTitle => 'Display and smoothness';

  @override
  String get displayCurrentRate => 'Current refresh rate';

  @override
  String get displayMaxRate => 'Display maximum';

  @override
  String get displayPowerSave => 'Battery saver';

  @override
  String get displayBySystem => 'system default';

  @override
  String get displayUnknown => 'unknown';

  @override
  String get displayOn => 'on';

  @override
  String get displayOff => 'off';

  @override
  String get displayPlatformManaged =>
      'On this platform the refresh rate is managed by the system.';

  @override
  String get displayLimit60 => 'Limit to 60 Hz';

  @override
  String get displayLimit60Subtitle =>
      'The highest display rate is used by default. Limiting it saves battery.';

  @override
  String hzValue(int hz) {
    return '$hz Hz';
  }

  @override
  String get languageTitle => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageRussian => 'Русский';

  @override
  String get languageEnglish => 'English';

  @override
  String get glassModeTitle => 'Liquid glass';

  @override
  String get accessibilityReduceMotion => 'Reduce motion';

  @override
  String get accessibilityReduceMotionHint =>
      'Short crossfades instead of springs and slides. The system \"reduce motion\" setting is honoured too.';

  @override
  String get accessibilityReduceTransparency => 'Reduce transparency';

  @override
  String get accessibilityReduceTransparencyHint =>
      'Glass fills get denser so text reads with more contrast; the blur stays in place.';

  @override
  String get glassModeFull => 'Full';

  @override
  String get glassModeSimplified => 'Simplified';

  @override
  String get glassModeFrosted => 'Frosted';

  @override
  String get glassModeOff => 'Off';

  @override
  String get glassModeFullDesc =>
      'Liquid glass: refraction, specular highlight, rim and touch response.';

  @override
  String get glassModeSimplifiedDesc =>
      'Glass without refraction: highlight and rim, much cheaper than full.';

  @override
  String get glassModeFrostedDesc =>
      'Frosted: translucent fill and backdrop blur without a shader. Works on every platform.';

  @override
  String get glassModeOffDesc =>
      'No blur and no glass layers: a solid fill with a border.';

  @override
  String get glassLoadHigh => 'high';

  @override
  String get glassLoadMedium => 'medium';

  @override
  String get glassLoadLow => 'low';

  @override
  String get glassLoadMinimal => 'minimal';

  @override
  String glassLoadLabel(String load) {
    return 'load: $load';
  }

  @override
  String get glassPlatformNote =>
      'Full glass is unavailable on this platform, so Frosterd is selected. You can enable Full manually, but the refraction shader may be unstable here.';

  @override
  String glassEffectiveQuality(String quality) {
    return 'Effective render quality: $quality. It degrades automatically when frames stop fitting the budget; the setting is stored on this device.';
  }

  @override
  String get glassQualityFull => 'full';

  @override
  String get glassQualityStandard => 'simplified';

  @override
  String get glassQualityMinimal => 'minimal';

  @override
  String get glassQualityPending => 'detecting…';

  @override
  String get updatesTitle => 'Updates';

  @override
  String get updatesAutoCheck => 'Check for updates automatically';

  @override
  String get updatesAutoCheckSubtitle => 'On launch and every 12 hours';

  @override
  String get updatesChannel => 'Update channel';

  @override
  String get updatesChannelStable => 'Stable — verified releases only';

  @override
  String get updatesChannelBeta =>
      'Beta — new features earlier, may be unstable';

  @override
  String get updatesCurrentVersion => 'Current version';

  @override
  String get updatesChecking => 'Checking…';

  @override
  String get updatesUpToDate => 'You have the latest version';

  @override
  String updatesAvailable(String version) {
    return 'Version $version is available';
  }

  @override
  String updatesMeta(String version, String date, String size) {
    return 'Version $version · $date · $size MB';
  }

  @override
  String updatesCurrentVersionLine(String version) {
    return 'Current version: $version';
  }

  @override
  String get updatesPreparing => 'Preparing the download…';

  @override
  String updatesProgress(String received, String total) {
    return '$received of $total MB';
  }

  @override
  String updatesProgressSpeed(String received, String total, String speed) {
    return '$received of $total MB · $speed MB/s';
  }

  @override
  String get updatesVerifying => 'Verifying the checksum…';

  @override
  String get updatesInstalling => 'Handing the update to the installer…';

  @override
  String get updatesInstallFromDmg =>
      'The update image is open. Drag the app into Applications, replace the old version and start the app again. If macOS says the app could not be opened: System Settings → Privacy & Security → Open Anyway.';

  @override
  String get updatesOpenApplications => 'Open Applications';

  @override
  String get updatesRestartAfterUpdate =>
      'The update is installed, starting the new version. This window closes on its own.';

  @override
  String get updatesDebHandedOff =>
      'The update package is open in the system installer. Finish the installation and start the app again.';

  @override
  String get updatesBetaWarningTitle => 'Switch to beta?';

  @override
  String get updatesBetaWarningBody =>
      'Beta builds ship earlier and may be unstable: expect bugs and possible data loss. You can return to the stable channel at any time.';

  @override
  String get updatesBetaConfirm => 'Enable beta';

  @override
  String get updatesChannelHint =>
      'The channel decides which updates the app offers. Returning to the stable channel goes through a rollback release with a higher build code.';

  @override
  String updatesChannelLatest(String version) {
    return 'Latest: $version';
  }

  @override
  String updatesBuild(int code) {
    return 'build $code';
  }

  @override
  String get updatesChannelStatusUnknown => 'Status: not checked';

  @override
  String get updatesChannelStatusUpdate => 'Update available';

  @override
  String get updatesChannelStatusCurrent => 'Already on the newest build';

  @override
  String get updatesChannelStatusRollback =>
      'Direct install impossible — needs a rollback release';

  @override
  String updatesVersionWithCode(String version, int code) {
    return '$version (build $code)';
  }

  @override
  String get updatesRollbackTitle => 'Return to the stable channel?';

  @override
  String updatesRollbackBody(
    String installed,
    String installedCode,
    String stable,
    String stableCode,
  ) {
    return 'The latest stable $stable (build $stableCode) is below the installed $installed (build $installedCode). Android rejects a downgrade. When a rollback release with a higher build ships, the app offers it as a regular update; until then the manual wizard keeps your data.';
  }

  @override
  String get updatesRollbackSwitch => 'Switch channel';

  @override
  String get updatesRollbackWizard => 'Rollback wizard…';

  @override
  String get rollbackWizardTitle => 'Back to the stable version';

  @override
  String get rollbackWizardIntroAndroid =>
      'Android never installs a downgrade in place: the app has to be removed. The wizard saves your data, downloads the chosen APK with a checksum check, helps with the uninstall and explains the install steps. Nothing is deleted without your confirmation.';

  @override
  String get rollbackWizardIntroMac =>
      'The image of the chosen version is downloaded and verified, then opened. Before replacing the app the wizard saves a data backup: old data may be incompatible with the new version.';

  @override
  String get rollbackWizardStart => 'Start';

  @override
  String get rollbackWizardDone => 'Done';

  @override
  String get rollbackWizardChooseBuild => 'Pick the version to download';

  @override
  String get rollbackWizardBackupBody =>
      'The backup is a JSON file with the journal and settings. Save it to Downloads: after reinstalling, import it via “Journal → Import JSON”.';

  @override
  String get rollbackWizardBackupAction => 'Save backup';

  @override
  String rollbackWizardBackupDone(String path) {
    return 'Saved: $path';
  }

  @override
  String rollbackWizardDownloading(String version) {
    return 'Downloading $version…';
  }

  @override
  String get rollbackWizardSavedDownloads =>
      'The verified APK is saved to Downloads.';

  @override
  String get rollbackWizardUninstallBody =>
      'Uninstalling removes the in-app journal and settings (the backup is already saved). Confirm the removal in the system dialog, then open the downloaded APK from Downloads, allow the install and import the backup on first launch.';

  @override
  String get rollbackWizardUninstallAction => 'Open system uninstall';

  @override
  String get rollbackWizardDmgBody =>
      'The image is open. Drag the app into Applications, replacing the installed version. The backup is saved: if the new version changes the data, import it again.';

  @override
  String get updatesDowngradeStay => 'Stay on beta';

  @override
  String get updatesLoadError => 'Failed to download the update.';

  @override
  String get updatesSettingsLoading => 'Update settings are still loading.';

  @override
  String get screenLoading => 'The screen is still loading. Please try again.';

  @override
  String get errorNetwork =>
      'Cannot reach the update server. Check your connection and try again.';

  @override
  String get errorRateLimited =>
      'The update server is rate limiting requests. Try again later.';

  @override
  String get errorManifest =>
      'Could not read the update description. Check the manifest address and the release repository.';

  @override
  String get errorNoArtifact => 'No update is published for this platform.';

  @override
  String get errorHash =>
      'The file checksum does not match. The download was cancelled.';

  @override
  String get errorSignature =>
      'The file signature is invalid. Installation cancelled.';

  @override
  String get errorDowngrade =>
      'The published version is not newer than the installed one.';

  @override
  String get errorNoSpace => 'Not enough free space to download the update.';

  @override
  String get errorPermission =>
      'Allow installs from this app: Settings → Apps → Diagnostics → Install unknown apps.';

  @override
  String get errorInstall => 'Could not install the update.';

  @override
  String get errorCancelled => 'Download cancelled.';

  @override
  String get errorUnknown => 'Unknown update error.';

  @override
  String get calendarPrevMonth => 'Previous month';

  @override
  String get calendarNextMonth => 'Next month';

  @override
  String get calendarPick => 'Pick';

  @override
  String get calendarTitle => 'Pick a date';

  @override
  String get dateIntake => 'Intake date';

  @override
  String get month1 => 'January';

  @override
  String get month2 => 'February';

  @override
  String get month3 => 'March';

  @override
  String get month4 => 'April';

  @override
  String get month5 => 'May';

  @override
  String get month6 => 'June';

  @override
  String get month7 => 'July';

  @override
  String get month8 => 'August';

  @override
  String get month9 => 'September';

  @override
  String get month10 => 'October';

  @override
  String get month11 => 'November';

  @override
  String get month12 => 'December';

  @override
  String get weekdayShortMon => 'Mon';

  @override
  String get weekdayShortTue => 'Tue';

  @override
  String get weekdayShortWed => 'Wed';

  @override
  String get weekdayShortThu => 'Thu';

  @override
  String get weekdayShortFri => 'Fri';

  @override
  String get weekdayShortSat => 'Sat';

  @override
  String get weekdayShortSun => 'Sun';

  @override
  String get resultsTitle => 'Result';

  @override
  String get resultsEmpty =>
      'Choose a client complaint: the required checks and the most likely causes will appear.';

  @override
  String get resultTopCause => 'Most likely cause';

  @override
  String get resultTwoClose => 'Two versions are close';

  @override
  String get resultAlternative => 'Alternative';

  @override
  String get resultNextChecks => 'What to check next:';

  @override
  String get resultAllVersions => 'All versions';

  @override
  String get resultWhyScore => 'Why this score';

  @override
  String get resultScoreNote =>
      'Scores rank versions; \"~%\" is a relative share, not a probability.';

  @override
  String get actBlockTitle => 'Intake act text';

  @override
  String get actSignatureClient =>
      'Client: ____________________    Technician: ____________________';

  @override
  String actDate(String date) {
    return 'Date: $date.';
  }

  @override
  String get storageUnavailable =>
      'Local storage is unavailable on this platform.';

  @override
  String get draftUnknownComplaint =>
      'The draft contains an unknown complaint.';

  @override
  String get restoreReadFailed => 'Could not read the saved data.';

  @override
  String get restoreCorrupted => 'The saved data format is corrupted.';

  @override
  String get storageOpenFailed => 'Could not open local storage.';

  @override
  String get dataSaveFailed => 'Could not save the data on this device.';

  @override
  String get dataSaveError => 'Error while writing data to the device.';

  @override
  String get themeSaveFailed => 'Could not save the theme setting.';

  @override
  String get themeSaveError => 'Error while saving the theme setting.';

  @override
  String get glassSaveFailed => 'Could not save the glass setting.';

  @override
  String get glassSaveError => 'Error while saving the glass setting.';

  @override
  String get languageSaveFailed => 'Could not save the language setting.';

  @override
  String get languageSaveError => 'Error while saving the language setting.';

  @override
  String get clearFormTitle => 'Clear the form?';

  @override
  String get clearFormBody =>
      'All unsaved marks for the current device will be reset.';

  @override
  String get chooseComplaintFirst => 'Choose a client complaint first.';

  @override
  String get observationSection => '2. Inspection in front of the client';

  @override
  String get observationHint =>
      'Only what can be seen and checked without opening the device.';

  @override
  String get observationAllNo => 'All inspection checks: no';

  @override
  String get filterAll => 'All';

  @override
  String get filterUnchecked => 'Not checked';

  @override
  String get filterChecked => 'Checked';

  @override
  String get noChecksForFilter => 'No checks match the selected filter.';

  @override
  String get unitVolt => 'V';

  @override
  String get unitAmp => 'A';

  @override
  String get answerYes => 'Yes';

  @override
  String get answerNo => 'No';

  @override
  String get answerUnknown => 'Not checked';

  @override
  String get saveCaseTitle => 'Save and confirm the cause';

  @override
  String get noModel => 'no model';

  @override
  String get confirmedCause => 'Confirmed cause';

  @override
  String get notConfirmedYet => '— not confirmed yet —';

  @override
  String get other => 'Other';

  @override
  String get basisLabel => 'What confirms it';

  @override
  String get basisHint => 'e.g. port replacement, 1.8 A charge test';

  @override
  String get costLabel => 'Cost, ₽';

  @override
  String get hoursLabel => 'Hours of work';

  @override
  String get actionSave => 'Save';

  @override
  String get caseSaved => 'Case saved to the journal.';

  @override
  String get caseUpdated => 'Case updated.';

  @override
  String get actCopied => 'Act text copied.';

  @override
  String get actCopyFailed => 'Could not copy the act text.';

  @override
  String get copyUnavailable => 'Copying is unavailable on this platform.';

  @override
  String get printFailed => 'Could not open the print dialog.';

  @override
  String get printUnavailable => 'Printing is unavailable on this platform.';

  @override
  String get exportBackupTitle => 'Save a journal backup';

  @override
  String get jsonExported => 'JSON exported.';

  @override
  String get jsonSaveFailed => 'Could not save the JSON file.';

  @override
  String get fileSaveUnavailable =>
      'Saving files is unavailable on this platform.';

  @override
  String get csvExportTitle => 'Export the journal to CSV';

  @override
  String get csvExported => 'CSV exported.';

  @override
  String get csvSaveFailed => 'Could not save the CSV file.';

  @override
  String get importBackupTitle => 'Choose a journal backup';

  @override
  String get importExpectedList => 'The JSON should contain a list of cases.';

  @override
  String importedCount(int count) {
    return 'Cases imported: $count.';
  }

  @override
  String get importReadFailed => 'Could not read the JSON file.';

  @override
  String get importUnsupportedRecord =>
      'The JSON contains a record in an unsupported format.';

  @override
  String get importOpenFailed => 'Could not open the selected JSON file.';

  @override
  String get importUnavailable =>
      'Importing files is unavailable on this platform.';

  @override
  String get csvColumnDate => 'date';

  @override
  String get csvColumnModel => 'model';

  @override
  String get csvColumnPlatform => 'platform';

  @override
  String get csvColumnComplaint => 'complaint';

  @override
  String get csvColumnDescription => 'complaint note';

  @override
  String get csvColumnConfirmed => 'confirmed';

  @override
  String get csvColumnBasis => 'basis';

  @override
  String get csvColumnCost => 'cost';

  @override
  String get csvColumnHours => 'hours';

  @override
  String get csvColumnAct => 'act';

  @override
  String answeredOfTotal(int answered, int total, int minimum) {
    String _temp0 = intl.Intl.pluralLogic(
      minimum,
      locale: localeName,
      other: '$minimum marks',
      one: '$minimum mark',
    );
    return 'Filled in $answered of $total. At least $_temp0 needed for a conclusion.';
  }

  @override
  String get cannotDistinguish => 'Not distinguishable yet';

  @override
  String bestVersionHint(String name, String score) {
    return 'Best match: $name ($score pts, threshold — 4 pts). Mark a few more checks.';
  }

  @override
  String pointsShort(String value) {
    return '$value pts';
  }

  @override
  String get competitorVersion => 'Competing version';

  @override
  String calibrationLine(int count) {
    return 'Calibration: $count confirmed for this complaint';
  }

  @override
  String calibrationModel(int count) {
    return ', $count for this model';
  }

  @override
  String get alertBatterySwollen =>
      '⚠️ Swollen battery: do not leave it charging; warn the client about the risk of disassembly.';

  @override
  String get alertMoisture =>
      '💧 Moisture detected: agree on cleaning after opening and the risk of hidden defects; warn the client about data safety.';

  @override
  String nextCheckJump(String name) {
    return 'Go to the check $name';
  }

  @override
  String get deleteRecordTooltip => 'Delete record';

  @override
  String get journalStatusOpenFilter => 'Open';

  @override
  String get journalStatusConfirmedFilter => 'Confirmed';

  @override
  String statsStartLine(int percent, int observed, int current) {
    return 'Start $percent% · confirmed $observed · now $current%';
  }

  @override
  String statsMissLine(
    String date,
    String model,
    String tester,
    String confirmed,
  ) {
    return '$date $model: tester — $tester, confirmed — $confirmed';
  }

  @override
  String get faultsTitle => 'Faults';

  @override
  String faultsGroupsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count groups',
      one: '$count group',
    );
    return '$_temp0';
  }

  @override
  String faultsHypothesesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hypotheses',
      one: '$count hypothesis',
    );
    return '$_temp0';
  }

  @override
  String faultsSummary(int evaluated, int confirmed) {
    return '$evaluated evaluated · $confirmed confirmed';
  }

  @override
  String get aboutIntro =>
      'This is a primary inspection in front of the client: only what can be seen and checked without opening the device — appearance, functions, a USB tester on the client\'s charger, the service menu, the SIM in another phone. Bench power supply measurements outside the phone and part swaps are recorded when the cause is confirmed in the journal.';

  @override
  String aboutFormula(String k, String alpha, String weight) {
    return 'Practice-frequency correction: $k · ln(share × number of hypotheses); share = ($alpha · prior + confirmed) / ($alpha + all confirmed). Cases for the same model weigh $weight×. A hypothesis is produced from 4 points; at least 4 marked checks are required.';
  }

  @override
  String get aboutStorage =>
      'Measurements and the journal are stored locally on this device. Save a JSON backup regularly.';

  @override
  String scenarioSummary(int hypotheses, int questions, int rules) {
    String _temp0 = intl.Intl.pluralLogic(
      hypotheses,
      locale: localeName,
      other: '$hypotheses hypotheses',
      one: '$hypotheses hypothesis',
    );
    String _temp1 = intl.Intl.pluralLogic(
      questions,
      locale: localeName,
      other: '$hypotheses checks',
      one: '$hypotheses check',
    );
    String _temp2 = intl.Intl.pluralLogic(
      rules,
      locale: localeName,
      other: '$hypotheses rules',
      one: '$hypotheses rule',
    );
    return '$_temp0 · $_temp1 · $_temp2';
  }

  @override
  String hypothesisStart(int percent, String next) {
    return 'Prior: $percent% · What to do next: $next';
  }

  @override
  String ruleCondition(String text, String condition) {
    return '$text\nCondition: $condition';
  }

  @override
  String aboutScenarioSummary(String name, int count) {
    return '$name: $count confirmed';
  }

  @override
  String get calcTitle => 'Current and power calculator';

  @override
  String get calcVoltage => 'Voltage, V';

  @override
  String get calcCurrentA => 'Current, A';

  @override
  String get calcCurrentMa => 'Current, mA';

  @override
  String get calcPower => 'Power';

  @override
  String calcWatts(String value) {
    return '$value W';
  }

  @override
  String get calcPut => 'Put V and A into the checks';

  @override
  String get calcHint => 'Enter the current in A or mA.';

  @override
  String get calcNoFields => 'This complaint has no V or A fields.';

  @override
  String get calcEnterValue =>
      'Enter a voltage or a current in the calculator.';

  @override
  String get calcApplied => 'The values were put into the checks.';

  @override
  String get selfCheckTitle => 'Rules self-check';

  @override
  String get selfCheckRun => 'Run';

  @override
  String selfCheckLine(
    String status,
    String scenario,
    String expected,
    String actual,
  ) {
    return '$status $scenario: expected \"$expected\", got \"$actual\"';
  }

  @override
  String scenariosLoaded(int count) {
    return 'Scenarios loaded: $count';
  }

  @override
  String resultNext(String next) {
    return 'What to do next: $next';
  }

  @override
  String get exampleDescription => 'charges only if the cable is wiggled';

  @override
  String get actTitle => 'INTAKE ACT';

  @override
  String get actSectionData => '1. Details';

  @override
  String actDevice(String value) {
    return 'Device: $value.';
  }

  @override
  String actPlatform(String value) {
    return 'Platform: $value.';
  }

  @override
  String actDateLine(String date) {
    return 'Intake date: $date.';
  }

  @override
  String actComplaint(String value) {
    return 'Complaint: $value.';
  }

  @override
  String actClientWords(String text) {
    return 'In the client\'s words: \"$text\".';
  }

  @override
  String get actNotSpecifiedM => 'not specified';

  @override
  String get actNotSpecifiedF => 'not specified';

  @override
  String get actExtraLock => 'Lock details';

  @override
  String get actFindMyUnknown =>
      'Find My / Apple ID details were not clarified.';

  @override
  String get actFrfUnknown =>
      'Google account / FRP details were not clarified.';

  @override
  String get actSectionInspection => '2. Inspection in front of the client';

  @override
  String get actNoVisibleDamage =>
      'No visible signs of tampering, moisture or damage were found.';

  @override
  String get actNoDeviations =>
      'No deviations were found in the checked items.';

  @override
  String actUnchecked(String items) {
    return 'Not checked: $items.';
  }

  @override
  String get actSectionResults => '3. Diagnostic results';

  @override
  String actFindings(String items) {
    return 'Findings: $items.';
  }

  @override
  String actMeasurements(String items) {
    return 'Measurements: $items.';
  }

  @override
  String get actNegativeOne => 'One more check — no deviations.';

  @override
  String actNegativeMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count checks',
      one: '$count check',
    );
    return 'Another $_temp0 — no deviations.';
  }

  @override
  String actConfirmed(String value) {
    return 'Confirmed cause: $value.';
  }

  @override
  String actBasis(String value) {
    return 'Basis for confirmation: $value.';
  }

  @override
  String get actSectionConclusion => '4. Preliminary conclusion and risks';

  @override
  String actLikelyCause(String name, int share, String score) {
    return 'Most likely cause: $name; relative estimate about $share% ($score).';
  }

  @override
  String actAlsoConsidered(String name, String score) {
    return 'Also considered: $name ($score).';
  }

  @override
  String actNotEnoughData(int answered, int minimum) {
    return 'Not enough data for a preliminary conclusion: $answered of $minimum required checks are marked.';
  }

  @override
  String get actNoExtraRisks =>
      'No additional risks were found in the marked items.';

  @override
  String get actSectionSignatures => '5. Signatures';

  @override
  String get actSignatures =>
      'Client: ____________________    Technician: ____________________';

  @override
  String actSignatureDate(String date) {
    return 'Date: $date.';
  }

  @override
  String get actWarningBattery =>
      'A swollen battery was detected: do not leave the device charging; disassembly carries additional risk.';

  @override
  String get actWarningMoisture =>
      'Signs of moisture were found: hidden damage is possible; discuss cleaning and the risk to data safety with the client before opening.';

  @override
  String get actFindingMoisture => 'Signs of moisture were found.';

  @override
  String get actFindingDrop => 'Signs of a drop or impact were found.';

  @override
  String get actFindingPreviousRepair =>
      'There is evidence of a previous repair.';

  @override
  String get actFindingAfterUpdate =>
      'The fault appeared after an update or reset.';

  @override
  String get actFindingMoistureIndicator =>
      'The moisture indicator has triggered.';

  @override
  String get actFindingSwollen =>
      'A swollen battery or a lifted display was found.';

  @override
  String get actFindingDeformed =>
      'Deformation of the frame or housing was found.';

  @override
  String get actFindingOpened =>
      'Signs of opening or non-original parts were found.';

  @override
  String actFindingGeneric(String label) {
    return 'Marked: $label.';
  }

  @override
  String calibrationReason(int start, int current) {
    return 'practice frequency: prior $start% → with the journal $current%';
  }

  @override
  String calibrationReasonStart(int start) {
    return 'practice frequency: prior estimate $start%';
  }

  @override
  String aboutVersion(String version) {
    return 'App version: $version';
  }

  @override
  String get deviceRecoveryHint => 'How to enter Recovery';

  @override
  String get deviceChipUnavailable => 'Unavailable';

  @override
  String get deviceRowBatteryHealthCapacity => 'Battery health (max capacity)';

  @override
  String get deviceRestrictedAndroid => 'restricted on Android 10+';

  @override
  String deviceUnavailableGroup(int count) {
    return 'Unavailable ($count)';
  }

  @override
  String get deviceChipEstimated => '≈ estimate';

  @override
  String get deviceChipError => 'read error';

  @override
  String get deviceRetry => 'Retry';

  @override
  String get deviceCopy => 'Copy';

  @override
  String get deviceCopied => 'Copied';

  @override
  String get deviceGroupGeneral => 'General';

  @override
  String get deviceGroupBattery => 'Battery';

  @override
  String get deviceGroupMemory => 'Memory & network';

  @override
  String get deviceRowVoltage => 'Voltage';

  @override
  String get deviceRowCurrent => 'Current';

  @override
  String get deviceRowDesignCapacity => 'Design capacity';

  @override
  String get deviceRowWear => 'Wear';

  @override
  String get deviceRowTemperature => 'Temperature';

  @override
  String get deviceRowImei => 'IMEI';

  @override
  String get deviceRowMeid => 'MEID';

  @override
  String get deviceRowWifiMac => 'Wi-Fi MAC';

  @override
  String get deviceRowBtMac => 'Bluetooth MAC';

  @override
  String get deviceRefresh => 'Refresh';

  @override
  String get deviceExportJson => 'Export JSON';

  @override
  String get deviceReferenceValue => 'reference value';

  @override
  String get deviceRingCharge => 'current battery charge';

  @override
  String get probeLabelInstalled => 'Probe installed';

  @override
  String get probeLabelNotInstalled => 'Probe not installed';

  @override
  String get probeLabelRemoved => 'Probe removed';

  @override
  String get probeLabelMaybeLeft =>
      'Probe may remain — it will be removed on the next connection';

  @override
  String get probeRemoveButton => 'Remove probe from device';

  @override
  String get probeRemoving => 'Removing…';

  @override
  String get probeRemoveFailed => 'Failed to remove the probe';

  @override
  String probeRemoveManual(String command) {
    return 'Run manually: $command';
  }

  @override
  String get probeInstallDisabled =>
      'The device blocked probe installation — enable «Install via USB» in developer settings (Xiaomi/Honor)';

  @override
  String get probeUnauthorized =>
      'Device is not authorized for ADB — confirm debugging on the phone';

  @override
  String get probeTargetSdkRejected =>
      'The device rejected the probe install (targetSdk)';

  @override
  String get probeDeviceOffline =>
      'The device disconnected while the probe was running';

  @override
  String get probeDowngrade => 'The device rejected the probe update (version)';

  @override
  String get probeInstallFailed =>
      'Probe installation failed — see the journal for details';

  @override
  String get probeNoResult => 'The probe returned no data';

  @override
  String get probeUnavailable => 'Probe unavailable (adb not found)';

  @override
  String get probeApkMissing => 'Probe APK is missing from the build';

  @override
  String get supportTitle => 'Support the project';

  @override
  String get supportHint =>
      'If the app saved you time, you can support its development on Boosty. One click opens the donation page in your browser.';

  @override
  String get supportBoostyButton => 'Support on Boosty';

  @override
  String get supportOpenFailed =>
      'Could not open the link. Check that a browser is available and try again.';

  @override
  String get bottomBarCollapse => 'Collapse the bottom panel';

  @override
  String get bottomBarExpand => 'Expand the bottom panel';

  @override
  String get bottomBarHandleHint =>
      'Swipe the panel down to collapse it or up to expand it. Double-tap to toggle the panel.';

  @override
  String deviceHeaderConnected(int count) {
    return 'Connected devices: $count';
  }

  @override
  String get deviceNamePending => 'Identifying model…';

  @override
  String get deviceStatusLoading => 'Reading device data…';

  @override
  String get deviceStatusReady => 'Data received';

  @override
  String get deviceStatusProbeMissing => 'Probe not installed';

  @override
  String get deviceStatusDisconnected => 'Device disconnected';

  @override
  String get deviceStatusError => 'Could not read device data';

  @override
  String get deviceUpdatedJustNow => 'updated just now';

  @override
  String deviceUpdatedAgo(int count) {
    return 'updated $count s ago';
  }

  @override
  String get deviceUnknownValue => 'n/a';

  @override
  String get deviceStatusStale => 'data is stale';

  @override
  String get journalSearchHintShort => 'Search by model…';

  @override
  String get androidDoctorButton => 'Android diagnostics';

  @override
  String get androidDoctorTitle => 'Android connection diagnostics & repair';

  @override
  String get androidDoctorRunning => 'Checking connection…';

  @override
  String get androidDoctorAutoFix => 'Fix automatically';

  @override
  String get androidDoctorRepairServer => 'Restart ADB server';

  @override
  String get androidDoctorReconnect => 'Request authorization';

  @override
  String get androidDoctorRestartUsb => 'Restart USB interface';

  @override
  String get androidDoctorRestartUsbAdmin => 'Restart USB (admin)';

  @override
  String get androidDoctorDeviceManager => 'Device Manager';

  @override
  String get androidDoctorCopyReport => 'Copy report';

  @override
  String get androidDoctorCopied => 'Report copied (serials masked).';

  @override
  String get androidDoctorRefresh => 'Check again';

  @override
  String get androidDoctorActionOk =>
      'Action completed — connection state refreshed.';

  @override
  String get androidDoctorActionFailed =>
      'Automatic repair did not succeed — check the status below and follow the manual steps.';

  @override
  String get androidDoctorNeedsAdmin =>
      'Windows requires administrator rights to restart this USB device. Tap \"Restart USB (admin)\" and confirm the UAC prompt.';

  @override
  String get androidDoctorLabelAdb => 'adb.exe binary';

  @override
  String get androidDoctorLabelServer => 'Local ADB server';

  @override
  String get androidDoctorServerOk => 'running';

  @override
  String get androidDoctorServerDown => 'not responding or stopped';

  @override
  String get androidDoctorLabelUsb => 'Windows USB enumeration';

  @override
  String get androidDoctorUsbOk => 'available';

  @override
  String get androidDoctorUsbFailed => 'PnP query failed (WMI/registry)';

  @override
  String get androidDoctorLabelDevices => 'adb devices';

  @override
  String get androidDoctorProblemCodePrefix => 'Windows error code';

  @override
  String get androidFindingAdbMissingTitle => 'adb.exe was not found';

  @override
  String get androidFindingAdbMissingBody =>
      'The bundled binary was not found in bin next to the executable, nor in PATH/ANDROID_HOME. Reinstall the app or install Android platform-tools.';

  @override
  String get androidFindingServerRemoteHostBlockedTitle =>
      'ADB server startup blocked by environment';

  @override
  String get androidFindingServerRemoteHostBlockedBody =>
      'ADB_SERVER_SOCKET is set to a tcp address — adb treats the server as remote and refuses to start the local daemon (\"cannot start server on remote host\"). Repair starts the daemon with a clean environment.';

  @override
  String get androidFindingServerNotRunningTitle =>
      'ADB server on this PC is not running';

  @override
  String get androidFindingServerNotRunningBody =>
      'Clients cannot connect to 127.0.0.1:5037, so Android devices never reach the app. \"Fix automatically\" or \"Restart ADB server\" starts the bundled daemon and reconnects monitoring.';

  @override
  String get androidFindingServerVersionMismatchTitle =>
      'ADB server version conflict';

  @override
  String get androidFindingServerVersionMismatchBody =>
      'Port 5037 is owned by another adb.exe version (another tool, emulator or Android SDK). Use \"Restart ADB server\" to switch to the bundled adb and close tools that grab ADB (HiSuite, scrcpy, emulators).';

  @override
  String get androidFindingUsbEnumerationFailedTitle =>
      'Could not read the USB device list';

  @override
  String get androidFindingUsbEnumerationFailedBody =>
      'Windows returned no PnP enumeration data (WMI/registry failure or timeout). Tap \"Check again\" or open Device Manager.';

  @override
  String get androidFindingUsbDriverProblemTitle =>
      'Android / ADB USB driver problem';

  @override
  String get androidFindingUsbDriverProblemBody =>
      'The Android or ADB interface reports a driver error (code 28 = driver not installed, code 43 = device failure, code 10 = failed to start). Try restarting the USB interface, another cable/port, or in Device Manager manually pick \"Android ADB Interface\" (WinUSB).';

  @override
  String get androidFindingUnauthorizedTitle =>
      'Confirm debugging on the phone screen';

  @override
  String get androidFindingUnauthorizedBody =>
      'The phone is connected and visible to adb, but does not trust this PC\'s RSA key. Unlock the phone and tap Allow in \"Allow USB debugging?\" (tick \"Always allow from this computer\"). If no dialog appears, tap \"Request authorization\" and follow the steps below.';

  @override
  String get androidFindingOfflineTitle => 'Phone is in offline state';

  @override
  String get androidFindingOfflineBody =>
      'The adb transport stalled (often after switching USB mode, sleep or reboot). Tap \"Fix automatically\" or \"Restart ADB server\", then reconnect the cable if needed.';

  @override
  String get androidFindingDebuggingDisabledTitle =>
      'Phone is on USB, but adb does not list it';

  @override
  String get androidFindingDebuggingDisabledBody =>
      'USB debugging may be off, USB mode set to charge-only, or Windows failed to bind an ADB driver. Enable USB debugging, choose File Transfer (MTP) in the USB notification and check Device Manager.';

  @override
  String get androidFindingNoPhoneOnUsbTitle =>
      'Phone is not detected on the USB bus';

  @override
  String get androidFindingNoPhoneOnUsbBody =>
      'Make sure the cable carries data (many cables are charge-only), plug it directly into a rear USB 2.0 port without a hub, and select File Transfer / MTP in the phone\'s USB notification. Then enable USB debugging for full diagnostics.';

  @override
  String get androidFindingHealthyTitle =>
      'Android is connected and authorized';

  @override
  String get androidFindingHealthyBody =>
      'The ADB server is running and the device answers normally. No repair is needed — you can hide this panel.';

  @override
  String get androidDoctorManualTitle =>
      'Steps: enable and authorize USB debugging';

  @override
  String get androidDoctorManualSteps =>
      '1. On the phone open Settings → About phone and tap Build number 7 times (Honor/MagicOS: About phone → Build number) to enable Developer options.\n2. Open Settings → System & updates → Developer options (on some ROMs: System → Developer options).\n3. Turn on USB debugging. Standard USB debugging is enough for reading statistics.\n4. With this window open, tap \"Request authorization\" and watch the phone screen immediately: \"Allow USB debugging?\" should appear. Tick \"Always allow from this computer\" and tap OK.\n5. If no dialog appears: in Developer options tap Revoke USB debugging authorizations, toggle USB debugging off/on and unplug/replug the cable.\n6. In the phone\'s USB notification (default: Charging) choose File Transfer / MTP. On Honor/MagicOS, disable HDB/HiSuite mode if it takes over USB.\n7. Try another data-capable cable or a rear USB 2.0 port directly on the motherboard (no hub), with the phone unlocked and battery saver off.';

  @override
  String get androidDoctorDriverSteps =>
      'How to check the ADB driver in Windows manually:\n1. Open Device Manager with the button below and expand \"Other devices\" and \"Portable devices\".\n2. For a device with a warning icon or \"Unknown USB device\": right-click → Update driver → Browse my computer → Let me pick from a list → Android Device → Android ADB Interface.\n3. If \"Android ADB Interface\" is missing, install Google USB Driver (usb_driver package) or your phone vendor\'s driver, then tap \"Check again\".';

  @override
  String get monitorCpuTitle => 'CPU';

  @override
  String get monitorCoresTitle => 'Cores';

  @override
  String get monitorRamTitle => 'RAM';

  @override
  String get monitorRamBatteryTitle => 'Memory & battery';

  @override
  String get monitorWindowLabel => '60 s';

  @override
  String get monitorCollecting => 'Collecting telemetry…';

  @override
  String get monitorBatteryCharging => 'Charging';

  @override
  String get monitorBatteryDischarging => 'On battery';

  @override
  String get monitorBatteryFull => 'Full';

  @override
  String get monitorFreqUnit => 'MHz';

  @override
  String get monitorToggleButton => 'Device monitoring';

  @override
  String get androidFindingUsbAdbSilentTitle =>
      'USB ADB interface present, but adb cannot open it';

  @override
  String get androidFindingUsbAdbSilentBody =>
      'Windows shows a healthy ADB Interface driver, yet the adb server is denied access to the USB device handle. Typically VMware USB Arbitrator / Phone Link holds the interface or the USB port stalled after sleep. Tap \"Restart USB (admin)\" and confirm UAC — or physically replug the cable into another USB port. Then check USB debugging is enabled on an unlocked phone.';

  @override
  String get androidDoctorProgressDone =>
      'Repair steps finished — see result below';

  @override
  String get androidDoctorFixedSuccess =>
      'Done: phone is connected and authorized — device data is loading into the card.';

  @override
  String get doctorStepStateDone => 'done';

  @override
  String get doctorStepStateFailed => 'step failed';

  @override
  String get doctorStepStateRunning => 'running…';

  @override
  String get doctorStepDiagnose =>
      'Checking ADB and USB state to pick the repair';

  @override
  String get doctorStepKillServer => 'Stopping previous ADB server';

  @override
  String get doctorStepStartServer =>
      'Starting local ADB server with a clean environment';

  @override
  String get doctorStepWaitDevices => 'Checking device list via adb devices';

  @override
  String get doctorStepReconnectTrack =>
      'Reconnecting live device monitoring stream';

  @override
  String get doctorStepSendReconnect =>
      'Sending reconnect request to the phone (adb reconnect)';

  @override
  String get doctorStepRestartUsb =>
      'Restarting Windows USB ADB interface (pnputil)';

  @override
  String get doctorStepWaitUsb =>
      'Waiting for USB interface to reappear in Windows';

  @override
  String get doctorStepVerify => 'Verifying that the app and ADB see the phone';

  @override
  String get monitorStartButton => 'Start monitoring';

  @override
  String get monitorStopButton => 'Stop monitoring';

  @override
  String get monitorStoppedNote => 'Monitoring stopped';

  @override
  String get monitorIntervalLabel => 'Interval';

  @override
  String get monitorSecShort => 's';

  @override
  String get monitorGpuTitle => 'GPU';

  @override
  String get monitorGpuUnavailable =>
      'GPU node found, but load counters are not published (not exposed to shell on this ROM).';

  @override
  String get monitorSensorsTitle => 'Temperatures';

  @override
  String get monitorSensorColumn => 'Sensor';

  @override
  String get monitorTempColumn => 'Temperature';

  @override
  String get monitorTempsEmpty => 'Temperatures unavailable';

  @override
  String get monitorProcessesTitle => 'Top processes';

  @override
  String get monitorProcessesEmpty => 'Process list is not available yet';

  @override
  String get monitorProcessNameHeader => 'Process';

  @override
  String get monitorProcessMemHeader => 'RAM %';
}
