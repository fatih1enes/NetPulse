import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/features/devices/device_utils.dart';
import 'package:netpulse_app/generated/default_client/models/activity_progress.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/dns_record_type.dart';
import 'package:netpulse_app/generated/default_client/models/dns_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/dnssec_result_status.dart';
import 'package:netpulse_app/generated/default_client/models/ping_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/traceroute_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/wol_tool_report.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/live_activity_card.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

/// Preset port sets for quick, transparent selection in TCP Port Scan.
const Map<String, String> kPortScanPresets = <String, String>{
  'Yaygın': '22,53,80,443,445,8080',
  'Kamera': '80,554,8000,8080,8554,8899,34567,37777',
  'Yönetim': '22,23,80,443,3389,5900,8443',
};

int? _parseIpv4Int(String ip) {
  final octets = ip.trim().split('.');
  if (octets.length != 4) return null;
  final nums = octets.map(int.tryParse).toList();
  if (nums.any((n) => n == null || n < 0 || n > 255)) return null;
  return (nums[0]! << 24) | (nums[1]! << 16) | (nums[2]! << 8) | nums[3]!;
}

/// Computes IPv4 subnet directed broadcast preview cleanly (rejects 255.255.255.255).
String? previewDirectedBroadcast(String prefixText) {
  final parts = prefixText.trim().split('/');
  if (parts.length != 2) return null;
  final bits = int.tryParse(parts[1]);
  if (bits == null || bits <= 0 || bits >= 31) return null;
  final ip = _parseIpv4Int(parts[0]);
  if (ip == null) return null;
  final mask = (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
  final bcast = (ip & mask) | ((~mask) & 0xFFFFFFFF);
  final out =
      '${(bcast >> 24) & 0xFF}.${(bcast >> 16) & 0xFF}.${(bcast >> 8) & 0xFF}.${bcast & 0xFF}';
  if (out == '255.255.255.255') return null;
  return out;
}

/// Returns true when the IP part of `ip/bits` is the subnet's network address.
bool isNetworkAddressPrefix(String prefixText) {
  final parts = prefixText.trim().split('/');
  if (parts.length != 2) return false;
  final bits = int.tryParse(parts[1]);
  if (bits == null || bits <= 0 || bits >= 31) return false;
  final ip = _parseIpv4Int(parts[0]);
  if (ip == null) return false;
  final mask = (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
  return (ip & mask) == ip;
}

/// Returns a real hint string derived from an active IPv4 subnet (never fake host IP).
String wolPrefixHint(String? activeSubnet, {bool english = false}) {
  final ex = english ? 'e.g.' : 'ör.';
  final ipPh = english ? '<local-ip>' : '<yerel-ip>';
  final octPh = english ? '<local-last-octet>' : '<yerel-son-oktet>';
  if (activeSubnet == null || activeSubnet.trim().isEmpty) {
    return '$ex $ipPh/24';
  }
  final parts = activeSubnet.trim().split('/');
  if (parts.length != 2) return '$ex $ipPh/24';
  final octets = parts[0].split('.');
  if (octets.length == 4) {
    return '$ex ${octets[0]}.${octets[1]}.${octets[2]}.$octPh/${parts[1]}';
  }
  return '$ex $ipPh/${parts[1]}';
}

/// Parses comma-separated ports and inclusive ranges (e.g. `80,443,8000-8005`).
List<int> parsePortExpression(String raw) {
  final out = <int>{};
  for (final token in raw.split(',')) {
    final t = token.trim();
    if (t.isEmpty) continue;
    if (t.contains('-')) {
      final bounds = t.split('-');
      if (bounds.length == 2) {
        final a = int.tryParse(bounds[0].trim());
        final b = int.tryParse(bounds[1].trim());
        if (a != null && b != null && a >= 1 && b <= 65535 && a <= b && (b - a) <= 1024) {
          for (var p = a; p <= b; p++) {
            out.add(p);
          }
        }
      }
      continue;
    }
    final p = int.tryParse(t);
    if (p != null && p >= 1 && p <= 65535) {
      out.add(p);
    }
  }
  final sorted = out.toList()..sort();
  return sorted;
}

/// Finds a real local IPv4 address belonging to [subnet] (e.g. `192.168.10.0/24`).
Future<String?> resolveLocalPrefixForSubnet(String? subnet) async {
  if (subnet == null || subnet.trim().isEmpty) return null;
  final parts = subnet.trim().split('/');
  if (parts.length != 2) return null;
  final bits = int.tryParse(parts[1]);
  final netIp = _parseIpv4Int(parts[0]);
  if (bits == null || bits <= 0 || bits >= 31 || netIp == null) return null;
  final mask = (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
  final netMasked = netIp & mask;
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        final hostIp = _parseIpv4Int(addr.address);
        if (hostIp != null && (hostIp & mask) == netMasked) {
          return '${addr.address}/$bits';
        }
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

/// Lists real active non-loopback IPv4 adapter prefixes for WoL selector.
Future<List<String>> listLocalIpv4Prefixes() async {
  final out = <String>[];
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) {
          out.add('${addr.address}/24');
        }
      }
    }
  } catch (_) {
    return out;
  }
  return out;
}

