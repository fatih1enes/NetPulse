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
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count events',
      one: '1 event',
    );
    return '$_temp0';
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
  String get catUnknown => 'Uncategorized';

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
  String get devicesQuickFilterKnown => 'Known';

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
  String get dataCleanupAutoNote =>
      'When NetPulse starts, it automatically deletes events, observations, scan runs and camera findings older than 30 days, and unknown, unnamed random-MAC devices not seen for 7 days.';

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

  @override
  String get devicesClearFilters => 'Clear filters';

  @override
  String get devicesCategoryFilterLabel => 'Category';

  @override
  String get devicesCategoryAll => 'All';

  @override
  String get devicesMoreOptions => 'More';

  @override
  String get devicesFilteredEmpty =>
      'No devices match the current search or filters.';

  @override
  String devicesCategoryOptionCount(String label, int count) {
    return '$label ($count)';
  }

  @override
  String get identityConfidenceHigh => 'High';

  @override
  String get identityConfidenceLow => 'Low';

  @override
  String get sectionGuideButton => 'About this section';

  @override
  String get sectionGuideSuffix => 'Guide';

  @override
  String get sectionGuideWhat => 'What does this do?';

  @override
  String get sectionGuideWhy => 'Why run this?';

  @override
  String get sectionGuideTerms => 'Terms';

  @override
  String get sectionGuideLimits => 'Limitations / Notes';

  @override
  String get heuristicScoreSuffix =>
      'heuristic score; not a probability or percentage';

  @override
  String get wifiDeniedTitle =>
      'Wi-Fi SSID access denied (wifi_ssid_access: denied)';

  @override
  String get wifiDeniedBody =>
      'Windows 11 24H2+ location permission is disabled. LAN/neighbor discovery still works, using a low-confidence profile instead of SSID identity. Settings: ms-settings:privacy-location.';

  @override
  String get glossaryTitle => 'Network Glossary';

  @override
  String get glossarySearchHint => 'Search term or description...';

  @override
  String get glossaryAll => 'All';

  @override
  String get glossaryEmpty => 'No matching terms found.';

  @override
  String get liveStop => 'Stop';

  @override
  String get liveRunningFallback => 'Running...';

  @override
  String get liveElapsedLabel => 'Elapsed';

  @override
  String get liveEstimatedLabel => 'Est.';

  @override
  String get liveFoundLabel => 'Found';

  @override
  String get stageIdle => 'Ready';

  @override
  String get stageProbing => 'Sending probes';

  @override
  String get stageTracing => 'Tracing hops';

  @override
  String get stageResolving => 'Querying DNS resolvers';

  @override
  String get stageDnssec => 'Verifying DNSSEC';

  @override
  String get stageScanning => 'Probing ports';

  @override
  String get stagePreparing => 'Preparing';

  @override
  String get stageAuditing => 'Inspecting targets';

  @override
  String get stageMdns => 'Inspecting mDNS layer';

  @override
  String get stageSsdp => 'Inspecting SSDP layer';

  @override
  String get stageOnvif => 'Inspecting ONVIF layer';

  @override
  String get stagePortProbe => 'Checking camera ports';

  @override
  String get stageHttpRtsp => 'Checking HTTP/RTSP banners';

  @override
  String get stageCompleted => 'Completed';

  @override
  String get stageCancelled => 'Cancelled';

  @override
  String get stageFailed => 'Failed';

  @override
  String estimatedDurationLabel(String value) {
    return 'Estimated duration: $value';
  }

  @override
  String completedInLabel(String elapsed) {
    return 'Completed ($elapsed).';
  }

  @override
  String get stoppedByUser => 'Stopped by user.';

  @override
  String errorPrefix(String msg) {
    return 'Error: $msg';
  }

  @override
  String get advancedSettings => 'Advanced settings';

  @override
  String get rateProfileLabel => 'Rate profile:';

  @override
  String get cameraStarting => 'Starting camera audit...';

  @override
  String get cameraFastLanWarning =>
      'Warning: Fast LAN is only for your own network and may add extra load on network gear.';

  @override
  String get cameraLayersLabel => 'Discovery layers:';

  @override
  String get cameraLayer1Desc =>
      'Layer 1 (LAN) includes mDNS, SSDP, ONVIF WS-Discovery, camera ports (37777/34567), and HTTP/RTSP banner analysis. No password guessing; HTTP body is not read.';

  @override
  String get cameraPermissionNote =>
      'Use only on authorized networks (home, office, or your hotel room).';

  @override
  String get cameraIsolationLimit =>
      'Limitation: Guest Wi-Fi, client isolation (AP isolation), or separate VLANs may hide other devices (0 devices found ≠ empty network).';

  @override
  String get cameraIsolationDetected =>
      'Client isolation detected. Other devices on the same Wi-Fi may be hidden: 0 devices found ≠ empty network.';

  @override
  String get cameraMulticastLimited =>
      'Multicast (mDNS/SSDP) replies may be limited; devices appear on the network but broadcast discovery may be restricted (0 findings ≠ empty network).';

  @override
  String get cameraLayerLan => 'Layer: LAN';

  @override
  String cameraFalsePositiveWarning(String note) {
    return 'False positive note: $note';
  }

  @override
  String get cameraMacSource => 'MAC source';

  @override
  String get cameraMuteKey => 'Mute key';

  @override
  String get cameraHeuristicScoreLabel => 'Heuristic score';

  @override
  String get cameraEvidenceLabel => 'Evidence:';

  @override
  String get cameraNoIndicators => 'No camera indicators observed';

  @override
  String get diagnosticsTitle => 'Diagnostics';

  @override
  String get diagnosticsTabPortScan => 'TCP Port Scan';

  @override
  String get diagnosticsTargetIp => 'Target IP';

  @override
  String get diagnosticsTargetIpHint => 'e.g. gateway IP address';

  @override
  String get diagnosticsPacketCount => 'Packet count (1-50)';

  @override
  String get diagnosticsTimeoutMs => 'Timeout (ms, 100-5000)';

  @override
  String get diagnosticsIntervalMs => 'Interval between packets (ms, 100-5000)';

  @override
  String get diagnosticsStartPing => 'Start Ping';

  @override
  String get diagnosticsSentReceived => 'Sent / Received';

  @override
  String get diagnosticsPacketLoss => 'Packet loss';

  @override
  String get diagnosticsNoteLabel => 'Note';

  @override
  String get diagnosticsMaxHops => 'Max hops (1-30)';

  @override
  String get diagnosticsHopTimeoutMs => 'Hop timeout (ms, 100-5000)';

  @override
  String get diagnosticsStartTraceroute => 'Start Traceroute';

  @override
  String get diagnosticsControlPlaneNote => 'Control-plane note';

  @override
  String get diagnosticsHopTimedOut => '* (timed out)';

  @override
  String get diagnosticsDomain => 'Domain';

  @override
  String get diagnosticsResolvers => 'Resolvers (comma-separated)';

  @override
  String get diagnosticsRecordType => 'Record type:';

  @override
  String get diagnosticsRunDnssec => 'Run separate DNSSEC test';

  @override
  String get diagnosticsBogusDomain => 'Bogus DNSSEC negative test domain';

  @override
  String get diagnosticsStartDns => 'Run DNS Test';

  @override
  String get diagnosticsConsistency => 'Consistency';

  @override
  String get diagnosticsConsistent => 'Consistent';

  @override
  String get diagnosticsInconsistent => 'Inconsistent';

  @override
  String get diagnosticsDnssecStatus => 'DNSSEC status';

  @override
  String get diagnosticsAdBogus => 'AD bit / Negative Rcode';

  @override
  String get diagnosticsDnssecNoErrorNote =>
      'Note: Even though AD=true on the valid domain, the negative test returned NOERROR instead of SERVFAIL, so the result is non_validating. This may be caused by transparent UDP/53 redirection, a non-validating resolver, or local filtering.';

  @override
  String get diagnosticsPortList => 'Port list / range (e.g. 80,443,8000-8005)';

  @override
  String get diagnosticsPresetsLabel => 'Presets:';

  @override
  String get diagnosticsPresetCommon => 'Common';

  @override
  String get diagnosticsPresetCamera => 'Camera';

  @override
  String get diagnosticsPresetMgmt => 'Management';

  @override
  String get diagnosticsPortTimeoutMs => 'Timeout (ms, 50-5000)';

  @override
  String get diagnosticsExternalTarget =>
      'Allow external target (explicit_external_target)';

  @override
  String get diagnosticsDefaultOff => 'Disabled by default.';

  @override
  String diagnosticsHighRiskPorts(int count) {
    return 'More than 64 ports ($count ports) will be scanned; I accept the higher load/IDS risk.';
  }

  @override
  String get diagnosticsStartPortScan => 'Start Port Scan';

  @override
  String get diagnosticsTargetMac => 'Target Unicast MAC';

  @override
  String get diagnosticsFillFromDevice => 'Fill from known device:';

  @override
  String get diagnosticsLocalPrefix => 'Local Interface IP/Prefix';

  @override
  String diagnosticsActiveSubnet(String subnet) {
    return 'Active subnet: $subnet';
  }

  @override
  String get diagnosticsDetectedIface => 'Detected interface:';

  @override
  String get diagnosticsWolNetAddrWarn =>
      'Warning: Enter this computer local interface IP, not the network address (.0).';

  @override
  String diagnosticsWolPreview(String preview, int port) {
    return 'Target subnet directed broadcast: $preview:$port (255.255.255.255 is not used)';
  }

  @override
  String get diagnosticsWolInvalidPrefix =>
      'Enter a valid local IP/prefix (255.255.255.255 broadcast is disallowed).';

  @override
  String get diagnosticsWolBadMac => 'Enter a valid unicast MAC address first.';

  @override
  String get diagnosticsSendWol => 'Send WoL Magic Packet';

  @override
  String get diagnosticsSending => 'Sending...';

  @override
  String get diagnosticsSentPacket => 'Packet sent';

  @override
  String get scanStageIdle => 'Ready';

  @override
  String get scanStage1 => 'Stage 1: Passive neighbor / local announcements';

  @override
  String get scanStage2 => 'Stage 2: Own /24 block';

  @override
  String get scanStage3 => 'Stage 3: Remaining /24 blocks';

  @override
  String get scanStageCompleted => 'Completed';

  @override
  String get scanStageCancelled => 'Stopped (partial results saved)';

  @override
  String get scanStageFailed => 'Failed';

  @override
  String get scanStarting => 'Starting scan...';

  @override
  String get scanCancelledSnack =>
      'Scan stopped. Devices found so far were saved.';

  @override
  String eventsStreamError(String msg) {
    return 'Stream connection error: $msg';
  }

  @override
  String get eventsResyncingBanner =>
      'Resyncing event stream (resync_required / 410 Gone)...';

  @override
  String get eventsGoToFindings => 'View Findings';

  @override
  String get eventsLowConfGateway =>
      'Low identity confidence: New network or router changed? Not a standalone critical attack indicator.';

  @override
  String eventsNetworkLabel(String id) {
    return 'network: $id';
  }

  @override
  String get eventsUnknownDevice => 'Unknown device';

  @override
  String get networksApproveBaseline => 'Approve Gateway Baseline';

  @override
  String get networksBaselineTitle => 'Gateway MAC Baseline Approval';

  @override
  String get networksBaselineSubtitle => 'New network or router changed?';

  @override
  String get networksLowConfidenceWarning =>
      'Warning: This profile has LOW identity confidence. Without SSID access, different routers on the same subnet may collide.';

  @override
  String get networksApprovedMacLabel => 'Gateway MAC to approve';

  @override
  String get networksApproveAction => 'Approve Baseline';

  @override
  String get networksConnectionType => 'Connection type';

  @override
  String get networksSsidHmac => 'SSID HMAC status';

  @override
  String get networksSsidPresent => 'Present (hash)';

  @override
  String get networksSsidNone => 'None (null)';

  @override
  String get networksWifiSsidAccess => 'Wi-Fi SSID access';

  @override
  String get networksSubnet => 'Subnet';

  @override
  String get networksApprovedMac => 'Approved Gateway MAC';

  @override
  String get networksCurrentMac => 'Current Gateway MAC';

  @override
  String get settingsExportJson => 'Export Data (JSON)';

  @override
  String get settingsCopyClipboard => 'Copy to Clipboard';

  @override
  String get settingsSaveLocal => 'Save to Default Folder';

  @override
  String get settingsPurgeRecords => 'Clean Up Data';

  @override
  String get settingsExportWarning =>
      'Warning: Exported files contain sensitive local network data.';

  @override
  String get settingsJsonCopied => 'JSON copied to clipboard.';

  @override
  String settingsSavedLabel(String path) {
    return 'Saved: $path';
  }

  @override
  String get settingsLastPurgeReport => 'Last Cleanup Report';

  @override
  String get settingsPurgeStep1Title => 'Clean Expired Data (Step 1/2)';

  @override
  String get settingsPurgeStep2Title => 'Final Confirmation (Step 2/2)';

  @override
  String get settingsPurgeContinue => 'Continue';

  @override
  String get settingsPurgeConfirm => 'Permanently Clean Up';

  @override
  String get settingsPurgeIrreversible =>
      'This action cannot be undone. Live event stream and device snapshot will resync after cleanup.';

  @override
  String get settingsDeletedEvents => 'Deleted events';

  @override
  String get settingsDeletedObservations => 'Deleted observations';

  @override
  String get settingsDeletedScans => 'Deleted scan runs';

  @override
  String get settingsDeletedDevices => 'Deleted devices';

  @override
  String get settingsDeletedCameraFindings => 'Deleted camera findings';

  @override
  String get settingsDeletedNetworks => 'Deleted networks';

  @override
  String get settingsDeletedBackups => 'Deleted backups';

  @override
  String get settingsDeletedExports => 'Deleted exports';

  @override
  String settingsExportError(String msg) {
    return 'Export error: $msg';
  }

  @override
  String settingsSaveError(String msg) {
    return 'File save error: $msg';
  }

  @override
  String settingsPurgeError(String msg) {
    return 'Cleanup error: $msg';
  }

  @override
  String settingsExportPreview(int count) {
    return 'Export preview ($count characters):';
  }

  @override
  String get settingsDeletedRandomDevices => 'Deleted random-MAC devices';

  @override
  String get settingsDeletedAddresses => 'Deleted addresses';

  @override
  String get settingsRetainedBackups => 'Retained backups';

  @override
  String get settingsRetentionNote => 'Retention note';

  @override
  String get settingsNoneValue => 'None';

  @override
  String settingsPurgeBody(int days) {
    return 'This action does not wipe the entire database; it only removes expired records:\n• Events, device observations, scan runs, and camera findings older than $days days\n• Unreferenced unknown, unnamed random-MAC devices older than 7 days\n\nRecent records, known/ignored devices, network profiles, and active merge tombstones are kept. Backup .db files are not deleted by this button.';
  }

  @override
  String settingsPurgePreviewBlock(
    int events,
    int obs,
    int scans,
    int camera,
    int random,
  ) {
    return '\n\nEstimated records to remove:\n• Events: $events\n• Device observations: $obs\n• Scan runs: $scans\n• Camera findings: $camera\n• Unknown random-MAC devices: $random';
  }

  @override
  String get overviewEngineNotFoundFallback =>
      'netpulse-engine.exe was not found.';

  @override
  String overviewSearchedPaths(String paths) {
    return 'Searched paths: $paths';
  }

  @override
  String overviewProgressLine(
    int blocksDone,
    int blocksTotal,
    int hostsDone,
    int hostsTotal,
    int found,
    String rate,
    String elapsed,
  ) {
    return 'Block: $blocksDone/$blocksTotal · Processed: $hostsDone/$hostsTotal · Found: $found · $rate · Time: $elapsed';
  }

  @override
  String networksBaselineUpdated(String mac) {
    return 'Gateway baseline updated: $mac';
  }

  @override
  String networksBaselineError(String msg) {
    return 'Baseline approval error: $msg';
  }

  @override
  String get diagnosticsControlPlaneNoteBody =>
      'Control-plane ICMP rate limiting may delay or drop intermediate hop replies.';

  @override
  String get scanDialogTitle => 'Advanced Scan Options';

  @override
  String scanDialogDetectedSubnet(String subnet, int bits) {
    return 'Detected subnet: $subnet (/$bits)';
  }

  @override
  String get scanDialogNoSubnet =>
      'Active subnet has not been detected yet; the default safe profile is recommended.';

  @override
  String get scanDialogModeHeading => 'Scan Mode';

  @override
  String get scanDialogModePassiveTitle => 'Passive Discovery (passive_only)';

  @override
  String get scanDialogModePassiveDesc =>
      'Neighbor table and local announcements only; no active IP sweep.';

  @override
  String get scanDialogModeOwn24Title => 'My /24 Block (own_24)';

  @override
  String get scanDialogModeOwn24Desc =>
      'Scans only ~254 IPs in your current /24 block.';

  @override
  String get scanDialogModeSampleTitle => 'Light Sampling (sample)';

  @override
  String get scanDialogModeSampleDesc =>
      'Passive entries + rate-limited up to 16 neighbor targets.';

  @override
  String get scanDialogModeFullTitle => 'Staged Full Subnet (full)';

  @override
  String get scanDialogModeFullDesc =>
      'Passive → own /24 → remaining /24 blocks sequentially.';

  @override
  String get scanDialogModeCustomTitle => 'Custom IPv4 CIDR (custom_cidr)';

  @override
  String get scanDialogModeCustomDesc =>
      'Scans your specified IPv4 range (/16–/32) in staged /24 blocks.';

  @override
  String scanDialogModeSubtitle(String desc, int hosts, String duration) {
    return '$desc (~$hosts hosts · est. $duration)';
  }

  @override
  String get scanDialogCustomCidrLabel =>
      'Custom IPv4 CIDR range (e.g. 192.168.10.0/24)';

  @override
  String scanDialogCustomCidrHelper(int hosts, String scope) {
    return 'Estimated hosts: $hosts · $scope';
  }

  @override
  String get scanDialogScopeExternal => 'External / off-link range';

  @override
  String get scanDialogScopePrivate => 'Private local range';

  @override
  String get scanDialogAllowExternalTitle =>
      'Allow external / off-link target (explicit_external_target)';

  @override
  String get scanDialogAllowExternalSub =>
      'Disabled by default. Enable only for ranges you are explicitly authorized to scan.';

  @override
  String get scanDialogRateHeading => 'Rate / Network Load Profile';

  @override
  String get scanDialogRateGentleDesc =>
      'Gentle profile: recommended low-load setting for corporate, campus, hotel, and sensitive networks.';

  @override
  String get scanDialogRateBalancedDesc =>
      'Balanced profile: medium speed for home and small office networks.';

  @override
  String get scanDialogRateFastDesc =>
      'Fast LAN profile: use only on your own network; requires extra confirmation.';

  @override
  String get scanDialogHighRiskTitle => 'High Load / Large Network Warning';

  @override
  String get scanDialogHighRiskBody =>
      'This choice may trigger switch/NAC/IDS security alerts, temporarily throttle your connection, and take longer. If client isolation is enabled, only the gateway or allowed servers will reply. You can stop anytime with \"Stop Scan\".';

  @override
  String get scanDialogHighRiskAccept =>
      'I accept the high load, estimated duration, and potential NAC/IDS risk.';

  @override
  String get scanDialogLargeAuthTitle =>
      'I have authorization/permission to scan this network.';

  @override
  String get scanDialogLargeAuthSub =>
      'Explicit approval is required for subnets larger than /24.';

  @override
  String get scanDialogStartButton => 'Start Scan';

  @override
  String get scanAuthDialogTitle => 'Network Authorization Required';

  @override
  String scanAuthDialogBody(String subnet) {
    return 'The detected network ($subnet) is larger than a standard /24 block. Confirm that you own this network or have permission to scan it.\n\nOnly your current /24 block will be probed in Gentle mode.';
  }

  @override
  String get scanAuthDialogBodyGeneric =>
      'This network is larger than a standard /24 block. Confirm that you own this network or have permission to scan it.';

  @override
  String get scanAuthConfirmButton => 'I Have Permission — Start Scan';

  @override
  String get scanHighRiskDialogConfirmButton =>
      'I Accept the Risk — Start Scan';
}
