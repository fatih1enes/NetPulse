import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';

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
