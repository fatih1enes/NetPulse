import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

/// Injectable engine locator provider so tests can simulate missing/present binaries.
final engineLocatorProvider = Provider<EngineLocator>((ref) {
  return const EngineLocator();
});

/// Current resolved path outcome for `netpulse-engine.exe` (or Linux binary).
final engineLocationProvider = Provider<EngineLocationResult>((ref) {
  return ref.watch(engineLocatorProvider).resolve();
});

/// Mandatory UI safety-language statements (Spec §2.E).
const List<String> kMandatorySafetyNotices = <String>[
  'Açık port ≠ güvenlik açığı',
  'RTSP yanıtı ≠ kamera doğrulandı',
  'SSID/BSSID değişti ≠ Evil Twin doğrulandı',
  'BLE RSSI yüksek ≠ cihaz kesin yakında',
  'OUI eşleşti ≠ model tanındı',
  'Ping yanıtı yok ≠ cihaz kapalı',
  '0 cihaz bulundu ≠ ağ boş',
];

const String kLocationPrivacyNote =
    'Uygulama konum koordinatı toplamaz veya saklamaz.';

const String kResponsibleUseNotice =
    'Yalnızca sahibi olduğunuz veya tarama izniniz bulunan ağlarda kullanın.';

const String kOfflineCameraNotice =
    'Ağa bağlı olmayan (çevrimdışı / SD kartlı) kameralar ağ veya radyo taramasıyla tespit edilemez. Parola denemesi yapılmaz.';

/// Checks IEEE 802.3 bits 0 (I/G multicast) and 1 (U/L locally administered).
bool isLocallyAdministeredOrMulticastMac(String? mac) {
  if (mac == null || mac.trim().isEmpty) {
    return false;
  }
  final hex = mac.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
  if (hex.length != 12) {
    return false;
  }
  final firstByte = int.tryParse(hex.substring(0, 2), radix: 16);
  if (firstByte == null) {
    return false;
  }
  return (firstByte & 0x03) != 0;
}

/// Formats calibrated_confidence honestly: never emits '%' when uncalibrated (null).
String formatCalibratedConfidence(num? calibratedConfidence, {AppLocalizations? l10n}) {
  if (calibratedConfidence == null) {
    return l10n?.uncalibrated ?? 'Kalibre edilmedi';
  }
  return '${(calibratedConfidence * 100).toStringAsFixed(1)}%';
}

/// Formats raw heuristic_score WITHOUT a '%' sign (not a probability).
String formatHeuristicScore(num score, {AppLocalizations? l10n}) {
  final rounded = score.toStringAsFixed(score % 1 == 0 ? 0 : 1);
  final suffix =
      l10n?.heuristicScoreSuffix ?? 'sezgisel puan; olasılık veya yüzde değildir';
  return '$rounded ($suffix)';
}

/// Persistent banner shown whenever Windows 11 24H2+ denies WLAN SSID access.
class WifiDeniedBanner extends StatelessWidget {
  const WifiDeniedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.location_off_outlined, color: scheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.wifiDeniedTitle,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${l10n.wifiDeniedBody} ${l10n.locationPrivacyNote}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onErrorContainer,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean labeled key-value row used across read-only detail panels.
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 220,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