/// Provider so tests can override local adapter prefix discovery cleanly.
final localWolPrefixResolverProvider =
    Provider<Future<String?> Function(String? subnet)>((ref) {
  return resolveLocalPrefixForSubnet;
});

/// Prefers the live active network; falls back to the first stored profile.
NetworkProfile? _primaryNetwork(EngineState s) =>
    s.activeNetwork ?? (s.networks.isNotEmpty ? s.networks.first : null);

final RegExp _kUnicastMacRe =
    RegExp(r'^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$');

/// True for a well-formed MAC whose I/G (multicast) bit is clear.
bool isValidUnicastMac(String raw) {
  final mac = raw.trim();
  if (!_kUnicastMacRe.hasMatch(mac)) return false;
  final first = int.parse(mac.substring(0, 2), radix: 16);
  return (first & 0x01) == 0;
}

/// Stored, non-randomized (global) MACs from active-network devices for one-tap WoL fill.
List<({String label, String mac})> _wolMacCandidates(EngineState s) {
  final pool = s.activeNetwork != null ? s.activeNetworkDevices : s.activeDevices;
  final out = <({String label, String mac})>[];
  final seen = <String>{};
  for (final d in pool) {
    for (final a in d.addresses) {
      final mac = a.mac;
      if (mac == null || mac.isEmpty) continue;
      if (isLocallyAdministeredOrMulticastMac(mac)) continue;
      if (!seen.add(mac.toUpperCase())) continue;
      out.add((label: '${a.ip} · $mac', mac: mac));
    }
  }
  return out.take(8).toList(growable: false);
}

class DiagnosticsScreen extends ConsumerStatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  ConsumerState<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends ConsumerState<DiagnosticsScreen> {
  // 1. Ping
  final _pingTarget = TextEditingController();
  final _pingCount = TextEditingController(text: '4');
  final _pingTimeout = TextEditingController(text: '1000');
  final _pingInterval = TextEditingController(text: '250');
  PingToolReport? _pingRep;
  bool _pingEdited = false;

  // 2. Traceroute
  final _trTarget = TextEditingController();
  final _trMaxHops = TextEditingController(text: '15');
  final _trTimeout = TextEditingController(text: '700');
  TracerouteToolReport? _trRep;
  bool _trEdited = false;

  // 3. DNS & DNSSEC
  final _dnsDomain = TextEditingController(text: 'example.com');
  final _dnsResolvers = TextEditingController(text: '1.1.1.1,8.8.8.8');
  DnsRecordType _dnsRecordType = DnsRecordType.a;
  bool _dnsCheckSec = true;
  final _dnsBogus = TextEditingController(text: 'dnssec-failed.org');
  DnsToolReport? _dnsRep;

