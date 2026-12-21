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
  /// **'{count} events'**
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
  /// **'Unknown'**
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
  /// **'Known (Mine)'**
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
