import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding_risk_level.dart';
import 'package:netpulse_app/generated/default_client/models/device_classification_category.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

/// Safe lookup that works inside widget trees with `AppLocalizations` enabled.
String localizedDeviceStatus(AppLocalizations l10n, DeviceStatus status) {
  return switch (status) {
    DeviceStatus.online => l10n.statusOnline,
    DeviceStatus.stale => l10n.statusStale,
    DeviceStatus.offline => l10n.statusOffline,
    DeviceStatus.unknown => l10n.statusUnknown,
  };
}

String localizedTrustState(AppLocalizations l10n, TrustState trust) {
  return switch (trust) {
    TrustState.unknown => l10n.trustUnknown,
    TrustState.known => l10n.trustKnown,
    TrustState.ignored => l10n.trustIgnored,
  };
}

String localizedRateProfile(AppLocalizations l10n, ScanRateProfile rate) {
  return switch (rate) {
    ScanRateProfile.gentle => l10n.rateGentle,
    ScanRateProfile.balanced => l10n.rateBalanced,
    ScanRateProfile.fastLan => l10n.rateFastLan,
  };
}

String localizedRiskLevel(AppLocalizations l10n, CameraAuditFindingRiskLevel risk) {
  return switch (risk) {
    CameraAuditFindingRiskLevel.low => l10n.riskLow,
    CameraAuditFindingRiskLevel.medium => l10n.riskMedium,
    CameraAuditFindingRiskLevel.high => l10n.riskHigh,
  };
}

String localizedDeviceCategory(
  AppLocalizations l10n,
  DeviceClassificationCategory category,
) {
  return switch (category) {
    DeviceClassificationCategory.networkCamera => l10n.catCamera,
    DeviceClassificationCategory.routerGateway => l10n.catRouter,
    DeviceClassificationCategory.mediaDevice => l10n.catMedia,
    DeviceClassificationCategory.genericIotSoc => l10n.catIot,
    DeviceClassificationCategory.computer => l10n.catComputer,
    DeviceClassificationCategory.phone => l10n.catPhone,
    DeviceClassificationCategory.unknown => l10n.catUnknown,
  };
}

/// Returns a consistent Material icon for any device category (safe fallback for unknown).
IconData iconForDeviceCategory(DeviceClassificationCategory category) {
  return switch (category) {
    DeviceClassificationCategory.networkCamera => Icons.videocam_outlined,
    DeviceClassificationCategory.routerGateway => Icons.router_outlined,
    DeviceClassificationCategory.mediaDevice => Icons.tv_outlined,
    DeviceClassificationCategory.genericIotSoc => Icons.memory_outlined,
    DeviceClassificationCategory.computer => Icons.computer_outlined,
    DeviceClassificationCategory.phone => Icons.smartphone_outlined,
    DeviceClassificationCategory.unknown => Icons.devices_other_outlined,
  };
}

List<String> localizedMandatorySafetyNotices(AppLocalizations l10n) => <String>[
      l10n.safetyOpenPort,
      l10n.safetyRtsp,
      l10n.safetyEvilTwin,
      l10n.safetyBleRssi,
      l10n.safetyOuiMatch,
      l10n.safetyNoPing,
      l10n.safetyZeroDevices,
    ];
