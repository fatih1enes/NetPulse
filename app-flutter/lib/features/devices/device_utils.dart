import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:netpulse_app/features/common/enum_labels.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

/// Quick status/trust/type filter tabs designed for crowded dorm/office LANs.
enum DeviceQuickFilter {
  all,
  online,
  known,
  branded,
  privateAddress,
  unknown,
  staleOffline,
}

const List<String> _kNetworkGearVendorHints = <String>[
  'ubiquiti',
  'unifi',
  'ruijie',
  'cisco',
  'aruba',
  'mikrotik',
  'tp-link',
  'netgear',
  'zyxel',
  'huawei',
  'juniper',
  'fortinet',
  'd-link',
  'ruckus',
];

/// Deterministic vendor-name hint for common LAN infrastructure gear.
/// Never implies exact model or confirmed role (`OUI match != confirmed model`).
bool isNetworkGearVendor(String? vendor) {
  if (vendor == null || vendor.trim().isEmpty) return false;
  final lower = vendor.toLowerCase();
  for (final hint in _kNetworkGearVendorHints) {
    if (lower.contains(hint)) return true;
  }
  return false;
}

/// True when a device uses a locally administered (randomized) MAC and has
/// no custom name, hostname, or vendor identity yet.
bool isPrivateAddressDevice(Device d, bool isLaa) {
  if (!isLaa) return false;
  final hasCustom = (d.customName?.trim().isNotEmpty ?? false);
  final hasHost = (d.identity.hostname?.trim().isNotEmpty ?? false) ||
      (d.identity.mdnsName?.trim().isNotEmpty ?? false) ||
      (d.identity.ssdpFriendlyName?.trim().isNotEmpty ?? false);
  final hasVendor = (d.identity.vendor?.trim().isNotEmpty ?? false);
  return !hasCustom && !hasHost && !hasVendor;
}

/// Sort order for the device inventory list.
enum DeviceSortMode {
  ipNumeric,
  lastSeenNewest,
  statusOnlineFirst,
}

int statusSortRank(DeviceStatus status) {
  return switch (status) {
    DeviceStatus.online => 0,
    DeviceStatus.stale => 1,
    DeviceStatus.unknown => 2,
    DeviceStatus.offline => 3,
  };
}

/// Formats `lastSeenAt` into a compact relative label (`Now`, `5m ago`, `2h ago`, `3d ago`).
String formatRelativeLastSeen(
  AppLocalizations l10n,
  DateTime lastSeenAt, {
  DateTime? now,
}) {
  final ref = (now ?? DateTime.now()).toUtc();
  final diff = ref.difference(lastSeenAt.toUtc());
  if (diff.isNegative || diff.inSeconds < 60) {
    return l10n.devicesLastSeenNow;
  }
  if (diff.inMinutes < 60) {
    return l10n.devicesLastSeenMinutes(diff.inMinutes);
  }
  if (diff.inHours < 24) {
    return l10n.devicesLastSeenHours(diff.inHours);
  }
  return l10n.devicesLastSeenDays(diff.inDays);
}

/// Returns the last 2 octets (`22:33`) as a compact discriminator for same-vendor hosts.
String? shortMacDiscriminator(String? mac) {
  if (mac == null || mac.trim().isEmpty) return null;
  final hex = mac.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
  if (hex.length < 4) return null;
  final tail = hex.substring(hex.length - 4);
  return '${tail.substring(0, 2)}:${tail.substring(2, 4)}';
}

/// Matches query against customName, IP, vendor, category (raw+localized), hostnames,
/// and MAC (including separator-less tail hex like `2233` for `AA:BB:CC:11:22:33`).
bool deviceMatchesSearch(Device d, AppLocalizations l10n, String rawQuery) {
  final q = rawQuery.trim().toLowerCase();
  if (q.isEmpty) return true;
  final qHex = q.replaceAll(RegExp(r'[^0-9a-f]'), '');

  final haystack = <String?>[
    d.customName,
    d.deviceId,
    d.identity.hostname,
    d.identity.vendor,
    d.identity.mdnsName,
    d.identity.ssdpFriendlyName,
    d.identity.onvifModel,
    d.classification.category.toJson(),
    localizedDeviceCategory(l10n, d.classification.category),
    for (final a in d.addresses) a.ip,
    for (final a in d.addresses) a.mac,
  ].whereType<String>().join(' ').toLowerCase();

  if (haystack.contains(q)) return true;

  if (qHex.length >= 2) {
    for (final a in d.addresses) {
      final mac = a.mac;
      if (mac == null || mac.isEmpty) continue;
      final macHex = mac.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toLowerCase();
      if (macHex.contains(qHex)) {
        return true;
      }
    }
  }
  return false;
}

