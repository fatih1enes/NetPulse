// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'NetPulse';

  @override
  String get navOverview => 'Overview';

  @override
  String get navNetworks => 'Networks';

  @override
  String get navDevices => 'Devices';

  @override
  String get navEvents => 'Events';

  @override
  String get navCameraAudit => 'Camera';

  @override
  String get navDiagnostics => 'Diagnostics';

  @override
  String get navSettings => 'Settings';

  @override
  String get connDisconnected => 'Disconnected';

  @override
  String get connStarting => 'Starting';

  @override
  String get connConnected => 'Connected (Event stream)';

  @override
  String get connResyncing => 'Resyncing';

  @override
  String get connError => 'Error';

  @override
  String statusBarEngine(String status) {
    return 'Local engine: $status';
  }

  @override
  String statusBarEventsCount(int count) {
    return '$count events';
  }

  @override
  String statusBarResyncCount(int count) {
    return 'Resync: $count';
  }

  @override
  String get themeTooltip => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get languageTooltip => 'Language';

  @override
  String get langSystem => 'System';

  @override
  String get langTurkish => 'Türkçe';

  @override
  String get langEnglish => 'English';

  @override
  String get overviewTitle => 'Overview';

  @override
  String get overviewEngineControls => 'Engine & Scan Control';

  @override
  String get overviewStartEngine => 'Start Engine';

  @override
  String get overviewRestartEngine => 'Restart Engine';

  @override
  String get overviewStopEngine => 'Stop Engine';

  @override
  String get overviewQuickScan => 'Start Manual Scan';

  @override
  String get overviewAdvancedScan => 'Advanced Scan Options';

  @override
  String get overviewCancelScan => 'Stop Scan';

  @override
  String get overviewEngineStarting => 'Starting local engine...';

  @override
  String get overviewEngineMissingTitle => 'Engine binary not found';

  @override
  String get overviewHistoricalOnlyBanner =>
      'Showing previously recorded network data (active network has not been scanned yet).';

  @override
  String get overviewMetricActiveThisNet => 'Active Devices (this network)';

  @override
  String get overviewMetricActiveAllNets => 'Active Devices (all networks)';

  @override
  String get overviewMetricNetworks => 'Network Profiles';

  @override
  String get overviewMetricEvents => 'Events';

  @override
  String get overviewMetricCameraFindings => 'Camera Findings';

  @override
  String get overviewMetricIdentityConfidence => 'Identity Confidence';

  @override
  String overviewLastStatus(String msg) {
    return 'Last status: $msg';
  }

  @override
  String get devicesTitle => 'Device Inventory';

  @override
  String get devicesSearchHint => 'Search name, IP, MAC, hostname, or vendor';

  @override
  String get devicesShowTombstones => 'Show merged records';

  @override
  String get devicesFilterActiveNet => 'Active network';

  @override
  String get devicesFilterAllNets => 'All networks';

  @override
  String devicesFilterStatusPrefix(String value) {
    return 'Status: $value';
  }

  @override
  String devicesFilterTrustPrefix(String value) {
    return 'Trust: $value';
  }

  @override
  String get devicesEmptyNotice =>
      '0 devices found ≠ empty network.\nClient isolation, firewalls, or filters may limit visibility.';

  @override
  String get devicesOnActiveNet => 'This network';

  @override
  String get devicesHistoricalNet => 'Past network';

  @override
  String get devicesMergedBadge => 'Merged';

  @override
  String get devicesLaaBadge => 'Random / LAA MAC';

  @override
  String get devicesExportCsv => 'Export CSV';

  @override
  String get devicesExportCsvDialogTitle => 'Export Device List (CSV)';

  @override
  String get devicesExportPrivacyWarning =>
      'Warning: CSV exports contain sensitive local IP and MAC addresses. Review before sharing.';

  @override
  String get devicesCopyCsv => 'Copy CSV';

  @override
  String get devicesSaveCsv => 'Save to exports/';

  @override
  String get devicesCsvCopied => 'CSV copied to clipboard.';

  @override
  String devicesCsvSaved(String path) {
    return 'CSV saved: $path';
  }

  @override
  String get deviceDetailTitle => 'Device Detail';

  @override
  String deviceDetailNotFound(String id) {
    return 'Device not found: $id';
  }

  @override
  String get deviceDetailBackToInventory => 'Back to Inventory';

  @override
  String get deviceDetailQuickActions => 'Quick Diagnostics';

  @override
  String get actionPing => 'Ping';

  @override
  String get actionPortScan => 'Port Scan';

  @override
  String get actionTraceroute => 'Traceroute';

  @override
  String get actionCameraAudit => 'Camera Audit';

  @override
  String get actionWol => 'Wake-on-LAN';

  @override
  String get deviceDetailEditTitle => 'Edit Device Info';

  @override
  String get deviceDetailCustomNameLabel => 'Custom name';

  @override
  String get deviceDetailTrustLabel => 'Trust state:';

  @override
  String get deviceDetailMuteAlerts => 'Mute alerts';

  @override
  String get deviceDetailProxyArp => 'Proxy ARP / Extender label';

  @override
  String get deviceDetailSave => 'Save';

  @override
  String get deviceDetailSaving => 'Saving...';

  @override
  String get deviceDetailSaved => 'Device info updated.';

  @override
  String get deviceDetailAddresses => 'Addresses';

  @override
  String get deviceDetailNoAddresses => 'No recorded addresses.';

  @override
  String get deviceDetailMergeTitle => 'Merge Devices';

  @override
  String get deviceDetailMergeWarning => 'This action is irreversible.';

  @override
  String get deviceDetailMergeButton => 'Merge into Target';

  @override
  String get deviceDetailMergeNoTargets =>
      'No other active devices available to merge.';

  @override
  String get networksTitle => 'Network Profiles';

  @override
  String get networksEmpty => 'No saved network profiles. Start a manual scan.';

  @override
  String get networksActive => 'Active now';

  @override
  String get networksPast => 'Saved (past network)';

  @override
  String get networksConfidenceHigh => 'Confidence: high';

  @override
  String get networksConfidenceLow => 'Confidence: low';

  @override
  String get eventsTitle => 'Event Center';

  @override
  String get eventsEmpty => 'No events received yet.';

  @override
  String get eventsResyncing => 'Resyncing event stream...';

  @override
  String get cameraTitle => 'Camera & Environment Audit (Layer 1 — LAN)';

  @override
  String get cameraRunButton => 'Run Camera Audit';

  @override
  String get cameraRunning => 'Running...';

  @override
  String get cameraEmpty =>
      'No Layer-1 (LAN) camera findings.\n0 devices found ≠ empty network.';

  @override
  String cameraActiveLayerSuffix(String layer) {
    return '$layer (active)';
  }

  @override
  String get settingsTitle => 'Capabilities & Settings';

  @override
  String get settingsAppearanceTitle => 'Appearance & Language';

  @override
  String get settingsThemeLabel => 'Theme';

  @override
  String get settingsLanguageLabel => 'Language';

  @override
  String get settingsGlossaryButton => 'Network Glossary';

  @override
  String get settingsSafetyTitle => 'Mandatory Safety Language';

  @override
  String get settingsCapabilitiesTitle => 'Platform Capabilities';

  @override
  String get settingsNoCapsYet =>
      'Engine capability data has not been loaded yet.';

  @override
  String get responsibleUseNotice =>
      'Use only on networks you own or have explicit permission to scan.';

  @override
  String get locationPrivacyNote =>
      'NetPulse does not collect or store location coordinates.';

  @override
  String get offlineCameraNotice =>
      'Offline / SD-card-only cameras cannot be detected over LAN or radio scanning. No password guessing is performed.';

  @override
  String get safetyOpenPort => 'Open port ≠ vulnerability';

  @override
  String get safetyRtsp => 'RTSP response ≠ confirmed camera';

  @override
  String get safetyEvilTwin => 'SSID/BSSID changed ≠ Evil Twin confirmed';

  @override
  String get safetyBleRssi => 'High BLE RSSI ≠ guaranteed proximity';

  @override
  String get safetyOuiMatch => 'OUI match ≠ confirmed model';

  @override
  String get safetyNoPing => 'No ping reply ≠ device offline';

  @override
  String get safetyZeroDevices => '0 devices found ≠ empty network';

  @override
  String get statusOnline => 'Online';

  @override
  String get statusStale => 'Stale';

  @override
  String get statusOffline => 'Offline';

  @override
  String get statusUnknown => 'Unknown';

  @override
  String get trustUnknown => 'Unknown';

  @override
  String get trustKnown => 'Known';

  @override
  String get trustIgnored => 'Ignored';

  @override
  String get rateGentle => 'Gentle';

  @override
  String get rateBalanced => 'Balanced';

  @override
  String get rateFastLan => 'Fast LAN';

  @override
  String get riskLow => 'Low';

  @override
  String get riskMedium => 'Medium';

  @override
  String get riskHigh => 'High';

  @override
  String get catCamera => 'Camera / NVR';

  @override
  String get catRouter => 'Router / Gateway';

  @override
  String get catMedia => 'Media / TV';

  @override
  String get catIot => 'IoT Device';

  @override
  String get catComputer => 'Computer';

  @override
  String get catPhone => 'Phone / Tablet';

  @override
  String get catUnknown => 'Unknown';

  @override
  String get close => 'Close';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get uncalibrated => 'Not calibrated';

  @override
  String get calibratedConfidenceLabel => 'Calibrated confidence';

  @override
  String get themeToggleToLight => 'Switch to light theme';

  @override
  String get themeToggleToDark => 'Switch to dark theme';

  @override
  String get devicesQuickFilterAll => 'All';

  @override
  String get devicesQuickFilterOnline => 'Online';

  @override
  String get devicesQuickFilterKnown => 'Known (Mine)';

  @override
  String get devicesQuickFilterUnknown => 'Unknown';

  @override
  String get devicesQuickFilterStaleOffline => 'Stale / Offline';

  @override
  String get devicesSortLabel => 'Sort';

  @override
  String get devicesSortIp => 'IP (numeric)';

  @override
  String get devicesSortLastSeen => 'Last seen (newest)';

  @override
  String get devicesSortStatus => 'Status (online first)';

  @override
  String get devicesPinKnown => 'Known first';

  @override
  String get devicesMacRandom => 'Random MAC';

  @override
  String get devicesMacFactory => 'Factory MAC';

  @override
  String get devicesGatewayBadge => 'Gateway';

  @override
  String get devicesMarkKnown => 'Mark as known';

  @override
  String get devicesUnmarkKnown => 'Mark as unknown';

  @override
  String get devicesRenameTooltip => 'Rename device';

  @override
  String get devicesRenameDialogTitle => 'Rename Device';

  @override
  String get devicesLastSeenNow => 'Now';

  @override
  String devicesLastSeenMinutes(int count) {
    return '${count}m ago';
  }

  @override
  String devicesLastSeenHours(int count) {
    return '${count}h ago';
  }

  @override
  String devicesLastSeenDays(int count) {
    return '${count}d ago';
  }

  @override
  String get devicesQuickFilterBranded => 'Branded';

  @override
  String get devicesQuickFilterPrivateAddr => 'Private-address';

  @override
  String get devicesPrivateAddrTitle => 'Private-address device';

  @override
  String get devicesPrivateAddrTooltip =>
      'Modern phones and laptops hide their brand for privacy';

  @override
  String get devicesNetworkGearBadge => 'Possible network gear';

  @override
  String get devicesNetworkGearTooltip =>
      'Deterministic vendor name match only — exact model/role is not guaranteed';

  @override
  String get devicesPrivateAddrBanner =>
      'Tip: If your own device does not show a brand name, search by its IP or the last 4 characters of its MAC address from Wi-Fi settings.';

  @override
  String devicesChipWithCount(String label, int count) {
    return '$label ($count)';
  }

  @override
  String overviewSimpleSummary(
    int total,
    int online,
    int known,
    int privateCount,
  ) {
    return '$total devices found · $online online · $known known · $privateCount private-address';
  }

  @override
  String get devicesDeleteButton => 'Delete Device';

  @override
  String get devicesDeleteConfirmTitle => 'Delete Device';

  @override
  String get devicesDeleteConfirmBody =>
      'Remove this device record and its local observations? Known devices are protected.';

  @override
  String get devicesDeletedToast => 'Device deleted.';

  @override
  String get networksDeleteButton => 'Delete Network';

  @override
  String get networksDeleteConfirmTitle => 'Delete Network Profile';

  @override
  String get networksDeleteConfirmBody =>
      'Delete this network profile along with its devices, scan runs, events, and camera findings? This cannot be undone.';

  @override
  String get networksDeleteActiveWarning =>
      'Warning: This is your currently active network profile.';

  @override
  String get networksDeletedToast => 'Network profile deleted.';

  @override
  String get dataCleanupTitle => 'Data & Privacy Cleanup';

  @override
  String get dataCleanupPurge7d => 'Clean older than 7 days';

  @override
  String get dataCleanupPurge30d => 'Clean older than 30 days';

  @override
  String get dataCleanupStaleButton => 'Remove stale unknown devices';

  @override
  String get dataCleanupStaleTitle => 'Remove Stale / Offline Unknown Devices';

  @override
  String get dataCleanupStaleBody =>
      'Only unknown, unnamed devices that are stale or offline will be deleted. Known and custom-named devices are always kept.';

  @override
  String get dataCleanupResetButton => 'Start Fresh (Reset All Data)';

  @override
  String get dataCleanupResetTitle => 'Reset All Scan Data';

  @override
  String get dataCleanupResetBody =>
      'Erase all networks, devices, scans, events, and camera findings from local storage. This cannot be undone.';

  @override
  String get dataCleanupDeleteBackups => 'Also delete local backup (.db) files';

  @override
  String get dataCleanupDeleteExports =>
      'Also delete local export (.json / .csv) files';

  @override
  String get dataCleanupConfirmReset => 'Erase Everything';

  @override
  String get dataCleanupConfirmAction => 'Clean Up';

  @override
  String get dataCleanupWarningsLabel => 'Warnings';
}