  // 4. TCP Port Scan
  final _psTarget = TextEditingController();
  final _psPorts = TextEditingController(text: '80,443,554');
  final _psTimeout = TextEditingController(text: '350');
  ScanRateProfile _psRate = ScanRateProfile.gentle;
  bool _psExternal = false;
  bool _psHighRisk = false;
  PortScanToolReport? _psRep;
  bool _psEdited = false;

  // 5. Wake-on-LAN
  final _wolMac = TextEditingController();
  final _wolPrefix = TextEditingController();
  int _wolPort = 9;
  WolToolReport? _wolRep;
  bool _wolPrefixEdited = false;
  String? _lastResolvedSubnet;
  List<String> _detectedPrefixes = const [];

  bool _running = false;
  int _initialTabIndex = 0;
  String? _activeKind;
  String? _activeEstimate;
  ActivityProgress? _activity;
  CancelToken? _cancelToken;
  Timer? _pollTimer;
  String? _statusMsg;
  String? _statusKind;
  String? _error;

  @override
  void initState() {
    super.initState();
    final pending = ref.read(pendingDiagnosticTargetProvider);
    if (pending != null) {
      _applyPendingTarget(pending);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(pendingDiagnosticTargetProvider.notifier).clear();
        }
      });
    }
    final initState0 = ref.read(engineControllerProvider);
    final initNet = _primaryNetwork(initState0);
    final gw = initNet?.gatewayIp;
    final subnet = initNet?.subnet;
    _applyGatewayDefault(gw);
    if (subnet != null && subnet.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncWolPrefixForSubnet(subnet);
      });
    }
  }

  void _applyPendingTarget(PendingDiagnosticTarget pending) {
    _initialTabIndex = pending.tabIndex.clamp(0, 4);
    final ip = pending.targetIp?.trim();
    if (ip != null && ip.isNotEmpty) {
      _pingTarget.text = ip;
      _pingEdited = true;
      _trTarget.text = ip;
      _trEdited = true;
      _psTarget.text = ip;
      _psEdited = true;
    }
    final mac = pending.targetMac?.trim();
    if (mac != null && mac.isNotEmpty) {
      _wolMac.text = mac;
    }
  }

  void _applyGatewayDefault(String? gatewayIp) {
    final gw = gatewayIp?.trim() ?? '';
    if (gw.isEmpty) return;
    if (!_pingEdited && _pingTarget.text.isEmpty) _pingTarget.text = gw;
    if (!_trEdited && _trTarget.text.isEmpty) _trTarget.text = gw;
    if (!_psEdited && _psTarget.text.isEmpty) _psTarget.text = gw;
  }

  Future<void> _syncWolPrefixForSubnet(String? subnet) async {
    if (subnet == null || subnet.trim().isEmpty || _wolPrefixEdited) return;
    if (_lastResolvedSubnet == subnet && _wolPrefix.text.isNotEmpty) return;
    _lastResolvedSubnet = subnet;
    final resolver = ref.read(localWolPrefixResolverProvider);
    final found = await resolver(subnet);
    if (!mounted || _wolPrefixEdited || found == null || found.isEmpty) return;
    setState(() {
      _wolPrefix.text = found;
      _detectedPrefixes = {found, ..._detectedPrefixes}.toList();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _cancelToken?.cancel();
    _pingTarget.dispose();
    _pingCount.dispose();
    _pingTimeout.dispose();
    _pingInterval.dispose();
    _trTarget.dispose();
    _trMaxHops.dispose();
    _trTimeout.dispose();
    _dnsDomain.dispose();
    _dnsResolvers.dispose();
    _dnsBogus.dispose();
    _psTarget.dispose();
    _psPorts.dispose();
    _psTimeout.dispose();
    _wolMac.dispose();
    _wolPrefix.dispose();
    super.dispose();
  }

  void _stopActiveTool() {
    _cancelToken?.cancel();
    unawaited(ref.read(engineControllerProvider.notifier).cancelActivity());
  }

  Future<void> _exec(
    Future<void> Function(CancelToken token) action, {
    String? kind,
    String? estimateLabel,
  }) async {
    final token = CancelToken();
    final started = DateTime.now();
    final ctrl = ref.read(engineControllerProvider.notifier);
    setState(() {
      _running = true;
      _activeKind = kind;
      _activeEstimate = estimateLabel;
      _activity = null;
      _cancelToken = token;
      _statusMsg = null;
      _statusKind = null;
      _error = null;
    });
    if (kind != null && kind != 'wol') {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted || !_running) return;
        unawaited(
          ctrl.getActivityProgress().then((p) {
            if (mounted && _running) {
              setState(() => _activity = p);
            }
          }).catchError((_) {}),
        );
      });
    }
    try {
      await action(token);
      if (mounted) {
        final elapsedMs = DateTime.now().difference(started).inMilliseconds;
        final l10n = AppLocalizations.of(context);
        final isEn = l10n.localeName.startsWith('en');
        setState(() {
          _statusKind = kind;
          _statusMsg = l10n.completedInLabel(
            formatElapsedDuration(elapsedMs, english: isEn),
          );
        });
      }
    } catch (err) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        final isEn = l10n.localeName.startsWith('en');
        if (token.isCancelled) {
          setState(() {
            _statusKind = kind;
            _statusMsg = l10n.stoppedByUser;
          });
        } else {
          setState(() => _error = formatUserFriendlyEngineError(err, english: isEn));
        }
      }
    } finally {
      _pollTimer?.cancel();
      _pollTimer = null;
      if (mounted) {
        setState(() {
          _running = false;
          _activeKind = null;
          _activeEstimate = null;
          _cancelToken = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<EngineState>(engineControllerProvider, (prev, next) {
      final nextNet = _primaryNetwork(next);
      final gw = nextNet?.gatewayIp;
      _applyGatewayDefault(gw);
      final subnet = nextNet?.subnet;
      if (subnet != null && subnet != _lastResolvedSubnet) {
        _syncWolPrefixForSubnet(subnet);
      }
    });

    final engState = ref.watch(engineControllerProvider);
    final activeSubnet = _primaryNetwork(engState)?.subnet;
    final activeGateway = _primaryNetwork(engState)?.gatewayIp;
    final wolMacCandidates = _wolMacCandidates(engState);
    final ctrl = ref.read(engineControllerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final wolPreview = previewDirectedBroadcast(_wolPrefix.text);
    final wolIsNetAddr = isNetworkAddressPrefix(_wolPrefix.text);
    final parsedPorts = parsePortExpression(_psPorts.text);
    final psNeedsHighRisk = parsedPorts.length > 64;
    final dnsResCount = _dnsResolvers.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .length;
    final dnsEst = estimateDnsDurationText(
      resolverCount: dnsResCount,
      checkDnssec: _dnsCheckSec,
      english: Localizations.localeOf(context).languageCode == 'en',
    );
    final psEst = estimatePortScanDurationText(
      portCount: parsedPorts.isEmpty ? 1 : parsedPorts.length,
      rateProfile: _psRate,
      timeoutMs: int.tryParse(_psTimeout.text) ?? 350,
      english: Localizations.localeOf(context).languageCode == 'en',
    );
    final l10n = AppLocalizations.of(context);
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    final pingEstLocalized = estimatePingDurationText(
      count: int.tryParse(_pingCount.text) ?? 4,
      intervalMs: int.tryParse(_pingInterval.text) ?? 250,
      timeoutMs: int.tryParse(_pingTimeout.text) ?? 1000,
      english: isEn,
    );
    final trEstLocalized = estimateTracerouteDurationText(
      maxHops: int.tryParse(_trMaxHops.text) ?? 15,
      timeoutMs: int.tryParse(_trTimeout.text) ?? 700,
      english: isEn,
    );

    return DefaultTabController(
      length: 5,
      initialIndex: _initialTabIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.diagnosticsTitle, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          TabBar(
            isScrollable: true,
            tabs: [
              const Tab(text: 'Ping'),
              const Tab(text: 'Traceroute'),
              const Tab(text: 'DNS & DNSSEC'),
              Tab(text: l10n.diagnosticsTabPortScan),
              const Tab(text: 'Wake-on-LAN'),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: scheme.error)),
            ),
          if (_running && _activeKind != null && _activeKind != 'wol')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LiveActivityCard(
                progress: _activity,
                estimatedLabel: _activeEstimate ?? (isEn ? '~1–5 s' : '~1–5 sn'),
                onStop: _stopActiveTool,
              ),
            ),
          if (_running && _activeKind == 'wol')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l10n.diagnosticsSending),
            ),
          Expanded(
            child: TabBarView(
              children: [
                // 1. Ping
                ListView(
                  padding: const EdgeInsets.only(top: 12),
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: SectionGuide(content: kGuidePing),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _pingTarget,
                      onChanged: (_) => _pingEdited = true,
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsTargetIp,
                        hintText: activeGateway ?? l10n.diagnosticsTargetIpHint,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _pingCount,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsPacketCount,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
                      title: Text(l10n.advancedSettings),
                      initiallyExpanded: false,
                      children: [
                        TextField(
                          controller: _pingTimeout,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: l10n.diagnosticsTimeoutMs,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _pingInterval,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: l10n.diagnosticsIntervalMs,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('${l10n.diagnosticsNoteLabel}: ${l10n.safetyNoPing}.'),
                    const SizedBox(height: 6),
                    Text(l10n.estimatedDurationLabel(pingEstLocalized), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _running
                            ? null
                            : () => _exec(
                                  (token) async {
                                    final cnt = int.tryParse(_pingCount.text) ?? 4;
                                    final to = (int.tryParse(_pingTimeout.text) ?? 1000).clamp(100, 5000);
                                    final iv = (int.tryParse(_pingInterval.text) ?? 250).clamp(100, 5000);
                                    final r = await ctrl.runPing(
                                      target: _pingTarget.text.trim(),
                                      count: cnt,
                                      timeoutMs: to,
                                      intervalMs: iv,
                                      cancelToken: token,
                                    );
                                    if (mounted) setState(() => _pingRep = r);
                                  },
                                  kind: 'ping',
                                  estimateLabel: pingEstLocalized,
                                ),
                        child: Text(l10n.diagnosticsStartPing),
                      ),
                    ),
                    if (!_running && _statusKind == 'ping' && _statusMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(_statusMsg!, style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (_pingRep != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InfoRow(
                                label: l10n.diagnosticsSentReceived,
                                value: '${_pingRep!.sent} / ${_pingRep!.received}',
                              ),
                              InfoRow(
                                label: l10n.diagnosticsPacketLoss,
                                value: '${_pingRep!.packetLossPct}%',
                              ),
                              InfoRow(
                                label: 'min / avg / max (ms)',
                                value:
                                    '${_pingRep!.minMs ?? '—'} / ${_pingRep!.avgMs ?? '—'} / ${_pingRep!.maxMs ?? '—'}',
                              ),
                              InfoRow(
                                label: 'p50 / p95 (ms)',
                                value:
                                    '${_pingRep!.p50Ms ?? '—'} / ${_pingRep!.p95Ms ?? '—'}',
                              ),
                              InfoRow(
                                label: 'Jitter (ms)',
                                value: _pingRep!.jitterMs == null
                                    ? '—'
                                    : _pingRep!.jitterMs!.toStringAsFixed(2),
                              ),
                              InfoRow(
                                label: l10n.diagnosticsNoteLabel,
                                value: isEn ? l10n.safetyNoPing : _pingRep!.notice,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                // 2. Traceroute
                ListView(
                  padding: const EdgeInsets.only(top: 12),
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: SectionGuide(content: kGuideTraceroute),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _trTarget,
                      onChanged: (_) => _trEdited = true,
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsTargetIp,
                        hintText: activeGateway ?? l10n.diagnosticsTargetIpHint,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _trMaxHops,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsMaxHops,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
                      title: Text(l10n.advancedSettings),
                      initiallyExpanded: false,
                      children: [
                        TextField(
                          controller: _trTimeout,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: l10n.diagnosticsHopTimeoutMs,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(l10n.estimatedDurationLabel(trEstLocalized), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _running
                            ? null
                            : () => _exec(
                                  (token) async {
                                    final hops = int.tryParse(_trMaxHops.text) ?? 15;
                                    final to = (int.tryParse(_trTimeout.text) ?? 700).clamp(100, 5000);
                                    final r = await ctrl.runTraceroute(
                                      target: _trTarget.text.trim(),
                                      maxHops: hops,
                                      timeoutMs: to,
                                      cancelToken: token,
                                    );
                                    if (mounted) setState(() => _trRep = r);
                                  },
                                  kind: 'traceroute',
                                  estimateLabel: trEstLocalized,
                                ),
                        child: Text(l10n.diagnosticsStartTraceroute),
                      ),
                    ),
                    if (!_running && _statusKind == 'traceroute' && _statusMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(_statusMsg!, style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (_trRep != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InfoRow(
                                label: 'traceroute_mode',
                                value: _trRep!.tracerouteMode.toJson(),
                              ),
                              InfoRow(
                                label: l10n.diagnosticsControlPlaneNote,
                                value: isEn
                                    ? l10n.diagnosticsControlPlaneNoteBody
                                    : _trRep!.controlPlaneNote,
                              ),
                              const Divider(),
                              for (final h in _trRep!.hops)
                                Text(
                                  'Hop ${h.ttl}: ${h.timedOut ? l10n.diagnosticsHopTimedOut : '${h.responder ?? '—'} (${h.rttMs ?? '—'} ms)'}',
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                // 3. DNS & DNSSEC
                ListView(
                  padding: const EdgeInsets.only(top: 12),
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: SectionGuide(content: kGuideDns),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _dnsDomain,
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsDomain,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _dnsResolvers,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsResolvers,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
                      title: Text(l10n.advancedSettings),
                      initiallyExpanded: false,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(l10n.diagnosticsRecordType),
                              for (final rt in DnsRecordType.values)
                                ChoiceChip(
                                  label: Text(rt.toJson()),
                                  selected: _dnsRecordType == rt,
                                  onSelected: (_) => setState(() => _dnsRecordType = rt),
                                ),
                            ],
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.diagnosticsRunDnssec),
                          value: _dnsCheckSec,
                          onChanged: (v) => setState(() => _dnsCheckSec = v),
                        ),
                        if (_dnsCheckSec)
                          TextField(
                            controller: _dnsBogus,
                            decoration: InputDecoration(
                              labelText: l10n.diagnosticsBogusDomain,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(l10n.estimatedDurationLabel(dnsEst), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _running
                            ? null
                            : () => _exec(
                                  (token) async {
                                    final list = _dnsResolvers.text
                                        .split(',')
                                        .map((s) => s.trim())
                                        .where((s) => s.isNotEmpty)
                                        .toList();
                                    final r = await ctrl.runDnsCheck(
                                      domain: _dnsDomain.text.trim(),
                                      resolvers: list,
                                      recordType: _dnsRecordType,
                                      checkDnssec: _dnsCheckSec,
                                      dnssecValidDomain: _dnsDomain.text.trim(),
                                      dnssecBogusDomain: _dnsBogus.text.trim(),
                                      cancelToken: token,
                                    );
                                    if (mounted) setState(() => _dnsRep = r);
                                  },
                                  kind: 'dns',
                                  estimateLabel: dnsEst,
                                ),
                        child: Text(l10n.diagnosticsStartDns),
                      ),
                    ),
                    if (!_running && _statusKind == 'dns' && _statusMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(_statusMsg!, style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (_dnsRep != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InfoRow(
                                label: l10n.diagnosticsConsistency,
                                value: _dnsRep!.consistent
                                    ? l10n.diagnosticsConsistent
                                    : l10n.diagnosticsInconsistent,
                              ),
                              for (final rr in _dnsRep!.results)
                                InfoRow(
                                  label: rr.resolver,
                                  value: rr.error ??
                                      '${rr.rcode} (${rr.rttMs.toStringAsFixed(1)} ms) -> ${rr.answers.join(', ')}',
                                ),
                              if (_dnsRep!.dnssec != null) ...[
                                const Divider(),
                                InfoRow(
                                  label: l10n.diagnosticsDnssecStatus,
                                  value: _dnsRep!.dnssec!.status.toJson(),
                                ),
                                InfoRow(
                                  label: l10n.diagnosticsAdBogus,
                                  value:
                                      '${_dnsRep!.dnssec!.validAdBit} / ${_dnsRep!.dnssec!.bogusRcode}',
                                ),
                                if (_dnsRep!.dnssec!.validAdBit &&
                                    _dnsRep!.dnssec!.bogusRcode == 'NOERROR' &&
                                    _dnsRep!.dnssec!.status ==
                                        DnssecResultStatus.nonValidating)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      l10n.diagnosticsDnssecNoErrorNote,
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                // 4. TCP Port Scan
                ListView(
                  padding: const EdgeInsets.only(top: 12),
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: SectionGuide(content: kGuidePortScan),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _psTarget,
                      onChanged: (_) => setState(() {
                        _psEdited = true;
                        _psExternal = false;
                      }),
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsTargetIp,
                        hintText: activeGateway ?? l10n.diagnosticsTargetIpHint,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _psPorts,
                      onChanged: (_) => setState(() => _psHighRisk = false),
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsPortList,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
                      title: Text(l10n.advancedSettings),
                      initiallyExpanded: false,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(l10n.diagnosticsPresetsLabel),
                              for (final entry in kPortScanPresets.entries)
                                ActionChip(
                                  label: Text(
                                    switch (entry.key) {
                                      'Yaygın' => l10n.diagnosticsPresetCommon,
                                      'Kamera' => l10n.diagnosticsPresetCamera,
                                      'Yönetim' => l10n.diagnosticsPresetMgmt,
                                      _ => entry.key,
                                    },
                                  ),
                                  onPressed: () => setState(() {
                                    _psPorts.text = entry.value;
                                    _psHighRisk = false;
                                  }),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(l10n.rateProfileLabel),
                              ChoiceChip(
                                label: Text('${l10n.rateGentle} (gentle)'),
                                selected: _psRate == ScanRateProfile.gentle,
                                onSelected: (_) => setState(() => _psRate = ScanRateProfile.gentle),
                              ),
                              ChoiceChip(
                                label: Text('${l10n.rateBalanced} (balanced)'),
                                selected: _psRate == ScanRateProfile.balanced,
                                onSelected: (_) => setState(() => _psRate = ScanRateProfile.balanced),
                              ),
                              ChoiceChip(
                                label: Text('${l10n.rateFastLan} (fast_lan)'),
                                selected: _psRate == ScanRateProfile.fastLan,
                                onSelected: (_) => setState(() => _psRate = ScanRateProfile.fastLan),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _psTimeout,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: l10n.diagnosticsPortTimeoutMs,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.diagnosticsExternalTarget),
                          subtitle: Text(l10n.diagnosticsDefaultOff),
                          value: _psExternal,
                          onChanged: (v) => setState(() => _psExternal = v),
                        ),
                      ],
                    ),
                    if (psNeedsHighRisk)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _psHighRisk,
                        onChanged: (v) => setState(() => _psHighRisk = v ?? false),
                        title: Text(l10n.diagnosticsHighRiskPorts(parsedPorts.length)),
                      ),
                    Text('${l10n.diagnosticsNoteLabel}: ${l10n.safetyOpenPort}.'),
                    const SizedBox(height: 6),
                    Text(l10n.estimatedDurationLabel(psEst), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _running || (psNeedsHighRisk && !_psHighRisk)
                            ? null
                            : () => _exec(
                                  (token) async {
                                    final to = (int.tryParse(_psTimeout.text) ?? 350).clamp(50, 5000);
                                    final r = await ctrl.runPortScan(
                                      target: _psTarget.text.trim(),
                                      ports: parsedPorts,
                                      explicitExternalTarget: _psExternal,
                                      highRiskConfirmed: _psHighRisk,
                                      rateProfile: _psRate,
                                      timeoutMs: to,
                                      cancelToken: token,
                                    );
                                    if (mounted) setState(() => _psRep = r);
                                  },
                                  kind: 'portscan',
                                  estimateLabel: psEst,
                                ),
                        child: Text(l10n.diagnosticsStartPortScan),
                      ),
                    ),
                    if (!_running && _statusKind == 'portscan' && _statusMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(_statusMsg!, style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (_psRep != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final pr in _psRep!.results)
                                    Chip(
                                      label: Text('${pr.port}: ${pr.state.toJson()}'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(isEn ? l10n.safetyOpenPort : _psRep!.notice),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                // 5. Wake-on-LAN
                ListView(
                  padding: const EdgeInsets.only(top: 12),
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: SectionGuide(content: kGuideWol),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _wolMac,
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsTargetMac,
                        hintText: 'AA:BB:CC:DD:EE:FF',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (wolMacCandidates.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(l10n.diagnosticsFillFromDevice),
                          for (final c in wolMacCandidates)
                            ActionChip(
                              label: Text(c.label),
                              onPressed: () => setState(() {
                                _wolMac.text = c.mac;
                                _error = null;
                              }),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextField(
                      controller: _wolPrefix,
                      decoration: InputDecoration(
                        labelText: l10n.diagnosticsLocalPrefix,
                        hintText: wolPrefixHint(activeSubnet, english: isEn),
                        helperText: activeSubnet != null
                            ? l10n.diagnosticsActiveSubnet(activeSubnet)
                            : null,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) {
                        _wolPrefixEdited = true;
                        setState(() {});
                      },
                    ),
                    const SizedBox(height: 6),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
                      title: Text(l10n.advancedSettings),
                      initiallyExpanded: false,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text('UDP Port:'),
                              ChoiceChip(
                                label: const Text('Port 9'),
                                selected: _wolPort == 9,
                                onSelected: (_) => setState(() => _wolPort = 9),
                              ),
                              ChoiceChip(
                                label: const Text('Port 7'),
                                selected: _wolPort == 7,
                                onSelected: (_) => setState(() => _wolPort = 7),
                              ),
                            ],
                          ),
                        ),
                        if (_detectedPrefixes.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Wrap(
                              spacing: 6,
                              children: [
                                Text(l10n.diagnosticsDetectedIface),
                                for (final p in _detectedPrefixes)
                                  ActionChip(
                                    label: Text(p),
                                    onPressed: () => setState(() {
                                      _wolPrefix.text = p;
                                      _wolPrefixEdited = true;
                                    }),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      wolIsNetAddr
                          ? l10n.diagnosticsWolNetAddrWarn
                          : wolPreview != null
                              ? l10n.diagnosticsWolPreview(wolPreview, _wolPort)
                              : l10n.diagnosticsWolInvalidPrefix,
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _running
                            ? null
                            : () {
                                if (!isValidUnicastMac(_wolMac.text)) {
                                  setState(() => _error = l10n.diagnosticsWolBadMac);
                                  return;
                                }
                                _exec(
                                  (token) async {
                                    final r = await ctrl.sendWol(
                                      targetMac: _wolMac.text.trim(),
                                      interfacePrefix: _wolPrefix.text.trim(),
                                      port: _wolPort,
                                      cancelToken: token,
                                    );
                                    if (mounted) setState(() => _wolRep = r);
                                  },
                                  kind: 'wol',
                                );
                              },
                        child: Text(l10n.diagnosticsSendWol),
                      ),
                    ),
                    if (!_running && _statusKind == 'wol' && _statusMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(_statusMsg!, style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (_wolRep != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: InfoRow(
                            label: l10n.diagnosticsSentPacket,
                            value:
                                '${_wolRep!.bytesSent} B -> ${_wolRep!.directedBroadcast}:${_wolRep!.port} (${_wolRep!.targetMac})',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