/// Parses an IPv4 dotted-quad string into a sortable 32-bit unsigned integer.
/// Returns null for IPv6 or malformed strings.
int? ipv4SortKey(String? rawIp) {
  if (rawIp == null) return null;
  final parts = rawIp.trim().split('.');
  if (parts.length != 4) return null;
  var acc = 0;
  for (final p in parts) {
    final v = int.tryParse(p);
    if (v == null || v < 0 || v > 255) return null;
    acc = (acc << 8) | v;
  }
  return acc;
}

/// Compares two IP strings numerically for IPv4 (`192.168.1.2` < `192.168.1.10`).
/// IPv4 addresses sort before IPv6/empty strings, which fall back to lexicographic order.
int compareIpNumeric(String? a, String? b) {
  final ka = ipv4SortKey(a);
  final kb = ipv4SortKey(b);
  if (ka != null && kb != null) {
    return ka.compareTo(kb);
  }
  if (ka != null) return -1;
  if (kb != null) return 1;
  return (a ?? '').compareTo(b ?? '');
}

/// Escapes a single CSV cell per RFC 4180 and neutralizes spreadsheet formula
/// injection (`=`, `+`, `-`, `@`, `\t`, `\r` prefixed with `'`).
String escapeCsvCell(String raw) {
  var value = raw;
  if (value.isNotEmpty) {
    final first = value[0];
    if (first == '=' ||
        first == '+' ||
        first == '-' ||
        first == '@' ||
        first == '\t' ||
        first == '\r') {
      value = "'$value";
    }
  }
  final needsQuoting = value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r');
  if (needsQuoting) {
    value = '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

/// Formats a list of devices as RFC 4180 CSV with CRLF line endings and formula-safe cells.
String buildDevicesCsv(List<Device> devices) {
  const header = <String>[
    'device_id',
    'display_name',
    'custom_name',
    'ip',
    'mac',
    'vendor',
    'hostname',
    'category',
    'status',
    'trust_state',
    'last_seen_at',
  ];
  final lines = <String>[header.join(',')];
  for (final d in devices) {
    final primary = d.addresses.isNotEmpty ? d.addresses.first : null;
    final custom = d.customName?.trim();
    final display = (custom != null && custom.isNotEmpty)
        ? custom
        : (d.identity.hostname ??
            d.identity.mdnsName ??
            d.identity.ssdpFriendlyName ??
            primary?.ip ??
            d.deviceId);
    final row = <String>[
      d.deviceId,
      display,
      d.customName ?? '',
      primary?.ip ?? '',
      primary?.mac ?? '',
      d.identity.vendor ?? '',
      d.identity.hostname ?? '',
      d.classification.category.toJson(),
      d.status.toJson(),
      d.trustState.toJson(),
      d.lastSeenAt.toUtc().toIso8601String(),
    ];
    lines.add(row.map(escapeCsvCell).join(','));
  }
  return '${lines.join('\r\n')}\r\n';
}

/// One-shot navigation request sent from Device Detail to Diagnostics tabs.
class PendingDiagnosticTarget {
  const PendingDiagnosticTarget({
    required this.tabIndex,
    this.targetIp,
    this.targetMac,
  });

  /// 0=Ping, 1=Traceroute, 2=DNS, 3=PortScan, 4=WoL.
  final int tabIndex;
  final String? targetIp;
  final String? targetMac;
}

class PendingDiagnosticTargetController
    extends Notifier<PendingDiagnosticTarget?> {
  @override
  PendingDiagnosticTarget? build() => null;

  void request(PendingDiagnosticTarget target) {
    state = target;
  }

  void clear() {
    state = null;
  }
}

final pendingDiagnosticTargetProvider = NotifierProvider<
    PendingDiagnosticTargetController, PendingDiagnosticTarget?>(
  PendingDiagnosticTargetController.new,
);
