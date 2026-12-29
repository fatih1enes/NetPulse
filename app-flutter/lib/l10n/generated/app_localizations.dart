import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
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
    Locale('tr'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'NetPulse'**
  String get appTitle;

  /// No description provided for @navOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get navOverview;

  /// No description provided for @navNetworks.
  ///
  /// In en, this message translates to:
  /// **'Networks'**
  String get navNetworks;

  /// No description provided for @navDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get navDevices;

  /// No description provided for @navEvents.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get navEvents;

  /// No description provided for @navCameraAudit.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get navCameraAudit;

  /// No description provided for @navDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get navDiagnostics;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @connDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get connDisconnected;

  /// No description provided for @connStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get connStarting;

  /// No description provided for @connConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected (Event stream)'**
  String get connConnected;

  /// No description provided for @connResyncing.
  ///
  /// In en, this message translates to:
  /// **'Resyncing'**
  String get connResyncing;

  /// No description provided for @connError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get connError;

  /// No description provided for @statusBarEngine.
  ///
  /// In en, this message translates to:
  /// **'Local engine: {status}'**
  String statusBarEngine(String status);

  /// No description provided for @statusBarEventsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 event} other{{count} events}}'**
  String statusBarEventsCount(int count);

  /// No description provided for @statusBarResyncCount.
  ///
  /// In en, this message translates to:
  /// **'Resync: {count}'**
  String statusBarResyncCount(int count);

  /// No description provided for @themeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeTooltip;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @languageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageTooltip;

  /// No description provided for @langSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get langSystem;

  /// No description provided for @langTurkish.
  ///
  /// In en, this message translates to:
  /// **'Türkçe'**
  String get langTurkish;

  /// No description provided for @langEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get langEnglish;

  /// No description provided for @overviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overviewTitle;

  /// No description provided for @overviewEngineControls.
  ///
  /// In en, this message translates to:
  /// **'Engine & Scan Control'**
  String get overviewEngineControls;

  /// No description provided for @overviewStartEngine.
  ///
  /// In en, this message translates to:
  /// **'Start Engine'**
  String get overviewStartEngine;

  /// No description provided for @overviewRestartEngine.
  ///
  /// In en, this message translates to:
  /// **'Restart Engine'**
  String get overviewRestartEngine;

  /// No description provided for @overviewStopEngine.
  ///
  /// In en, this message translates to:
  /// **'Stop Engine'**
  String get overviewStopEngine;

  /// No description provided for @overviewQuickScan.
  ///
  /// In en, this message translates to:
  /// **'Start Manual Scan'**
  String get overviewQuickScan;

  /// No description provided for @overviewAdvancedScan.
  ///
  /// In en, this message translates to:
  /// **'Advanced Scan Options'**
  String get overviewAdvancedScan;

  /// No description provided for @overviewCancelScan.
  ///
  /// In en, this message translates to:
  /// **'Stop Scan'**
  String get overviewCancelScan;

  /// No description provided for @overviewEngineStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting local engine...'**
  String get overviewEngineStarting;

  /// No description provided for @overviewEngineMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'Engine binary not found'**
  String get overviewEngineMissingTitle;

  /// No description provided for @overviewHistoricalOnlyBanner.
  ///
  /// In en, this message translates to:
  /// **'Showing previously recorded network data (active network has not been scanned yet).'**
  String get overviewHistoricalOnlyBanner;

  /// No description provided for @overviewMetricActiveThisNet.
  ///
  /// In en, this message translates to:
  /// **'Active Devices (this network)'**
  String get overviewMetricActiveThisNet;

  /// No description provided for @overviewMetricActiveAllNets.
  ///
  /// In en, this message translates to:
  /// **'Active Devices (all networks)'**
  String get overviewMetricActiveAllNets;

  /// No description provided for @overviewMetricNetworks.
  ///
  /// In en, this message translates to:
  /// **'Network Profiles'**
  String get overviewMetricNetworks;

  /// No description provided for @overviewMetricEvents.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get overviewMetricEvents;

  /// No description provided for @overviewMetricCameraFindings.
  ///
  /// In en, this message translates to:
  /// **'Camera Findings'**
  String get overviewMetricCameraFindings;

  /// No description provided for @overviewMetricIdentityConfidence.
  ///
  /// In en, this message translates to:
  /// **'Identity Confidence'**
  String get overviewMetricIdentityConfidence;

  /// No description provided for @overviewLastStatus.
  ///
  /// In en, this message translates to:
  /// **'Last status: {msg}'**
  String overviewLastStatus(String msg);

  /// No description provided for @devicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Device Inventory'**
  String get devicesTitle;

  /// No description provided for @devicesSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search name, IP, MAC, hostname, or vendor'**
  String get devicesSearchHint;

  /// No description provided for @devicesShowTombstones.
  ///
  /// In en, this message translates to:
  /// **'Show merged records'**
  String get devicesShowTombstones;

  /// No description provided for @devicesFilterActiveNet.
  ///
  /// In en, this message translates to:
  /// **'Active network'**
  String get devicesFilterActiveNet;

  /// No description provided for @devicesFilterAllNets.
  ///
  /// In en, this message translates to:
  /// **'All networks'**
  String get devicesFilterAllNets;

  /// No description provided for @devicesFilterStatusPrefix.
  ///
  /// In en, this message translates to:
  /// **'Status: {value}'**
  String devicesFilterStatusPrefix(String value);

  /// No description provided for @devicesFilterTrustPrefix.
  ///
  /// In en, this message translates to:
  /// **'Trust: {value}'**
  String devicesFilterTrustPrefix(String value);

  /// No description provided for @devicesEmptyNotice.
  ///
  /// In en, this message translates to:
  /// **'0 devices found ≠ empty network.\nClient isolation, firewalls, or filters may limit visibility.'**
  String get devicesEmptyNotice;

  /// No description provided for @devicesOnActiveNet.
  ///
  /// In en, this message translates to:
  /// **'This network'**
  String get devicesOnActiveNet;

  /// No description provided for @devicesHistoricalNet.
  ///
  /// In en, this message translates to:
  /// **'Past network'**
  String get devicesHistoricalNet;

  /// No description provided for @devicesMergedBadge.
  ///
  /// In en, this message translates to:
  /// **'Merged'**
  String get devicesMergedBadge;

  /// No description provided for @devicesLaaBadge.
  ///
  /// In en, this message translates to:
  /// **'Random / LAA MAC'**
  String get devicesLaaBadge;

  /// No description provided for @devicesExportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get devicesExportCsv;

  /// No description provided for @devicesExportCsvDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Export Device List (CSV)'**
  String get devicesExportCsvDialogTitle;

  /// No description provided for @devicesExportPrivacyWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: CSV exports contain sensitive local IP and MAC addresses. Review before sharing.'**
  String get devicesExportPrivacyWarning;

  /// No description provided for @devicesCopyCsv.
  ///
  /// In en, this message translates to:
  /// **'Copy CSV'**
  String get devicesCopyCsv;

  /// No description provided for @devicesSaveCsv.
  ///
  /// In en, this message translates to:
  /// **'Save to exports/'**
  String get devicesSaveCsv;

  /// No description provided for @devicesCsvCopied.
  ///
  /// In en, this message translates to:
  /// **'CSV copied to clipboard.'**
  String get devicesCsvCopied;

  /// No description provided for @devicesCsvSaved.
  ///
  /// In en, this message translates to:
  /// **'CSV saved: {path}'**
  String devicesCsvSaved(String path);

  /// No description provided for @deviceDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Device Detail'**
  String get deviceDetailTitle;

  /// No description provided for @deviceDetailNotFound.
  ///
  /// In en, this message translates to:
  /// **'Device not found: {id}'**
  String deviceDetailNotFound(String id);

  /// No description provided for @deviceDetailBackToInventory.
  ///
  /// In en, this message translates to:
  /// **'Back to Inventory'**
  String get deviceDetailBackToInventory;

  /// No description provided for @deviceDetailQuickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick Diagnostics'**
  String get deviceDetailQuickActions;

  /// No description provided for @actionPing.
  ///
  /// In en, this message translates to:
  /// **'Ping'**
  String get actionPing;

  /// No description provided for @actionPortScan.
  ///
  /// In en, this message translates to:
  /// **'Port Scan'**
  String get actionPortScan;

  /// No description provided for @actionTraceroute.
  ///
  /// In en, this message translates to:
  /// **'Traceroute'**
  String get actionTraceroute;

  /// No description provided for @actionCameraAudit.
  ///
  /// In en, this message translates to:
  /// **'Camera Audit'**
  String get actionCameraAudit;

  /// No description provided for @actionWol.
  ///
  /// In en, this message translates to:
  /// **'Wake-on-LAN'**
  String get actionWol;

  /// No description provided for @deviceDetailEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Device Info'**
  String get deviceDetailEditTitle;

  /// No description provided for @deviceDetailCustomNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Custom name'**
  String get deviceDetailCustomNameLabel;

  /// No description provided for @deviceDetailTrustLabel.
  ///
  /// In en, this message translates to:
  /// **'Trust state:'**
  String get deviceDetailTrustLabel;

  /// No description provided for @deviceDetailMuteAlerts.
  ///
  /// In en, this message translates to:
  /// **'Mute alerts'**
  String get deviceDetailMuteAlerts;

  /// No description provided for @deviceDetailProxyArp.
  ///
  /// In en, this message translates to:
  /// **'Proxy ARP / Extender label'**
  String get deviceDetailProxyArp;

  /// No description provided for @deviceDetailSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get deviceDetailSave;

  /// No description provided for @deviceDetailSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get deviceDetailSaving;

  /// No description provided for @deviceDetailSaved.
  ///
  /// In en, this message translates to:
  /// **'Device info updated.'**
  String get deviceDetailSaved;

  /// No description provided for @deviceDetailAddresses.
  ///
  /// In en, this message translates to:
  /// **'Addresses'**
  String get deviceDetailAddresses;

  /// No description provided for @deviceDetailNoAddresses.
  ///
  /// In en, this message translates to:
  /// **'No recorded addresses.'**
  String get deviceDetailNoAddresses;

  /// No description provided for @deviceDetailMergeTitle.
  ///
  /// In en, this message translates to:
  /// **'Merge Devices'**
  String get deviceDetailMergeTitle;

  /// No description provided for @deviceDetailMergeWarning.
  ///
  /// In en, this message translates to:
  /// **'This action is irreversible.'**
  String get deviceDetailMergeWarning;

  /// No description provided for @deviceDetailMergeButton.
  ///
  /// In en, this message translates to:
  /// **'Merge into Target'**
  String get deviceDetailMergeButton;

  /// No description provided for @deviceDetailMergeNoTargets.
  ///
  /// In en, this message translates to:
  /// **'No other active devices available to merge.'**
  String get deviceDetailMergeNoTargets;

  /// No description provided for @networksTitle.
  ///
  /// In en, this message translates to:
  /// **'Network Profiles'**
  String get networksTitle;

  /// No description provided for @networksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved network profiles. Start a manual scan.'**
  String get networksEmpty;

  /// No description provided for @networksActive.
  ///
  /// In en, this message translates to:
  /// **'Active now'**
  String get networksActive;

  /// No description provided for @networksPast.
  ///
  /// In en, this message translates to:
  /// **'Saved (past network)'**
  String get networksPast;

  /// No description provided for @networksConfidenceHigh.
  ///
  /// In en, this message translates to:
  /// **'Confidence: high'**
  String get networksConfidenceHigh;

  /// No description provided for @networksConfidenceLow.
  ///
  /// In en, this message translates to:
  /// **'Confidence: low'**
  String get networksConfidenceLow;

  /// No description provided for @eventsTitle.
  ///
  /// In en, this message translates to:
  /// **'Event Center'**
  String get eventsTitle;

  /// No description provided for @eventsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No events received yet.'**
  String get eventsEmpty;

  /// No description provided for @eventsResyncing.
  ///
  /// In en, this message translates to:
  /// **'Resyncing event stream...'**
  String get eventsResyncing;

  /// No description provided for @cameraTitle.
  ///
  /// In en, this message translates to:
  /// **'Camera & Environment Audit (Layer 1 — LAN)'**
  String get cameraTitle;

  /// No description provided for @cameraRunButton.
  ///
  /// In en, this message translates to:
  /// **'Run Camera Audit'**
  String get cameraRunButton;

  /// No description provided for @cameraRunning.
  ///
  /// In en, this message translates to:
  /// **'Running...'**
  String get cameraRunning;

  /// No description provided for @cameraEmpty.
  ///
  /// In en, this message translates to:
  /// **'No Layer-1 (LAN) camera findings.\n0 devices found ≠ empty network.'**
  String get cameraEmpty;

  /// No description provided for @cameraActiveLayerSuffix.
  ///
  /// In en, this message translates to:
  /// **'{layer} (active)'**
  String cameraActiveLayerSuffix(String layer);

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Capabilities & Settings'**
  String get settingsTitle;

  /// No description provided for @settingsAppearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance & Language'**
  String get settingsAppearanceTitle;

  /// No description provided for @settingsThemeLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsThemeLabel;

  /// No description provided for @settingsLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageLabel;

  /// No description provided for @settingsGlossaryButton.
  ///
  /// In en, this message translates to:
  /// **'Network Glossary'**
  String get settingsGlossaryButton;

  /// No description provided for @settingsSafetyTitle.
  ///
  /// In en, this message translates to:
  /// **'Mandatory Safety Language'**
  String get settingsSafetyTitle;

  /// No description provided for @settingsCapabilitiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Platform Capabilities'**
  String get settingsCapabilitiesTitle;

  /// No description provided for @settingsNoCapsYet.
  ///
  /// In en, this message translates to:
  /// **'Engine capability data has not been loaded yet.'**
  String get settingsNoCapsYet;

  /// No description provided for @responsibleUseNotice.
  ///
  /// In en, this message translates to:
  /// **'Use only on networks you own or have explicit permission to scan.'**
  String get responsibleUseNotice;

  /// No description provided for @locationPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'NetPulse does not collect or store location coordinates.'**
  String get locationPrivacyNote;

  /// No description provided for @offlineCameraNotice.
  ///
  /// In en, this message translates to:
  /// **'Offline / SD-card-only cameras cannot be detected over LAN or radio scanning. No password guessing is performed.'**
  String get offlineCameraNotice;

  /// No description provided for @safetyOpenPort.
  ///
  /// In en, this message translates to:
  /// **'Open port ≠ vulnerability'**
  String get safetyOpenPort;

  /// No description provided for @safetyRtsp.
  ///
  /// In en, this message translates to:
  /// **'RTSP response ≠ confirmed camera'**
  String get safetyRtsp;

  /// No description provided for @safetyEvilTwin.
  ///
  /// In en, this message translates to:
  /// **'SSID/BSSID changed ≠ Evil Twin confirmed'**
  String get safetyEvilTwin;

  /// No description provided for @safetyBleRssi.
  ///
  /// In en, this message translates to:
  /// **'High BLE RSSI ≠ guaranteed proximity'**
  String get safetyBleRssi;

  /// No description provided for @safetyOuiMatch.
  ///
  /// In en, this message translates to:
  /// **'OUI match ≠ confirmed model'**
  String get safetyOuiMatch;

  /// No description provided for @safetyNoPing.
  ///
  /// In en, this message translates to:
  /// **'No ping reply ≠ device offline'**
  String get safetyNoPing;

  /// No description provided for @safetyZeroDevices.
  ///
  /// In en, this message translates to:
  /// **'0 devices found ≠ empty network'**
  String get safetyZeroDevices;

  /// No description provided for @statusOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get statusOnline;

  /// No description provided for @statusStale.
  ///
  /// In en, this message translates to:
  /// **'Stale'**
  String get statusStale;

  /// No description provided for @statusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get statusOffline;

  /// No description provided for @statusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get statusUnknown;

  /// No description provided for @trustUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get trustUnknown;

  /// No description provided for @trustKnown.
  ///
  /// In en, this message translates to:
  /// **'Known'**
  String get trustKnown;

  /// No description provided for @trustIgnored.
  ///
  /// In en, this message translates to:
  /// **'Ignored'**
  String get trustIgnored;

  /// No description provided for @rateGentle.
  ///
  /// In en, this message translates to:
  /// **'Gentle'**
  String get rateGentle;

  /// No description provided for @rateBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get rateBalanced;

  /// No description provided for @rateFastLan.
  ///
  /// In en, this message translates to:
  /// **'Fast LAN'**
  String get rateFastLan;

  /// No description provided for @riskLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get riskLow;

  /// No description provided for @riskMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get riskMedium;

  /// No description provided for @riskHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get riskHigh;

  /// No description provided for @catCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera / NVR'**
  String get catCamera;

  /// No description provided for @catRouter.
  ///
  /// In en, this message translates to:
  /// **'Router / Gateway'**
  String get catRouter;

  /// No description provided for @catMedia.
  ///
  /// In en, this message translates to:
  /// **'Media / TV'**
  String get catMedia;

  /// No description provided for @catIot.
  ///
  /// In en, this message translates to:
  /// **'IoT Device'**
  String get catIot;

  /// No description provided for @catComputer.
  ///
  /// In en, this message translates to:
  /// **'Computer'**
  String get catComputer;

  /// No description provided for @catPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone / Tablet'**
  String get catPhone;

  /// No description provided for @catUnknown.
  ///
  /// In en, this message translates to:
  /// **'Uncategorized'**
  String get catUnknown;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @uncalibrated.
  ///
  /// In en, this message translates to:
  /// **'Not calibrated'**
  String get uncalibrated;

  /// No description provided for @calibratedConfidenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Calibrated confidence'**
  String get calibratedConfidenceLabel;

  /// No description provided for @themeToggleToLight.
  ///
  /// In en, this message translates to:
  /// **'Switch to light theme'**
  String get themeToggleToLight;

  /// No description provided for @themeToggleToDark.
  ///
  /// In en, this message translates to:
  /// **'Switch to dark theme'**
  String get themeToggleToDark;

  /// No description provided for @devicesQuickFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get devicesQuickFilterAll;

  /// No description provided for @devicesQuickFilterOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get devicesQuickFilterOnline;

  /// No description provided for @devicesQuickFilterKnown.
  ///
  /// In en, this message translates to:
  /// **'Known'**
  String get devicesQuickFilterKnown;

  /// No description provided for @devicesQuickFilterUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get devicesQuickFilterUnknown;

  /// No description provided for @devicesQuickFilterStaleOffline.
  ///
  /// In en, this message translates to:
  /// **'Stale / Offline'**
  String get devicesQuickFilterStaleOffline;

  /// No description provided for @devicesSortLabel.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get devicesSortLabel;

  /// No description provided for @devicesSortIp.
  ///
  /// In en, this message translates to:
  /// **'IP (numeric)'**
  String get devicesSortIp;

  /// No description provided for @devicesSortLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last seen (newest)'**
  String get devicesSortLastSeen;

  /// No description provided for @devicesSortStatus.
  ///
  /// In en, this message translates to:
  /// **'Status (online first)'**
  String get devicesSortStatus;

  /// No description provided for @devicesPinKnown.
  ///
  /// In en, this message translates to:
  /// **'Known first'**
  String get devicesPinKnown;

  /// No description provided for @devicesMacRandom.
  ///
  /// In en, this message translates to:
  /// **'Random MAC'**
  String get devicesMacRandom;

  /// No description provided for @devicesMacFactory.
  ///
  /// In en, this message translates to:
  /// **'Factory MAC'**
  String get devicesMacFactory;

  /// No description provided for @devicesGatewayBadge.
  ///
  /// In en, this message translates to:
  /// **'Gateway'**
  String get devicesGatewayBadge;

  /// No description provided for @devicesMarkKnown.
  ///
  /// In en, this message translates to:
  /// **'Mark as known'**
  String get devicesMarkKnown;

  /// No description provided for @devicesUnmarkKnown.
  ///
  /// In en, this message translates to:
  /// **'Mark as unknown'**
  String get devicesUnmarkKnown;

  /// No description provided for @devicesRenameTooltip.
  ///
  /// In en, this message translates to:
  /// **'Rename device'**
  String get devicesRenameTooltip;

  /// No description provided for @devicesRenameDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename Device'**
  String get devicesRenameDialogTitle;

  /// No description provided for @devicesLastSeenNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get devicesLastSeenNow;

  /// No description provided for @devicesLastSeenMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count}m ago'**
  String devicesLastSeenMinutes(int count);

  /// No description provided for @devicesLastSeenHours.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String devicesLastSeenHours(int count);

  /// No description provided for @devicesLastSeenDays.
  ///
  /// In en, this message translates to:
  /// **'{count}d ago'**
  String devicesLastSeenDays(int count);

  /// No description provided for @devicesQuickFilterBranded.
  ///
  /// In en, this message translates to:
  /// **'Branded'**
  String get devicesQuickFilterBranded;

  /// No description provided for @devicesQuickFilterPrivateAddr.
  ///
  /// In en, this message translates to:
  /// **'Private-address'**
  String get devicesQuickFilterPrivateAddr;

  /// No description provided for @devicesPrivateAddrTitle.
  ///
  /// In en, this message translates to:
  /// **'Private-address device'**
  String get devicesPrivateAddrTitle;

  /// No description provided for @devicesPrivateAddrTooltip.
  ///
  /// In en, this message translates to:
  /// **'Modern phones and laptops hide their brand for privacy'**
  String get devicesPrivateAddrTooltip;

  /// No description provided for @devicesNetworkGearBadge.
  ///
  /// In en, this message translates to:
  /// **'Possible network gear'**
  String get devicesNetworkGearBadge;

  /// No description provided for @devicesNetworkGearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Deterministic vendor name match only — exact model/role is not guaranteed'**
  String get devicesNetworkGearTooltip;

  /// No description provided for @devicesPrivateAddrBanner.
  ///
  /// In en, this message translates to:
  /// **'Tip: If your own device does not show a brand name, search by its IP or the last 4 characters of its MAC address from Wi-Fi settings.'**
  String get devicesPrivateAddrBanner;

  /// No description provided for @devicesChipWithCount.
  ///
  /// In en, this message translates to:
  /// **'{label} ({count})'**
  String devicesChipWithCount(String label, int count);

  /// No description provided for @overviewSimpleSummary.
  ///
  /// In en, this message translates to:
  /// **'{total} devices found · {online} online · {known} known · {privateCount} private-address'**
  String overviewSimpleSummary(
    int total,
    int online,
    int known,
    int privateCount,
  );

  /// No description provided for @devicesDeleteButton.
  ///
  /// In en, this message translates to:
  /// **'Delete Device'**
  String get devicesDeleteButton;

  /// No description provided for @devicesDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Device'**
  String get devicesDeleteConfirmTitle;

  /// No description provided for @devicesDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Remove this device record and its local observations? Known devices are protected.'**
  String get devicesDeleteConfirmBody;

  /// No description provided for @devicesDeletedToast.
  ///
  /// In en, this message translates to:
  /// **'Device deleted.'**
  String get devicesDeletedToast;

  /// No description provided for @networksDeleteButton.
  ///
  /// In en, this message translates to:
  /// **'Delete Network'**
  String get networksDeleteButton;

  /// No description provided for @networksDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Network Profile'**
  String get networksDeleteConfirmTitle;

  /// No description provided for @networksDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Delete this network profile along with its devices, scan runs, events, and camera findings? This cannot be undone.'**
  String get networksDeleteConfirmBody;

  /// No description provided for @networksDeleteActiveWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: This is your currently active network profile.'**
  String get networksDeleteActiveWarning;

  /// No description provided for @networksDeletedToast.
  ///
  /// In en, this message translates to:
  /// **'Network profile deleted.'**
  String get networksDeletedToast;

  /// No description provided for @dataCleanupTitle.
  ///
  /// In en, this message translates to:
  /// **'Data & Privacy Cleanup'**
  String get dataCleanupTitle;

  /// No description provided for @dataCleanupAutoNote.
  ///
  /// In en, this message translates to:
  /// **'When NetPulse starts, it automatically deletes events, observations, scan runs and camera findings older than 30 days, and unknown, unnamed random-MAC devices not seen for 7 days.'**
  String get dataCleanupAutoNote;

  /// No description provided for @dataCleanupPurge7d.
  ///
  /// In en, this message translates to:
  /// **'Clean older than 7 days'**
  String get dataCleanupPurge7d;

  /// No description provided for @dataCleanupPurge30d.
  ///
  /// In en, this message translates to:
  /// **'Clean older than 30 days'**
  String get dataCleanupPurge30d;

  /// No description provided for @dataCleanupStaleButton.
  ///
  /// In en, this message translates to:
  /// **'Remove stale unknown devices'**
  String get dataCleanupStaleButton;

  /// No description provided for @dataCleanupStaleTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Stale / Offline Unknown Devices'**
  String get dataCleanupStaleTitle;

  /// No description provided for @dataCleanupStaleBody.
  ///
  /// In en, this message translates to:
  /// **'Only unknown, unnamed devices that are stale or offline will be deleted. Known and custom-named devices are always kept.'**
  String get dataCleanupStaleBody;

  /// No description provided for @dataCleanupResetButton.
  ///
  /// In en, this message translates to:
  /// **'Start Fresh (Reset All Data)'**
  String get dataCleanupResetButton;

  /// No description provided for @dataCleanupResetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset All Scan Data'**
  String get dataCleanupResetTitle;

  /// No description provided for @dataCleanupResetBody.
  ///
  /// In en, this message translates to:
  /// **'Erase all networks, devices, scans, events, and camera findings from local storage. This cannot be undone.'**
  String get dataCleanupResetBody;

  /// No description provided for @dataCleanupDeleteBackups.
  ///
  /// In en, this message translates to:
  /// **'Also delete local backup (.db) files'**
  String get dataCleanupDeleteBackups;

  /// No description provided for @dataCleanupDeleteExports.
  ///
  /// In en, this message translates to:
  /// **'Also delete local export (.json / .csv) files'**
  String get dataCleanupDeleteExports;

  /// No description provided for @dataCleanupConfirmReset.
  ///
  /// In en, this message translates to:
  /// **'Erase Everything'**
  String get dataCleanupConfirmReset;

  /// No description provided for @dataCleanupConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Clean Up'**
  String get dataCleanupConfirmAction;

  /// No description provided for @dataCleanupWarningsLabel.
  ///
  /// In en, this message translates to:
  /// **'Warnings'**
  String get dataCleanupWarningsLabel;

  /// No description provided for @devicesClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get devicesClearFilters;

  /// No description provided for @devicesCategoryFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get devicesCategoryFilterLabel;

  /// No description provided for @devicesCategoryAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get devicesCategoryAll;

  /// No description provided for @devicesMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get devicesMoreOptions;

  /// No description provided for @devicesFilteredEmpty.
  ///
  /// In en, this message translates to:
  /// **'No devices match the current search or filters.'**
  String get devicesFilteredEmpty;

  /// No description provided for @devicesCategoryOptionCount.
  ///
  /// In en, this message translates to:
  /// **'{label} ({count})'**
  String devicesCategoryOptionCount(String label, int count);

  /// No description provided for @identityConfidenceHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get identityConfidenceHigh;

  /// No description provided for @identityConfidenceLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get identityConfidenceLow;

  /// No description provided for @sectionGuideButton.
  ///
  /// In en, this message translates to:
  /// **'About this section'**
  String get sectionGuideButton;

  /// No description provided for @sectionGuideSuffix.
  ///
  /// In en, this message translates to:
  /// **'Guide'**
  String get sectionGuideSuffix;

  /// No description provided for @sectionGuideWhat.
  ///
  /// In en, this message translates to:
  /// **'What does this do?'**
  String get sectionGuideWhat;

  /// No description provided for @sectionGuideWhy.
  ///
  /// In en, this message translates to:
  /// **'Why run this?'**
  String get sectionGuideWhy;

  /// No description provided for @sectionGuideTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get sectionGuideTerms;

  /// No description provided for @sectionGuideLimits.
  ///
  /// In en, this message translates to:
  /// **'Limitations / Notes'**
  String get sectionGuideLimits;

  /// No description provided for @heuristicScoreSuffix.
  ///
  /// In en, this message translates to:
  /// **'heuristic score; not a probability or percentage'**
  String get heuristicScoreSuffix;

  /// No description provided for @wifiDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi SSID access denied (wifi_ssid_access: denied)'**
  String get wifiDeniedTitle;

  /// No description provided for @wifiDeniedBody.
  ///
  /// In en, this message translates to:
  /// **'Windows 11 24H2+ location permission is disabled. LAN/neighbor discovery still works, using a low-confidence profile instead of SSID identity. Settings: ms-settings:privacy-location.'**
  String get wifiDeniedBody;

  /// No description provided for @glossaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Network Glossary'**
  String get glossaryTitle;

  /// No description provided for @glossarySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search term or description...'**
  String get glossarySearchHint;

  /// No description provided for @glossaryAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get glossaryAll;

  /// No description provided for @glossaryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching terms found.'**
  String get glossaryEmpty;

  /// No description provided for @liveStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get liveStop;

  /// No description provided for @liveRunningFallback.
  ///
  /// In en, this message translates to:
  /// **'Running...'**
  String get liveRunningFallback;

  /// No description provided for @liveElapsedLabel.
  ///
  /// In en, this message translates to:
  /// **'Elapsed'**
  String get liveElapsedLabel;

  /// No description provided for @liveEstimatedLabel.
  ///
  /// In en, this message translates to:
  /// **'Est.'**
  String get liveEstimatedLabel;

  /// No description provided for @liveFoundLabel.
  ///
  /// In en, this message translates to:
  /// **'Found'**
  String get liveFoundLabel;

  /// No description provided for @stageIdle.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get stageIdle;

  /// No description provided for @stageProbing.
  ///
  /// In en, this message translates to:
  /// **'Sending probes'**
  String get stageProbing;

  /// No description provided for @stageTracing.
  ///
  /// In en, this message translates to:
  /// **'Tracing hops'**
  String get stageTracing;

  /// No description provided for @stageResolving.
  ///
  /// In en, this message translates to:
  /// **'Querying DNS resolvers'**
  String get stageResolving;

  /// No description provided for @stageDnssec.
  ///
  /// In en, this message translates to:
  /// **'Verifying DNSSEC'**
  String get stageDnssec;

  /// No description provided for @stageScanning.
  ///
  /// In en, this message translates to:
  /// **'Probing ports'**
  String get stageScanning;

  /// No description provided for @stagePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get stagePreparing;

  /// No description provided for @stageAuditing.
  ///
  /// In en, this message translates to:
  /// **'Inspecting targets'**
  String get stageAuditing;

  /// No description provided for @stageMdns.
  ///
  /// In en, this message translates to:
  /// **'Inspecting mDNS layer'**
  String get stageMdns;

  /// No description provided for @stageSsdp.
  ///
  /// In en, this message translates to:
  /// **'Inspecting SSDP layer'**
  String get stageSsdp;

  /// No description provided for @stageOnvif.
  ///
  /// In en, this message translates to:
  /// **'Inspecting ONVIF layer'**
  String get stageOnvif;

  /// No description provided for @stagePortProbe.
  ///
  /// In en, this message translates to:
  /// **'Checking camera ports'**
  String get stagePortProbe;

  /// No description provided for @stageHttpRtsp.
  ///
  /// In en, this message translates to:
  /// **'Checking HTTP/RTSP banners'**
  String get stageHttpRtsp;

  /// No description provided for @stageCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get stageCompleted;

  /// No description provided for @stageCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get stageCancelled;

  /// No description provided for @stageFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get stageFailed;

  /// No description provided for @estimatedDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Estimated duration: {value}'**
  String estimatedDurationLabel(String value);

  /// No description provided for @completedInLabel.
  ///
  /// In en, this message translates to:
  /// **'Completed ({elapsed}).'**
  String completedInLabel(String elapsed);

  /// No description provided for @stoppedByUser.
  ///
  /// In en, this message translates to:
  /// **'Stopped by user.'**
  String get stoppedByUser;

  /// No description provided for @errorPrefix.
  ///
  /// In en, this message translates to:
  /// **'Error: {msg}'**
  String errorPrefix(String msg);

  /// No description provided for @advancedSettings.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings'**
  String get advancedSettings;

  /// No description provided for @rateProfileLabel.
  ///
  /// In en, this message translates to:
  /// **'Rate profile:'**
  String get rateProfileLabel;

  /// No description provided for @cameraStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting camera audit...'**
  String get cameraStarting;

  /// No description provided for @cameraFastLanWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: Fast LAN is only for your own network and may add extra load on network gear.'**
  String get cameraFastLanWarning;

  /// No description provided for @cameraLayersLabel.
  ///
  /// In en, this message translates to:
  /// **'Discovery layers:'**
  String get cameraLayersLabel;

  /// No description provided for @cameraLayer1Desc.
  ///
  /// In en, this message translates to:
  /// **'Layer 1 (LAN) includes mDNS, SSDP, ONVIF WS-Discovery, camera ports (37777/34567), and HTTP/RTSP banner analysis. No password guessing; HTTP body is not read.'**
  String get cameraLayer1Desc;

  /// No description provided for @cameraPermissionNote.
  ///
  /// In en, this message translates to:
  /// **'Use only on authorized networks (home, office, or your hotel room).'**
  String get cameraPermissionNote;

  /// No description provided for @cameraIsolationLimit.
  ///
  /// In en, this message translates to:
  /// **'Limitation: Guest Wi-Fi, client isolation (AP isolation), or separate VLANs may hide other devices (0 devices found ≠ empty network).'**
  String get cameraIsolationLimit;

  /// No description provided for @cameraIsolationDetected.
  ///
  /// In en, this message translates to:
  /// **'Client isolation detected. Other devices on the same Wi-Fi may be hidden: 0 devices found ≠ empty network.'**
  String get cameraIsolationDetected;

  /// No description provided for @cameraMulticastLimited.
  ///
  /// In en, this message translates to:
  /// **'Multicast (mDNS/SSDP) replies may be limited; devices appear on the network but broadcast discovery may be restricted (0 findings ≠ empty network).'**
  String get cameraMulticastLimited;

  /// No description provided for @cameraLayerLan.
  ///
  /// In en, this message translates to:
  /// **'Layer: LAN'**
  String get cameraLayerLan;

  /// No description provided for @cameraFalsePositiveWarning.
  ///
  /// In en, this message translates to:
  /// **'False positive note: {note}'**
  String cameraFalsePositiveWarning(String note);

  /// No description provided for @cameraMacSource.
  ///
  /// In en, this message translates to:
  /// **'MAC source'**
  String get cameraMacSource;

  /// No description provided for @cameraMuteKey.
  ///
  /// In en, this message translates to:
  /// **'Mute key'**
  String get cameraMuteKey;

  /// No description provided for @cameraHeuristicScoreLabel.
  ///
  /// In en, this message translates to:
  /// **'Heuristic score'**
  String get cameraHeuristicScoreLabel;

  /// No description provided for @cameraEvidenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Evidence:'**
  String get cameraEvidenceLabel;

  /// No description provided for @cameraNoIndicators.
  ///
  /// In en, this message translates to:
  /// **'No camera indicators observed'**
  String get cameraNoIndicators;

  /// No description provided for @diagnosticsTitle.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get diagnosticsTitle;

  /// No description provided for @diagnosticsTabPortScan.
  ///
  /// In en, this message translates to:
  /// **'TCP Port Scan'**
  String get diagnosticsTabPortScan;

  /// No description provided for @diagnosticsTargetIp.
  ///
  /// In en, this message translates to:
  /// **'Target IP'**
  String get diagnosticsTargetIp;

  /// No description provided for @diagnosticsTargetIpHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. gateway IP address'**
  String get diagnosticsTargetIpHint;

  /// No description provided for @diagnosticsPacketCount.
  ///
  /// In en, this message translates to:
  /// **'Packet count (1-50)'**
  String get diagnosticsPacketCount;

  /// No description provided for @diagnosticsTimeoutMs.
  ///
  /// In en, this message translates to:
  /// **'Timeout (ms, 100-5000)'**
  String get diagnosticsTimeoutMs;

  /// No description provided for @diagnosticsIntervalMs.
  ///
  /// In en, this message translates to:
  /// **'Interval between packets (ms, 100-5000)'**
  String get diagnosticsIntervalMs;

  /// No description provided for @diagnosticsStartPing.
  ///
  /// In en, this message translates to:
  /// **'Start Ping'**
  String get diagnosticsStartPing;

  /// No description provided for @diagnosticsSentReceived.
  ///
  /// In en, this message translates to:
  /// **'Sent / Received'**
  String get diagnosticsSentReceived;

  /// No description provided for @diagnosticsPacketLoss.
  ///
  /// In en, this message translates to:
  /// **'Packet loss'**
  String get diagnosticsPacketLoss;

  /// No description provided for @diagnosticsNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get diagnosticsNoteLabel;

  /// No description provided for @diagnosticsMaxHops.
  ///
  /// In en, this message translates to:
  /// **'Max hops (1-30)'**
  String get diagnosticsMaxHops;

  /// No description provided for @diagnosticsHopTimeoutMs.
  ///
  /// In en, this message translates to:
  /// **'Hop timeout (ms, 100-5000)'**
  String get diagnosticsHopTimeoutMs;

  /// No description provided for @diagnosticsStartTraceroute.
  ///
  /// In en, this message translates to:
  /// **'Start Traceroute'**
  String get diagnosticsStartTraceroute;

  /// No description provided for @diagnosticsControlPlaneNote.
  ///
  /// In en, this message translates to:
  /// **'Control-plane note'**
  String get diagnosticsControlPlaneNote;

  /// No description provided for @diagnosticsHopTimedOut.
  ///
  /// In en, this message translates to:
  /// **'* (timed out)'**
  String get diagnosticsHopTimedOut;

  /// No description provided for @diagnosticsDomain.
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get diagnosticsDomain;

  /// No description provided for @diagnosticsResolvers.
  ///
  /// In en, this message translates to:
  /// **'Resolvers (comma-separated)'**
  String get diagnosticsResolvers;

  /// No description provided for @diagnosticsRecordType.
  ///
  /// In en, this message translates to:
  /// **'Record type:'**
  String get diagnosticsRecordType;

  /// No description provided for @diagnosticsRunDnssec.
  ///
  /// In en, this message translates to:
  /// **'Run separate DNSSEC test'**
  String get diagnosticsRunDnssec;

  /// No description provided for @diagnosticsBogusDomain.
  ///
  /// In en, this message translates to:
  /// **'Bogus DNSSEC negative test domain'**
  String get diagnosticsBogusDomain;

  /// No description provided for @diagnosticsStartDns.
  ///
  /// In en, this message translates to:
  /// **'Run DNS Test'**
  String get diagnosticsStartDns;

  /// No description provided for @diagnosticsConsistency.
  ///
  /// In en, this message translates to:
  /// **'Consistency'**
  String get diagnosticsConsistency;

  /// No description provided for @diagnosticsConsistent.
  ///
  /// In en, this message translates to:
  /// **'Consistent'**
  String get diagnosticsConsistent;

  /// No description provided for @diagnosticsInconsistent.
  ///
  /// In en, this message translates to:
  /// **'Inconsistent'**
  String get diagnosticsInconsistent;

  /// No description provided for @diagnosticsDnssecStatus.
  ///
  /// In en, this message translates to:
  /// **'DNSSEC status'**
  String get diagnosticsDnssecStatus;

  /// No description provided for @diagnosticsAdBogus.
  ///
  /// In en, this message translates to:
  /// **'AD bit / Negative Rcode'**
  String get diagnosticsAdBogus;

  /// No description provided for @diagnosticsDnssecNoErrorNote.
  ///
  /// In en, this message translates to:
  /// **'Note: Even though AD=true on the valid domain, the negative test returned NOERROR instead of SERVFAIL, so the result is non_validating. This may be caused by transparent UDP/53 redirection, a non-validating resolver, or local filtering.'**
  String get diagnosticsDnssecNoErrorNote;

  /// No description provided for @diagnosticsPortList.
  ///
  /// In en, this message translates to:
  /// **'Port list / range (e.g. 80,443,8000-8005)'**
  String get diagnosticsPortList;

  /// No description provided for @diagnosticsPresetsLabel.
  ///
  /// In en, this message translates to:
  /// **'Presets:'**
  String get diagnosticsPresetsLabel;

  /// No description provided for @diagnosticsPresetCommon.
  ///
  /// In en, this message translates to:
  /// **'Common'**
  String get diagnosticsPresetCommon;

  /// No description provided for @diagnosticsPresetCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get diagnosticsPresetCamera;

  /// No description provided for @diagnosticsPresetMgmt.
  ///
  /// In en, this message translates to:
  /// **'Management'**
  String get diagnosticsPresetMgmt;

  /// No description provided for @diagnosticsPortTimeoutMs.
  ///
  /// In en, this message translates to:
  /// **'Timeout (ms, 50-5000)'**
  String get diagnosticsPortTimeoutMs;

  /// No description provided for @diagnosticsExternalTarget.
  ///
  /// In en, this message translates to:
  /// **'Allow external target (explicit_external_target)'**
  String get diagnosticsExternalTarget;

  /// No description provided for @diagnosticsDefaultOff.
  ///
  /// In en, this message translates to:
  /// **'Disabled by default.'**
  String get diagnosticsDefaultOff;

  /// No description provided for @diagnosticsHighRiskPorts.
  ///
  /// In en, this message translates to:
  /// **'More than 64 ports ({count} ports) will be scanned; I accept the higher load/IDS risk.'**
  String diagnosticsHighRiskPorts(int count);

  /// No description provided for @diagnosticsStartPortScan.
  ///
  /// In en, this message translates to:
  /// **'Start Port Scan'**
  String get diagnosticsStartPortScan;

  /// No description provided for @diagnosticsTargetMac.
  ///
  /// In en, this message translates to:
  /// **'Target Unicast MAC'**
  String get diagnosticsTargetMac;

  /// No description provided for @diagnosticsFillFromDevice.
  ///
  /// In en, this message translates to:
  /// **'Fill from known device:'**
  String get diagnosticsFillFromDevice;

  /// No description provided for @diagnosticsLocalPrefix.
  ///
  /// In en, this message translates to:
  /// **'Local Interface IP/Prefix'**
  String get diagnosticsLocalPrefix;

  /// No description provided for @diagnosticsActiveSubnet.
  ///
  /// In en, this message translates to:
  /// **'Active subnet: {subnet}'**
  String diagnosticsActiveSubnet(String subnet);

  /// No description provided for @diagnosticsDetectedIface.
  ///
  /// In en, this message translates to:
  /// **'Detected interface:'**
  String get diagnosticsDetectedIface;

  /// No description provided for @diagnosticsWolNetAddrWarn.
  ///
  /// In en, this message translates to:
  /// **'Warning: Enter this computer local interface IP, not the network address (.0).'**
  String get diagnosticsWolNetAddrWarn;

  /// No description provided for @diagnosticsWolPreview.
  ///
  /// In en, this message translates to:
  /// **'Target subnet directed broadcast: {preview}:{port} (255.255.255.255 is not used)'**
  String diagnosticsWolPreview(String preview, int port);

  /// No description provided for @diagnosticsWolInvalidPrefix.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid local IP/prefix (255.255.255.255 broadcast is disallowed).'**
  String get diagnosticsWolInvalidPrefix;

  /// No description provided for @diagnosticsWolBadMac.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid unicast MAC address first.'**
  String get diagnosticsWolBadMac;

  /// No description provided for @diagnosticsSendWol.
  ///
  /// In en, this message translates to:
  /// **'Send WoL Magic Packet'**
  String get diagnosticsSendWol;

  /// No description provided for @diagnosticsSending.
  ///
  /// In en, this message translates to:
  /// **'Sending...'**
  String get diagnosticsSending;

  /// No description provided for @diagnosticsSentPacket.
  ///
  /// In en, this message translates to:
  /// **'Packet sent'**
  String get diagnosticsSentPacket;

  /// No description provided for @scanStageIdle.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get scanStageIdle;

  /// No description provided for @scanStage1.
  ///
  /// In en, this message translates to:
  /// **'Stage 1: Passive neighbor / local announcements'**
  String get scanStage1;

  /// No description provided for @scanStage2.
  ///
  /// In en, this message translates to:
  /// **'Stage 2: Own /24 block'**
  String get scanStage2;

  /// No description provided for @scanStage3.
  ///
  /// In en, this message translates to:
  /// **'Stage 3: Remaining /24 blocks'**
  String get scanStage3;

  /// No description provided for @scanStageCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get scanStageCompleted;

  /// No description provided for @scanStageCancelled.
  ///
  /// In en, this message translates to:
  /// **'Stopped (partial results saved)'**
  String get scanStageCancelled;

  /// No description provided for @scanStageFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get scanStageFailed;

  /// No description provided for @scanStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting scan...'**
  String get scanStarting;

  /// No description provided for @scanCancelledSnack.
  ///
  /// In en, this message translates to:
  /// **'Scan stopped. Devices found so far were saved.'**
  String get scanCancelledSnack;

  /// No description provided for @eventsStreamError.
  ///
  /// In en, this message translates to:
  /// **'Stream connection error: {msg}'**
  String eventsStreamError(String msg);

  /// No description provided for @eventsResyncingBanner.
  ///
  /// In en, this message translates to:
  /// **'Resyncing event stream (resync_required / 410 Gone)...'**
  String get eventsResyncingBanner;

  /// No description provided for @eventsGoToFindings.
  ///
  /// In en, this message translates to:
  /// **'View Findings'**
  String get eventsGoToFindings;

  /// No description provided for @eventsLowConfGateway.
  ///
  /// In en, this message translates to:
  /// **'Low identity confidence: New network or router changed? Not a standalone critical attack indicator.'**
  String get eventsLowConfGateway;

  /// No description provided for @eventsNetworkLabel.
  ///
  /// In en, this message translates to:
  /// **'network: {id}'**
  String eventsNetworkLabel(String id);

  /// No description provided for @eventsUnknownDevice.
  ///
  /// In en, this message translates to:
  /// **'Unknown device'**
  String get eventsUnknownDevice;

  /// No description provided for @networksApproveBaseline.
  ///
  /// In en, this message translates to:
  /// **'Approve Gateway Baseline'**
  String get networksApproveBaseline;

  /// No description provided for @networksBaselineTitle.
  ///
  /// In en, this message translates to:
  /// **'Gateway MAC Baseline Approval'**
  String get networksBaselineTitle;

  /// No description provided for @networksBaselineSubtitle.
  ///
  /// In en, this message translates to:
  /// **'New network or router changed?'**
  String get networksBaselineSubtitle;

  /// No description provided for @networksLowConfidenceWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: This profile has LOW identity confidence. Without SSID access, different routers on the same subnet may collide.'**
  String get networksLowConfidenceWarning;

  /// No description provided for @networksApprovedMacLabel.
  ///
  /// In en, this message translates to:
  /// **'Gateway MAC to approve'**
  String get networksApprovedMacLabel;

  /// No description provided for @networksApproveAction.
  ///
  /// In en, this message translates to:
  /// **'Approve Baseline'**
  String get networksApproveAction;

  /// No description provided for @networksConnectionType.
  ///
  /// In en, this message translates to:
  /// **'Connection type'**
  String get networksConnectionType;

  /// No description provided for @networksSsidHmac.
  ///
  /// In en, this message translates to:
  /// **'SSID HMAC status'**
  String get networksSsidHmac;

  /// No description provided for @networksSsidPresent.
  ///
  /// In en, this message translates to:
  /// **'Present (hash)'**
  String get networksSsidPresent;

  /// No description provided for @networksSsidNone.
  ///
  /// In en, this message translates to:
  /// **'None (null)'**
  String get networksSsidNone;

  /// No description provided for @networksWifiSsidAccess.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi SSID access'**
  String get networksWifiSsidAccess;

  /// No description provided for @networksSubnet.
  ///
  /// In en, this message translates to:
  /// **'Subnet'**
  String get networksSubnet;

  /// No description provided for @networksApprovedMac.
  ///
  /// In en, this message translates to:
  /// **'Approved Gateway MAC'**
  String get networksApprovedMac;

  /// No description provided for @networksCurrentMac.
  ///
  /// In en, this message translates to:
  /// **'Current Gateway MAC'**
  String get networksCurrentMac;

  /// No description provided for @settingsExportJson.
  ///
  /// In en, this message translates to:
  /// **'Export Data (JSON)'**
  String get settingsExportJson;

  /// No description provided for @settingsCopyClipboard.
  ///
  /// In en, this message translates to:
  /// **'Copy to Clipboard'**
  String get settingsCopyClipboard;

  /// No description provided for @settingsSaveLocal.
  ///
  /// In en, this message translates to:
  /// **'Save to Default Folder'**
  String get settingsSaveLocal;

  /// No description provided for @settingsPurgeRecords.
  ///
  /// In en, this message translates to:
  /// **'Clean Up Data'**
  String get settingsPurgeRecords;

  /// No description provided for @settingsExportWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: Exported files contain sensitive local network data.'**
  String get settingsExportWarning;

  /// No description provided for @settingsJsonCopied.
  ///
  /// In en, this message translates to:
  /// **'JSON copied to clipboard.'**
  String get settingsJsonCopied;

  /// No description provided for @settingsSavedLabel.
  ///
  /// In en, this message translates to:
  /// **'Saved: {path}'**
  String settingsSavedLabel(String path);

  /// No description provided for @settingsLastPurgeReport.
  ///
  /// In en, this message translates to:
  /// **'Last Cleanup Report'**
  String get settingsLastPurgeReport;

  /// No description provided for @settingsPurgeStep1Title.
  ///
  /// In en, this message translates to:
  /// **'Clean Expired Data (Step 1/2)'**
  String get settingsPurgeStep1Title;

  /// No description provided for @settingsPurgeStep2Title.
  ///
  /// In en, this message translates to:
  /// **'Final Confirmation (Step 2/2)'**
  String get settingsPurgeStep2Title;

  /// No description provided for @settingsPurgeContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get settingsPurgeContinue;

  /// No description provided for @settingsPurgeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Permanently Clean Up'**
  String get settingsPurgeConfirm;

  /// No description provided for @settingsPurgeIrreversible.
  ///
  /// In en, this message translates to:
  /// **'This action cannot be undone. Live event stream and device snapshot will resync after cleanup.'**
  String get settingsPurgeIrreversible;

  /// No description provided for @settingsDeletedEvents.
  ///
  /// In en, this message translates to:
  /// **'Deleted events'**
  String get settingsDeletedEvents;

  /// No description provided for @settingsDeletedObservations.
  ///
  /// In en, this message translates to:
  /// **'Deleted observations'**
  String get settingsDeletedObservations;

  /// No description provided for @settingsDeletedScans.
  ///
  /// In en, this message translates to:
  /// **'Deleted scan runs'**
  String get settingsDeletedScans;

  /// No description provided for @settingsDeletedDevices.
  ///
  /// In en, this message translates to:
  /// **'Deleted devices'**
  String get settingsDeletedDevices;

  /// No description provided for @settingsDeletedCameraFindings.
  ///
  /// In en, this message translates to:
  /// **'Deleted camera findings'**
  String get settingsDeletedCameraFindings;

  /// No description provided for @settingsDeletedNetworks.
  ///
  /// In en, this message translates to:
  /// **'Deleted networks'**
  String get settingsDeletedNetworks;

  /// No description provided for @settingsDeletedBackups.
  ///
  /// In en, this message translates to:
  /// **'Deleted backups'**
  String get settingsDeletedBackups;

  /// No description provided for @settingsDeletedExports.
  ///
  /// In en, this message translates to:
  /// **'Deleted exports'**
  String get settingsDeletedExports;

  /// No description provided for @settingsExportError.
  ///
  /// In en, this message translates to:
  /// **'Export error: {msg}'**
  String settingsExportError(String msg);

  /// No description provided for @settingsSaveError.
  ///
  /// In en, this message translates to:
  /// **'File save error: {msg}'**
  String settingsSaveError(String msg);

  /// No description provided for @settingsPurgeError.
  ///
  /// In en, this message translates to:
  /// **'Cleanup error: {msg}'**
  String settingsPurgeError(String msg);

  /// No description provided for @settingsExportPreview.
  ///
  /// In en, this message translates to:
  /// **'Export preview ({count} characters):'**
  String settingsExportPreview(int count);

  /// No description provided for @settingsDeletedRandomDevices.
  ///
  /// In en, this message translates to:
  /// **'Deleted random-MAC devices'**
  String get settingsDeletedRandomDevices;

  /// No description provided for @settingsDeletedAddresses.
  ///
  /// In en, this message translates to:
  /// **'Deleted addresses'**
  String get settingsDeletedAddresses;

  /// No description provided for @settingsRetainedBackups.
  ///
  /// In en, this message translates to:
  /// **'Retained backups'**
  String get settingsRetainedBackups;

  /// No description provided for @settingsRetentionNote.
  ///
  /// In en, this message translates to:
  /// **'Retention note'**
  String get settingsRetentionNote;

  /// No description provided for @settingsNoneValue.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get settingsNoneValue;

  /// No description provided for @settingsPurgeBody.
  ///
  /// In en, this message translates to:
  /// **'This action does not wipe the entire database; it only removes expired records:\n• Events, device observations, scan runs, and camera findings older than {days} days\n• Unreferenced unknown, unnamed random-MAC devices older than 7 days\n\nRecent records, known/ignored devices, network profiles, and active merge tombstones are kept. Backup .db files are not deleted by this button.'**
  String settingsPurgeBody(int days);

  /// No description provided for @settingsPurgePreviewBlock.
  ///
  /// In en, this message translates to:
  /// **'\n\nEstimated records to remove:\n• Events: {events}\n• Device observations: {obs}\n• Scan runs: {scans}\n• Camera findings: {camera}\n• Unknown random-MAC devices: {random}'**
  String settingsPurgePreviewBlock(
    int events,
    int obs,
    int scans,
    int camera,
    int random,
  );

  /// No description provided for @overviewEngineNotFoundFallback.
  ///
  /// In en, this message translates to:
  /// **'netpulse-engine.exe was not found.'**
  String get overviewEngineNotFoundFallback;

  /// No description provided for @overviewSearchedPaths.
  ///
  /// In en, this message translates to:
  /// **'Searched paths: {paths}'**
  String overviewSearchedPaths(String paths);

  /// No description provided for @overviewProgressLine.
  ///
  /// In en, this message translates to:
  /// **'Block: {blocksDone}/{blocksTotal} · Processed: {hostsDone}/{hostsTotal} · Found: {found} · {rate} · Time: {elapsed}'**
  String overviewProgressLine(
    int blocksDone,
    int blocksTotal,
    int hostsDone,
    int hostsTotal,
    int found,
    String rate,
    String elapsed,
  );

  /// No description provided for @networksBaselineUpdated.
  ///
  /// In en, this message translates to:
  /// **'Gateway baseline updated: {mac}'**
  String networksBaselineUpdated(String mac);

  /// No description provided for @networksBaselineError.
  ///
  /// In en, this message translates to:
  /// **'Baseline approval error: {msg}'**
  String networksBaselineError(String msg);

  /// No description provided for @diagnosticsControlPlaneNoteBody.
  ///
  /// In en, this message translates to:
  /// **'Control-plane ICMP rate limiting may delay or drop intermediate hop replies.'**
  String get diagnosticsControlPlaneNoteBody;

  /// No description provided for @scanDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced Scan Options'**
  String get scanDialogTitle;

  /// No description provided for @scanDialogDetectedSubnet.
  ///
  /// In en, this message translates to:
  /// **'Detected subnet: {subnet} (/{bits})'**
  String scanDialogDetectedSubnet(String subnet, int bits);

  /// No description provided for @scanDialogNoSubnet.
  ///
  /// In en, this message translates to:
  /// **'Active subnet has not been detected yet; the default safe profile is recommended.'**
  String get scanDialogNoSubnet;

  /// No description provided for @scanDialogModeHeading.
  ///
  /// In en, this message translates to:
  /// **'Scan Mode'**
  String get scanDialogModeHeading;

  /// No description provided for @scanDialogModePassiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Passive Discovery (passive_only)'**
  String get scanDialogModePassiveTitle;

  /// No description provided for @scanDialogModePassiveDesc.
  ///
  /// In en, this message translates to:
  /// **'Neighbor table and local announcements only; no active IP sweep.'**
  String get scanDialogModePassiveDesc;

  /// No description provided for @scanDialogModeOwn24Title.
  ///
  /// In en, this message translates to:
  /// **'My /24 Block (own_24)'**
  String get scanDialogModeOwn24Title;

  /// No description provided for @scanDialogModeOwn24Desc.
  ///
  /// In en, this message translates to:
  /// **'Scans only ~254 IPs in your current /24 block.'**
  String get scanDialogModeOwn24Desc;

  /// No description provided for @scanDialogModeSampleTitle.
  ///
  /// In en, this message translates to:
  /// **'Light Sampling (sample)'**
  String get scanDialogModeSampleTitle;

  /// No description provided for @scanDialogModeSampleDesc.
  ///
  /// In en, this message translates to:
  /// **'Passive entries + rate-limited up to 16 neighbor targets.'**
  String get scanDialogModeSampleDesc;

  /// No description provided for @scanDialogModeFullTitle.
  ///
  /// In en, this message translates to:
  /// **'Staged Full Subnet (full)'**
  String get scanDialogModeFullTitle;

  /// No description provided for @scanDialogModeFullDesc.
  ///
  /// In en, this message translates to:
  /// **'Passive → own /24 → remaining /24 blocks sequentially.'**
  String get scanDialogModeFullDesc;

  /// No description provided for @scanDialogModeCustomTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom IPv4 CIDR (custom_cidr)'**
  String get scanDialogModeCustomTitle;

  /// No description provided for @scanDialogModeCustomDesc.
  ///
  /// In en, this message translates to:
  /// **'Scans your specified IPv4 range (/16–/32) in staged /24 blocks.'**
  String get scanDialogModeCustomDesc;

  /// No description provided for @scanDialogModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{desc} (~{hosts} hosts · est. {duration})'**
  String scanDialogModeSubtitle(String desc, int hosts, String duration);

  /// No description provided for @scanDialogCustomCidrLabel.
  ///
  /// In en, this message translates to:
  /// **'Custom IPv4 CIDR range (e.g. 192.168.10.0/24)'**
  String get scanDialogCustomCidrLabel;

  /// No description provided for @scanDialogCustomCidrHelper.
  ///
  /// In en, this message translates to:
  /// **'Estimated hosts: {hosts} · {scope}'**
  String scanDialogCustomCidrHelper(int hosts, String scope);

  /// No description provided for @scanDialogScopeExternal.
  ///
  /// In en, this message translates to:
  /// **'External / off-link range'**
  String get scanDialogScopeExternal;

  /// No description provided for @scanDialogScopePrivate.
  ///
  /// In en, this message translates to:
  /// **'Private local range'**
  String get scanDialogScopePrivate;

  /// No description provided for @scanDialogAllowExternalTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow external / off-link target (explicit_external_target)'**
  String get scanDialogAllowExternalTitle;

  /// No description provided for @scanDialogAllowExternalSub.
  ///
  /// In en, this message translates to:
  /// **'Disabled by default. Enable only for ranges you are explicitly authorized to scan.'**
  String get scanDialogAllowExternalSub;

  /// No description provided for @scanDialogRateHeading.
  ///
  /// In en, this message translates to:
  /// **'Rate / Network Load Profile'**
  String get scanDialogRateHeading;

  /// No description provided for @scanDialogRateGentleDesc.
  ///
  /// In en, this message translates to:
  /// **'Gentle profile: recommended low-load setting for corporate, campus, hotel, and sensitive networks.'**
  String get scanDialogRateGentleDesc;

  /// No description provided for @scanDialogRateBalancedDesc.
  ///
  /// In en, this message translates to:
  /// **'Balanced profile: medium speed for home and small office networks.'**
  String get scanDialogRateBalancedDesc;

  /// No description provided for @scanDialogRateFastDesc.
  ///
  /// In en, this message translates to:
  /// **'Fast LAN profile: use only on your own network; requires extra confirmation.'**
  String get scanDialogRateFastDesc;

  /// No description provided for @scanDialogHighRiskTitle.
  ///
  /// In en, this message translates to:
  /// **'High Load / Large Network Warning'**
  String get scanDialogHighRiskTitle;

  /// No description provided for @scanDialogHighRiskBody.
  ///
  /// In en, this message translates to:
  /// **'This choice may trigger switch/NAC/IDS security alerts, temporarily throttle your connection, and take longer. If client isolation is enabled, only the gateway or allowed servers will reply. You can stop anytime with \"Stop Scan\".'**
  String get scanDialogHighRiskBody;

  /// No description provided for @scanDialogHighRiskAccept.
  ///
  /// In en, this message translates to:
  /// **'I accept the high load, estimated duration, and potential NAC/IDS risk.'**
  String get scanDialogHighRiskAccept;

  /// No description provided for @scanDialogLargeAuthTitle.
  ///
  /// In en, this message translates to:
  /// **'I have authorization/permission to scan this network.'**
  String get scanDialogLargeAuthTitle;

  /// No description provided for @scanDialogLargeAuthSub.
  ///
  /// In en, this message translates to:
  /// **'Explicit approval is required for subnets larger than /24.'**
  String get scanDialogLargeAuthSub;

  /// No description provided for @scanDialogStartButton.
  ///
  /// In en, this message translates to:
  /// **'Start Scan'**
  String get scanDialogStartButton;

  /// No description provided for @scanAuthDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Network Authorization Required'**
  String get scanAuthDialogTitle;

  /// No description provided for @scanAuthDialogBody.
  ///
  /// In en, this message translates to:
  /// **'The detected network ({subnet}) is larger than a standard /24 block. Confirm that you own this network or have permission to scan it.\n\nOnly your current /24 block will be probed in Gentle mode.'**
  String scanAuthDialogBody(String subnet);

  /// No description provided for @scanAuthDialogBodyGeneric.
  ///
  /// In en, this message translates to:
  /// **'This network is larger than a standard /24 block. Confirm that you own this network or have permission to scan it.'**
  String get scanAuthDialogBodyGeneric;

  /// No description provided for @scanAuthConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'I Have Permission — Start Scan'**
  String get scanAuthConfirmButton;

  /// No description provided for @scanHighRiskDialogConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'I Accept the Risk — Start Scan'**
  String get scanHighRiskDialogConfirmButton;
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
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
