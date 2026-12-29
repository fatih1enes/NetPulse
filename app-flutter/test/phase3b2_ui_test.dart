import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/application/network_scope.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/diagnostics/diagnostics_screen.dart';
import 'package:netpulse_app/features/events/events_screen.dart';
import 'package:netpulse_app/features/router.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/shared/widgets/live_activity_card.dart';
import 'package:netpulse_app/generated/default_client/models/access_state.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding_risk_level.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding_source_layer.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_layer.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_report.dart';
import 'package:netpulse_app/generated/default_client/models/capabilities.dart';
import 'package:netpulse_app/generated/default_client/models/capability_flags.dart';
import 'package:netpulse_app/generated/default_client/models/capability_flags_traceroute_mode.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_address.dart';
import 'package:netpulse_app/generated/default_client/models/device_address_family.dart';
import 'package:netpulse_app/generated/default_client/models/device_address_scope.dart';
import 'package:netpulse_app/generated/default_client/models/device_classification.dart';
import 'package:netpulse_app/generated/default_client/models/device_classification_category.dart';
import 'package:netpulse_app/generated/default_client/models/device_identity.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/dns_record_type.dart';
import 'package:netpulse_app/generated/default_client/models/dns_resolver_result.dart';
import 'package:netpulse_app/generated/default_client/models/dns_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/dnssec_result.dart';
import 'package:netpulse_app/generated/default_client/models/dnssec_result_status.dart';
import 'package:netpulse_app/generated/default_client/models/event_envelope.dart';
import 'package:netpulse_app/generated/default_client/models/event_severity.dart';
import 'package:netpulse_app/generated/default_client/models/event_type.dart';
import 'package:netpulse_app/generated/default_client/models/health_status.dart';
import 'package:netpulse_app/generated/default_client/models/health_status_status.dart';
import 'package:netpulse_app/generated/default_client/models/mac_source.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_connection_type.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';
import 'package:netpulse_app/generated/default_client/models/ping_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_port_result.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_port_result_state.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/purge_preview.dart';
import 'package:netpulse_app/generated/default_client/models/purge_report.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_progress.dart';
import 'package:netpulse_app/generated/default_client/models/scan_progress_stage.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';
import 'package:netpulse_app/generated/default_client/models/traceroute_hop.dart';
import 'package:netpulse_app/generated/default_client/models/traceroute_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/traceroute_tool_report_traceroute_mode.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/generated/default_client/models/wol_tool_report.dart';

class _FullFakeController extends EngineController {
  _FullFakeController(this._initial);

  final EngineState _initial;
  bool? lastScanExplicitApproval;
  String? updatedName;
  TrustState? updatedTrust;
  String? approvedNetworkId;
  String? approvedMac;
  bool? purgeConfirmed;
  bool auditRunCalled = false;
  String? lastPingTarget;
  String? lastTracerouteTarget;
  bool? lastPortScanExternal;
  bool dnssecNonValidatingNoError = false;
  int wolCalls = 0;
  String? lastWolMac;

  @override
  EngineState build() => _initial;

  @override
  Future<void> startScan({
    StartScanRequestMode mode = StartScanRequestMode.quick,
    String? networkId,
    bool explicitApproval = false,
    ScanModeStrategy? scanMode,
    ScanRateProfile? rateProfile,
    String? targetCidr,
    bool explicitExternalTarget = false,
    bool highRiskConfirmed = false,
  }) async {
    lastScanExplicitApproval = explicitApproval;
    if (!explicitApproval) {
      throw const ScanApprovalRequiredException(
        'explicit_approval_required: subnet is larger than /24',
      );
    }
  }

  @override
  Future<Device> updateDevice({
    required String deviceId,
    String? customName,
    TrustState? trustState,
    bool? alertsMuted,
    bool? proxyArpLabel,
  }) async {
    updatedName = customName;
    updatedTrust = trustState;
    return state.devices.firstWhere((d) => d.deviceId == deviceId);
  }

  @override
  Future<NetworkProfile> approveGatewayBaseline({
    required String networkId,
    required String approvedGatewayMac,
  }) async {
    approvedNetworkId = networkId;
    approvedMac = approvedGatewayMac;
    return state.networks.firstWhere((n) => n.networkId == networkId);
  }

  @override
  Future<String> exportStorage() async {
    return '{"schema_version":2,"camera_findings":[{"finding_id":"cf-1"}]}';
  }

  @override
  Future<PurgePreview> previewPurgeStorage({
    int? standardDays,
    int? randomMacDays,
  }) async {
    return const PurgePreview(
      standardCutoff: '2026-11-20T10:00:00Z',
      randomMacCutoff: '2026-12-13T10:00:00Z',
      expiredEvents: 4,
      expiredObservations: 2,
      expiredScanRuns: 1,
      expiredCameraFindings: 1,
      expiredRandomDevices: 1,
      expiredBackupFiles: [],
      retainedBackupFiles: ['backup-1.db'],
      retainedTablesNote: 'known devices retained',
    );
  }

  @override
  Future<PurgeReport> purgeStorage({
    required bool confirm,
    bool deleteBackups = false,
    int? standardDays,
    int? randomMacDays,
  }) async {
    purgeConfirmed = confirm;
    return const PurgeReport(
      executedAt: '2026-12-20T10:00:00Z',
      standardCutoff: '2026-11-20T10:00:00Z',
      randomMacCutoff: '2026-12-13T10:00:00Z',
      deletedEvents: 4,
      deletedObservations: 2,
      deletedScanRuns: 1,
      deletedCameraFindings: 1,
      deletedRandomDevices: 1,
      deletedBackupFiles: [],
      retainedBackupFiles: ['backup-1.db'],
      retainedTablesNote: 'known devices retained',
    );
  }

  @override
  Future<CameraAuditReport> runCameraAudit({
    String? networkId,
    bool explicitApproval = false,
    ScanRateProfile? rateProfile,
    List<CameraAuditLayer>? layers,
    List<String>? targetIps,
    CancelToken? cancelToken,
  }) async {
    auditRunCalled = true;
    final rep = CameraAuditReport(
      snapshotSeq: 9,
      networkId: 'net_low_01',
      clientIsolationDetected: false,
      evaluatedAt: DateTime.utc(2026, 12, 20, 10),
      findings: [
        CameraAuditFinding(
          findingId: '99999999-9999-4999-8999-999999999999',
          sourceLayer: CameraAuditFindingSourceLayer.lan,
          riskLevel: CameraAuditFindingRiskLevel.high,
          heuristicScore: 0.35,
          calibratedConfidence: null,
          deviceId: null,
          ip: '192.0.2.74',
          mac: '00:12:34:56:78:90',
          macSource: MacSource.mdnsTxt,
          ssidOrBleName: null,
          rssiDbm: null,
          evidence: const [],
          clientIsolationDetected: false,
          observedAt: DateTime.utc(2026, 12, 20, 10),
          fingerprintKey: 'lan:192.0.2.74',
          falsePositiveWatchNote:
              'rtsp_200_or_401 alone triggered high on media server',
        ),
      ],
    );
    state = state.copyWith(cameraAudit: rep);
    return rep;
  }

  @override
  Future<PingToolReport> runPing({
    required String target,
    int count = 4,
    int timeoutMs = 1000,
    int? intervalMs,
    int? scopeId,
    CancelToken? cancelToken,
  }) async {
    lastPingTarget = target;
    return PingToolReport(
      target: target,
      sent: count,
      received: count,
      packetLossPct: 0,
      minMs: 1.0,
      avgMs: 2.0,
      maxMs: 3.0,
      p50Ms: 2.0,
      p95Ms: 3.0,
      jitterMs: 1.6666666,
      jitterFormula: 'mean(|RTT_i - RTT_{i-1}|)',
      rttsMs: const [1, 2, 3, 2],
      notice: 'Ping yanıtı yok ≠ cihaz kapalı',
    );
  }

  @override
  Future<TracerouteToolReport> runTraceroute({
    required String target,
    int maxHops = 20,
    int timeoutMs = 700,
    CancelToken? cancelToken,
  }) async {
    lastTracerouteTarget = target;
    return TracerouteToolReport(
      target: target,
      tracerouteMode: TracerouteToolReportTracerouteMode.icmpTtl,
      reached: true,
      hops: const [
        TracerouteHop(
          ttl: 1,
          responder: '192.168.1.1',
          rttMs: 1.2,
          timedOut: false,
          reachedDest: true,
        ),
      ],
      controlPlaneNote: 'Kontrol düzlemi ICMP hız sınırlaması',
    );
  }

  @override
  Future<DnsToolReport> runDnsCheck({
    required String domain,
    required List<String> resolvers,
    DnsRecordType? recordType,
    int timeoutMs = 2000,
    bool checkDnssec = false,
    String? dnssecValidDomain,
    String? dnssecBogusDomain,
    CancelToken? cancelToken,
  }) async {
    return DnsToolReport(
      domain: domain,
      consistent: true,
      results: const [
        DnsResolverResult(
          resolver: '1.1.1.1',
          rttMs: 4.5,
          answers: ['93.184.216.34'],
          rcode: 'NOERROR',
          error: null,
        ),
      ],
      dnssec: DnssecResult(
        resolver: '1.1.1.1',
        validDomain: domain,
        bogusDomain: dnssecBogusDomain ?? 'dnssec-failed.org',
        validAdBit: true,
        validRcode: 'NOERROR',
        bogusRcode: dnssecNonValidatingNoError ? 'NOERROR' : 'SERVFAIL',
        status: dnssecNonValidatingNoError
            ? DnssecResultStatus.nonValidating
            : DnssecResultStatus.validating,
      ),
    );
  }

  @override
  Future<PortScanToolReport> runPortScan({
    required String target,
    required List<int> ports,
    bool explicitExternalTarget = false,
    bool highRiskConfirmed = false,
    ScanRateProfile? rateProfile,
    int concurrency = 16,
    int timeoutMs = 350,
    CancelToken? cancelToken,
  }) async {
    lastPortScanExternal = explicitExternalTarget;
    return PortScanToolReport(
      target: target,
      results: const [
        PortScanPortResult(port: 80, state: PortScanPortResultState.open),
        PortScanPortResult(
          port: 443,
          state: PortScanPortResultState.closedOrFiltered,
        ),
      ],
      notice: 'Açık port ≠ güvenlik açığı',
    );
  }

  @override
  Future<WolToolReport> sendWol({
    required String targetMac,
    required String interfacePrefix,
    int port = 9,
    CancelToken? cancelToken,
  }) async {
    wolCalls++;
    lastWolMac = targetMac;
    if (interfacePrefix.startsWith('255.255.255.255')) {
      throw const WolBroadcastRejectedException('255.255.255.255 yasaktır');
    }
    return WolToolReport(
      targetMac: targetMac,
      directedBroadcast: '192.168.1.255',
      port: port,
      bytesSent: 102,
    );
  }
}

EngineState _baseState() {
  final dev = Device(
    deviceId: '11111111-1111-4111-8111-111111111111',
    mergedInto: null,
    trustState: TrustState.unknown,
    addresses: const [
      DeviceAddress(
        ip: '192.168.1.10',
        family: DeviceAddressFamily.ipv4,
        scope: DeviceAddressScope.onLink,
        mac: 'A4:BB:CC:11:22:10',
        macSource: MacSource.arp,
        isPrimary: true,
      ),
    ],
    identity: const DeviceIdentity(
      hostname: 'Cam-1',
      vendor: null,
      mdnsName: null,
      ssdpFriendlyName: null,
      onvifModel: null,
      uuidUdn: null,
    ),
    classification: const DeviceClassification(
      ruleVersion: 'v0',
      category: DeviceClassificationCategory.unknown,
      heuristicScore: 0.4,
      calibratedConfidence: null,
      evidence: [],
    ),
    services: const [],
    openPorts: const [],
    latestMeasurement: null,
    status: DeviceStatus.online,
    firstSeenAt: DateTime.utc(2026, 12, 20, 8),
    lastSeenAt: DateTime.utc(2026, 12, 20, 8),
  );
  return EngineState(
    connectionState: EngineConnectionState.connected,
    port: 41234,
    capabilities: const Capabilities(
      schemaVersion: '1.0.0',
      engine: 'windows-amd64',
      platformVersion: '10.0.26300',
      localNetworkAccess: AccessState.notRequired,
      wifiSsidAccess: AccessState.granted,
      capabilities: CapabilityFlags(
        macDiscovery: true,
        mdns: true,
        ssdp: true,
        onvifDiscovery: true,
        rawArp: false,
        passiveArpMonitor: false,
        neighborTableMonitor: true,
        tcpScan: true,
        icmpProbe: true,
        icmpViaSystemPing: false,
        tracerouteMode: CapabilityFlagsTracerouteMode.icmp,
        wolAvailable: true,
        wifiConnectedLinkInfo: true,
        wifiNearbyChannelScan: false,
      ),
    ),
    networks: [
      NetworkProfile(
        networkId: 'net_low_01',
        connectionType: NetworkProfileConnectionType.wifi,
        ssidHmac: null,
        identityConfidence: NetworkProfileIdentityConfidence.low,
        interfaceGuid: '{guid-1}',
        subnet: '192.168.1.0/24',
        gatewayIp: '192.168.1.1',
        gatewayIpv6: null,
        approvedGatewayMacBaseline: '00:11:22:33:44:55',
        currentGatewayMac: '00:11:22:33:44:66',
        wifiSsidAccess: AccessState.denied,
        firstSeenAt: DateTime.utc(2026, 12, 20, 8),
        lastSeenAt: DateTime.utc(2026, 12, 20, 8),
      ),
    ],
    devices: [dev],
  );
}

Widget _wrap(String route, _FullFakeController ctrl) {
  return ProviderScope(
    overrides: [
      engineControllerProvider.overrideWith(() => ctrl),
      engineLocationProvider.overrideWithValue(
        const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
      ),
      localWolPrefixResolverProvider.overrideWithValue(
        (subnet) async => subnet == '192.168.10.0/24' ? '192.168.10.120/24' : null,
      ),
    ],
    child: MaterialApp.router(
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: createNetPulseRouter(initialLocation: route),
    ),
  );
}

void main() {
  test('previewDirectedBroadcast computes subnet directed broadcast and rejects 255.255.255.255', () {
    expect(previewDirectedBroadcast('192.168.1.10/24'), '192.168.1.255');
    expect(previewDirectedBroadcast('10.20.0.50/22'), '10.20.3.255');
    expect(previewDirectedBroadcast('255.255.255.255/32'), isNull);
    expect(previewDirectedBroadcast('0.0.0.0/0'), isNull);
  });

  testWidgets('Overview explicit_approval retry, Networks baseline low-confidence, Device PATCH',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Overview flexible scan dialog: choose own_24 + gentle and confirm
    final ctrl1 = _FullFakeController(_baseState());
    await tester.pumpWidget(_wrap('/', ctrl1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelişmiş Tarama Seçenekleri'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Gelişmiş Tarama Seçenekleri'), findsWidgets);
    await tester.tap(find.text('Kendi /24 Bloğum (own_24)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Taramayı Başlat'));
    await tester.pumpAndSettle();
    expect(ctrl1.lastScanExplicitApproval, isFalse);
    // Focused authorization popup appears -> 1 click confirms and retries with explicit_approval=true!
    expect(find.text('Ağ Yetkisi Onayı Gerekli'), findsOneWidget);
    await tester.tap(find.text('Yetkim Var — Taramayı Başlat'));
    await tester.pumpAndSettle();
    expect(ctrl1.lastScanExplicitApproval, isTrue);

    // 2. Networks baseline approval dialog warns on low identity_confidence
    await tester.pumpWidget(_wrap('/networks', ctrl1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gateway Baseline Onayla'));
    await tester.pumpAndSettle();
    expect(find.text('Yeni ağ mı, modem mi değişti?'), findsOneWidget);
    expect(find.textContaining('DÜŞÜK (identity_confidence: low)'), findsOneWidget);
    await tester.tap(find.text('Baseline Onayla'));
    await tester.pumpAndSettle();
    expect(ctrl1.approvedNetworkId, 'net_low_01');
    expect(ctrl1.approvedMac, '00:11:22:33:44:66');

    // 3. Device Detail PATCH save
    await tester.pumpWidget(
      _wrap('/devices/11111111-1111-4111-8111-111111111111', ctrl1),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Giris Kamera');
    await tester.scrollUntilVisible(
      find.text('Kaydet'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(ctrl1.updatedName, 'Giris Kamera');

    // Emptying the name must reach the engine: null is omitted from the request.
    await tester.enterText(find.byType(TextField).first, ' ');
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(ctrl1.updatedName, '');

    // Same for the rename dialog of the device list.
    ctrl1.updatedName = null;
    await tester.pumpWidget(_wrap('/devices', ctrl1));
    await tester.pumpAndSettle();
    final rename = find.byTooltip('Yeniden adlandır').first;
    await tester.ensureVisible(rename);
    await tester.pumpAndSettle();
    await tester.tap(rename);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(ctrl1.updatedName, '');
  });

  testWidgets('KVKK export/purge double-confirm and Camera audit run watch note',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _FullFakeController(_baseState());
    await tester.pumpWidget(_wrap('/capabilities', ctrl));
    await tester.pumpAndSettle();
    expect(find.textContaining('hassas ağ verisi içerir'), findsOneWidget);
    await tester.tap(find.text('Verileri Dışa Aktar (JSON)'));
    await tester.pumpAndSettle();
    expect(find.text('Panoya Kopyala'), findsOneWidget);
    expect(find.textContaining('camera_findings'), findsWidgets);

    await tester.tap(find.text('Verileri Temizle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tüm veritabanını silmez'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('30 günden eski'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('7 günden eski'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Devam Et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kalıcı Olarak Temizle'));
    await tester.pumpAndSettle();
    expect(ctrl.purgeConfirmed, isTrue);
    expect(find.text('Son Temizleme Raporu'), findsOneWidget);
    expect(find.text('Silinen kamera bulguları'), findsOneWidget);
    expect(find.text('backup-1.db'), findsOneWidget);

    // Camera audit run -> shows false_positive_watch_note & fingerprint_key & zero '%'
    await tester.pumpWidget(_wrap('/camera-audit', ctrl));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kamera Denetimini Çalıştır'));
    await tester.pumpAndSettle();
    expect(ctrl.auditRunCalled, isTrue);
    expect(find.textContaining('Yanlış pozitif uyarısı:'), findsOneWidget);
    expect(find.text('lan:192.0.2.74'), findsOneWidget);
    expect(find.text('Kalibre edilmedi'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('DiagnosticsScreen exercises all 5 tabs and safety language',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _FullFakeController(_baseState());
    await tester.pumpWidget(_wrap('/diagnostics', ctrl));
    await tester.pumpAndSettle();

    // 1. Ping (Jitter rounded to 2 decimals; no verbose jitter_formula row)
    await tester.tap(find.text('Ping Başlat'));
    await tester.pumpAndSettle();
    expect(find.text('Jitter (ms)'), findsOneWidget);
    expect(find.text('1.67'), findsOneWidget);
    expect(find.textContaining('1.6666666'), findsNothing);
    expect(find.text('Gecikme sapması (jitter)'), findsNothing);
    expect(find.textContaining('Ping yanıtı yok ≠ cihaz kapalı'), findsWidgets);

    // 2. Traceroute
    await tester.tap(find.text('Traceroute'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Traceroute Başlat'));
    await tester.pumpAndSettle();
    expect(find.text('icmp_ttl'), findsOneWidget);
    expect(find.textContaining('Kontrol düzlemi ICMP hız sınırlaması'), findsOneWidget);

    // 3. DNS & DNSSEC
    await tester.tap(find.text('DNS & DNSSEC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DNS Testi Çalıştır'));
    await tester.pumpAndSettle();
    expect(find.text('validating'), findsOneWidget);
    expect(find.textContaining('SERVFAIL'), findsWidgets);

    // 4. TCP Port Scan (expand Gelişmiş ayarlar to verify explicit_external_target default false)
    await tester.tap(find.text('TCP Port Tarama'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelişmiş ayarlar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Varsayılan kapalıdır.'), findsOneWidget);
    await tester.tap(find.text('Port Taraması Başlat'));
    await tester.pumpAndSettle();
    expect(ctrl.lastPortScanExternal, isFalse);
    expect(find.text('80: open'), findsOneWidget);
    expect(find.text('443: closed_or_filtered'), findsOneWidget);
    expect(find.textContaining('Açık port ≠ güvenlik açığı'), findsWidgets);

    // 5. Wake-on-LAN (no hardcoded 192.168.1.10/24; user enters MAC and local prefix)
    await tester.tap(find.text('Wake-on-LAN'));
    await tester.pumpAndSettle();
    // Empty MAC is rejected client-side without calling the engine.
    await tester.tap(find.text('WoL Magic Packet Gönder'));
    await tester.pumpAndSettle();
    expect(find.text('Önce geçerli bir unicast MAC adresi girin.'), findsOneWidget);
    expect(ctrl.wolCalls, 0);
    // One-tap fill chip from stored non-LAA device MAC (active network 192.168.1.0/24 is not confirmed -> all devices).
    await tester.tap(find.text('192.168.1.10 · A4:BB:CC:11:22:10'));
    await tester.pumpAndSettle();
    expect(find.text('A4:BB:CC:11:22:10'), findsWidgets);
    expect(find.text('Önce geçerli bir unicast MAC adresi girin.'), findsNothing);
    expect(find.text('192.168.1.10/24'), findsNothing);
    await tester.enterText(find.byType(TextField).at(0), 'AA:BB:CC:11:22:33');
    await tester.enterText(find.byType(TextField).at(1), '192.168.1.10/24');
    await tester.pumpAndSettle();
    expect(find.textContaining('192.168.1.255:9'), findsOneWidget);
    await tester.tap(find.text('WoL Magic Packet Gönder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('102 B -> 192.168.1.255:9'), findsOneWidget);
  });

  testWidgets('Diagnostics dynamic hotspot gateway, DNSSEC NOERROR note, and local-time Turkish events',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final base = _baseState();
    final hotspotUtc = DateTime.utc(2026, 12, 20, 9, 15, 30);
    final ctrl = _FullFakeController(
      base.copyWith(
        networks: [
          NetworkProfile(
            networkId: 'net_hotspot',
            connectionType: NetworkProfileConnectionType.wifi,
            ssidHmac: 'hmac-hotspot',
            identityConfidence: NetworkProfileIdentityConfidence.high,
            interfaceGuid: '{guid-wifi}',
            subnet: '192.168.10.0/24',
            gatewayIp: '192.168.10.1',
            gatewayIpv6: null,
            approvedGatewayMacBaseline: '02:1A:2B:3C:4D:5E',
            currentGatewayMac: '02:1A:2B:3C:4D:5E',
            wifiSsidAccess: AccessState.granted,
            firstSeenAt: hotspotUtc,
            lastSeenAt: hotspotUtc,
          ),
        ],
        events: [
          EventEnvelope(
            eventId: '77777777-7777-4777-8777-777777777777',
            seq: 1,
            dedupKey: 'k1',
            networkId: 'net_hotspot',
            deviceId: null,
            eventType: EventType.newUnknownDevice,
            severity: EventSeverity.warning,
            summary: '192.168.10.1 tespit edildi',
            details: const {},
            observedAt: hotspotUtc,
          ),
        ],
      ),
    )..dnssecNonValidatingNoError = true;

    await tester.pumpWidget(_wrap('/diagnostics', ctrl));
    await tester.pumpAndSettle();

    // Ping prefills dynamic hotspot gateway (not 192.168.1.1)
    expect(find.text('192.168.1.1'), findsNothing);
    await tester.tap(find.text('Ping Başlat'));
    await tester.pumpAndSettle();
    expect(ctrl.lastPingTarget, '192.168.10.1');

    // Traceroute prefills dynamic hotspot gateway
    await tester.tap(find.text('Traceroute'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Traceroute Başlat'));
    await tester.pumpAndSettle();
    expect(ctrl.lastTracerouteTarget, '192.168.10.1');

    // DNSSEC AD=true + bogus NOERROR shows Turkish explanation
    await tester.tap(find.text('DNS & DNSSEC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DNS Testi Çalıştır'));
    await tester.pumpAndSettle();
    expect(find.text('non_validating'), findsOneWidget);
    expect(find.textContaining('şeffaf UDP/53 yönlendirmesi'), findsOneWidget);

    // WoL auto-resolves local adapter IP in 192.168.10.0/24 and warns on .0 network address
    await tester.tap(find.text('Wake-on-LAN'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aktif alt ağ: 192.168.10.0/24'), findsOneWidget);
    expect(find.textContaining('192.168.10.255:9'), findsOneWidget);
    expect(isNetworkAddressPrefix('192.168.10.0/24'), isTrue);
    expect(isNetworkAddressPrefix('192.168.10.120/24'), isFalse);

    // Events screen renders local timestamp (no trailing Z) + Turkish summary + raw event_type
    await tester.pumpWidget(_wrap('/events', ctrl));
    await tester.pumpAndSettle();
    final expectedLocal = formatLocalEventTime(hotspotUtc);
    expect(expectedLocal.endsWith('Z'), isFalse);
    expect(find.textContaining('Yeni bilinmeyen cihaz görüldü'), findsOneWidget);
    expect(find.textContaining('new_unknown_device'), findsOneWidget);
    expect(find.textContaining(expectedLocal), findsOneWidget);
  });

  testWidgets('Active vs historical network badges, Turkish capabilities labels, and Camera warning text',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final base = _baseState();
    final now = DateTime.utc(2026, 12, 20, 10);
    final oldNet = NetworkProfile(
      networkId: 'net_old_hotspot',
      connectionType: NetworkProfileConnectionType.wifi,
      ssidHmac: 'hmac-old',
      identityConfidence: NetworkProfileIdentityConfidence.high,
      interfaceGuid: '{guid-1}',
      subnet: '192.168.10.0/24',
      gatewayIp: '192.168.10.1',
      gatewayIpv6: null,
      approvedGatewayMacBaseline: '02:1A:2B:3C:4D:5E',
      currentGatewayMac: '02:1A:2B:3C:4D:5E',
      wifiSsidAccess: AccessState.granted,
      firstSeenAt: now,
      lastSeenAt: now,
    );
    final activeNet = NetworkProfile(
      networkId: 'net_current_home',
      connectionType: NetworkProfileConnectionType.wifi,
      ssidHmac: 'hmac-home',
      identityConfidence: NetworkProfileIdentityConfidence.high,
      interfaceGuid: '{guid-1}',
      subnet: '192.168.1.0/24',
      gatewayIp: '192.168.1.1',
      gatewayIpv6: null,
      approvedGatewayMacBaseline: '00:11:22:33:44:55',
      currentGatewayMac: '00:11:22:33:44:55',
      wifiSsidAccess: AccessState.granted,
      firstSeenAt: now,
      lastSeenAt: now,
    );

    // Case A: connected to an unscanned network (currentNetworkId == null)
    final unscannedCtrl = _FullFakeController(
      base.copyWith(
        health: const HealthStatus(
          status: HealthStatusStatus.ok,
          engineVersion: '0.2.0',
          currentNetworkId: null,
          latestSeq: 1,
        ),
        networks: [oldNet],
      ),
    );
    await tester.pumpWidget(_wrap('/', unscannedCtrl));
    await tester.pumpAndSettle();
    expect(
      find.text('Önceki kayıtlı ağ verisi gösteriliyor (aktif ağ henüz taranmadı).'),
      findsOneWidget,
    );

    // Case B: one active, one historical network profile (fresh ProviderScope per state)
    final mixedState = base.copyWith(
      health: const HealthStatus(
        status: HealthStatusStatus.ok,
        engineVersion: '0.2.0',
        currentNetworkId: 'net_current_home',
        latestSeq: 1,
      ),
      networks: [activeNet, oldNet],
    );
    await tester.pumpWidget(
      KeyedSubtree(key: UniqueKey(), child: _wrap('/', _FullFakeController(mixedState))),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Önceki kayıtlı ağ verisi gösteriliyor (aktif ağ henüz taranmadı).'),
      findsNothing,
    );
    await tester.pumpWidget(
      KeyedSubtree(key: UniqueKey(), child: _wrap('/networks', _FullFakeController(mixedState))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Şu an aktif'), findsOneWidget);
    expect(find.text('Kayıtlı (geçmiş ağ)'), findsOneWidget);

    // Case C: Capabilities shows Turkish label + traceroute_mode
    await tester.pumpWidget(
      KeyedSubtree(key: UniqueKey(), child: _wrap('/capabilities', _FullFakeController(mixedState))),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('traceroute_mode'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('traceroute_mode'), findsOneWidget);

    // Case D: Camera screen updated permitted-network and client-isolation text
    await tester.pumpWidget(
      KeyedSubtree(key: UniqueKey(), child: _wrap('/camera-audit', _FullFakeController(mixedState))),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('İzin verilen ağlarda (ev, ofis, konakladığınız otel odası vb.) kullanın.'),
      findsOneWidget,
    );
    expect(find.textContaining('istemci izolasyonu'), findsOneWidget);
  });

  testWidgets('All 8 go_router routes render cleanly', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _FullFakeController(_baseState());
    for (final route in [
      '/',
      '/networks',
      '/devices',
      '/devices/11111111-1111-4111-8111-111111111111',
      '/events',
      '/camera-audit',
      '/diagnostics',
      '/capabilities',
    ]) {
      await tester.pumpWidget(_wrap(route, ctrl));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'route $route threw');
    }
  });

  test('ipv4InCidr / deviceInSubnet scope helpers', () {
    expect(ipv4InCidr('10.20.3.200', '10.20.0.0/22'), isTrue);
    expect(ipv4InCidr('10.20.4.1', '10.20.0.0/22'), isFalse);
    expect(ipv4InCidr('192.168.10.1', '10.20.0.0/22'), isFalse);
    expect(ipv4InCidr('not-an-ip', '10.20.0.0/22'), isFalse);
  });

  testWidgets('Live ScanProgress bar (0/253 empty, 120/253 partial), isolation note, and active-network counts',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    ScanProgress prog(int processed, int found) => ScanProgress(
          active: true,
          scanId: 's1',
          scanMode: ScanModeStrategy.own24,
          rateProfile: ScanRateProfile.gentle,
          stage: ScanProgressStage.stage2Own24,
          blocksCompleted: 0,
          blocksTotal: 1,
          hostsProcessed: processed,
          hostsTotalEstimate: 253,
          hostsFound: found,
          elapsedMs: 4200,
          cancelled: false,
        );
    final base = _baseState();
    final now = DateTime.utc(2026, 12, 20, 10);
    NetworkProfile net(String id, String subnet) => NetworkProfile(
          networkId: id,
          connectionType: NetworkProfileConnectionType.wifi,
          ssidHmac: 'h-$id',
          identityConfidence: NetworkProfileIdentityConfidence.high,
          interfaceGuid: '{g}',
          subnet: subnet,
          gatewayIp: null,
          gatewayIpv6: null,
          approvedGatewayMacBaseline: null,
          currentGatewayMac: null,
          wifiSsidAccess: AccessState.granted,
          firstSeenAt: now,
          lastSeenAt: now,
        );

    Future<void> pumpOverview(EngineState s) async {
      await tester.pumpWidget(
        KeyedSubtree(key: UniqueKey(), child: _wrap('/', _FullFakeController(s))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    await pumpOverview(base.copyWith(isScanning: true, scanProgress: prog(0, 0)));
    var bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 0.0);
    expect(bar.backgroundColor, isNotNull);
    expect(find.textContaining('İşlenen: 0/253'), findsOneWidget);
    expect(find.textContaining('Süre: 4.2 sn'), findsOneWidget);

    await pumpOverview(base.copyWith(isScanning: true, scanProgress: prog(120, 1)));
    bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, closeTo(120 / 253, 1e-9));
    expect(find.textContaining('İşlenen: 120/253'), findsOneWidget);
    expect(find.textContaining('Bulunan: 1'), findsOneWidget);

    // Isolation note after a finished scan (0/1 responders).
    await pumpOverview(base.copyWith(scanNote: 'Tarama tamamlandı; yalnızca ağ geçidi (veya 0 ek cihaz) yanıt verdi. Bağlı olduğunuz ağda istemci izolasyonu açık olabilir (ek cihaz yok ≠ ağ boş).'));
    expect(find.textContaining('yalnızca ağ geçidi (veya 0 ek cihaz) yanıt verdi'), findsOneWidget);

    // Active vs past network: university /22 active, old hotspot device is a past-network record.
    Device dev(String id, String ip) => Device(
          deviceId: id,
          mergedInto: null,
          trustState: TrustState.unknown,
          addresses: [
            DeviceAddress(
              ip: ip,
              family: DeviceAddressFamily.ipv4,
              scope: DeviceAddressScope.onLink,
              mac: null,
              macSource: null,
              isPrimary: true,
            ),
          ],
          identity: base.devices.first.identity,
          classification: base.devices.first.classification,
          services: const [],
          openPorts: const [],
          latestMeasurement: null,
          status: DeviceStatus.online,
          firstSeenAt: now,
          lastSeenAt: now,
        );
    final mixed = base.copyWith(
      health: const HealthStatus(
        status: HealthStatusStatus.ok,
        engineVersion: '0.2.0',
        currentNetworkId: 'net_uni',
        latestSeq: 1,
      ),
      networks: [net('net_uni', '10.20.0.0/22'), net('net_hotspot', '192.168.10.0/24')],
      devices: [
        dev('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10.20.0.1'),
        dev('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '192.168.10.1'),
      ],
    );
    expect(mixed.activeDevices.length, 2);
    expect(mixed.activeNetworkDevices.length, 1);
    await pumpOverview(mixed);
    expect(find.text('Aktif Cihaz (bu ağ)'), findsOneWidget);
    expect(find.text('1'), findsWidgets);

    await tester.pumpWidget(
      KeyedSubtree(key: UniqueKey(), child: _wrap('/devices', _FullFakeController(mixed))),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('10.20.0.1'), findsOneWidget);
    expect(find.textContaining('192.168.10.1'), findsNothing); // default filter hides past-network devices
    await tester.tap(find.text('Tüm ağlar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('10.20.0.1'), findsOneWidget);
    expect(find.textContaining('192.168.10.1'), findsOneWidget);

    // No active network known -> all devices labelled as such.
    await pumpOverview(base);
    expect(find.text('Aktif Cihaz (tüm ağlar)'), findsOneWidget);
  });

  testWidgets('Events title is Turkish-only (no duplicate English summary)', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final t = DateTime.utc(2026, 12, 20, 9);
    final ctrl = _FullFakeController(
      _baseState().copyWith(events: [
        EventEnvelope(
          eventId: '88888888-8888-4888-8888-888888888888',
          seq: 1,
          dedupKey: 'k',
          networkId: 'n',
          deviceId: null,
          eventType: EventType.newUnknownDevice,
          severity: EventSeverity.warning,
          summary: 'New unknown device observed on LAN',
          details: const {},
          observedAt: t,
        ),
      ]),
    );
    await tester.pumpWidget(_wrap('/events', ctrl));
    await tester.pumpAndSettle();
    expect(find.text('[#1] Yeni bilinmeyen cihaz görüldü'), findsOneWidget);
    expect(find.textContaining('New unknown device'), findsNothing);
    expect(find.textContaining('new_unknown_device'), findsOneWidget);
  });

  testWidgets('Events shows IP/Vendor/LAA details, groups bulk new_unknown_device, and CameraAudit avoids false isolation on multi-device network',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    expect(formatElapsedDurationTr(40), '<0.1 sn');
    expect(formatElapsedDurationTr(1250), '1.3 sn');
    final est64 = estimateCameraAuditDurationText(
      layerCount: 5,
      rateProfile: ScanRateProfile.gentle,
      targetCount: 64,
    );
    expect(est64, '~4.3 sn–30 sn');

    final t = DateTime.utc(2026, 12, 20, 9);
    // 1. Single new_unknown_device with details + 4 consecutive ones grouped
    final events = <EventEnvelope>[
      EventEnvelope(
        eventId: '10000000-0000-4000-8000-000000000001',
        seq: 1,
        dedupKey: 'k1',
        networkId: 'net_1',
        deviceId: null,
        eventType: EventType.newUnknownDevice,
        severity: EventSeverity.warning,
        summary: 'New unknown device observed on LAN',
        details: const {'ip': '192.168.10.20', 'vendor': 'ExampleCorp', 'randomized_mac': false},
        observedAt: t,
      ),
      EventEnvelope(
        eventId: '10000000-0000-4000-8000-000000000002',
        seq: 2,
        dedupKey: 'k2',
        networkId: 'net_1',
        deviceId: null,
        eventType: EventType.newUnknownDevice,
        severity: EventSeverity.warning,
        summary: 'New unknown device observed on LAN',
        details: const {'ip': '192.168.10.21', 'randomized_mac': true},
        observedAt: t,
      ),
      EventEnvelope(
        eventId: '10000000-0000-4000-8000-000000000003',
        seq: 3,
        dedupKey: 'k3',
        networkId: 'net_1',
        deviceId: null,
        eventType: EventType.newUnknownDevice,
        severity: EventSeverity.warning,
        summary: 'New unknown device observed on LAN',
        details: const {'ip': '192.168.10.22', 'vendor': 'AcmeNet', 'randomized_mac': false},
        observedAt: t,
      ),
    ];
    await tester.pumpWidget(_wrap('/events', _FullFakeController(_baseState().copyWith(events: events))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Yeni bilinmeyen cihaz görüldü (3 cihaz)'), findsOneWidget);
    await tester.tap(find.textContaining('Yeni bilinmeyen cihaz görüldü (3 cihaz)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('192.168.10.20 · ExampleCorp'), findsOneWidget);
    expect(find.textContaining('192.168.10.21 · Rastgele/LAA MAC'), findsOneWidget);

    // 2. CameraAudit with >1 devices on active network does not show false isolation banner
    final base = _baseState();
    final net = NetworkProfile(
      networkId: 'net_uni',
      connectionType: NetworkProfileConnectionType.wifi,
      ssidHmac: 'h',
      identityConfidence: NetworkProfileIdentityConfidence.high,
      interfaceGuid: '{g}',
      subnet: '10.20.0.0/22',
      gatewayIp: '10.20.0.1',
      gatewayIpv6: null,
      approvedGatewayMacBaseline: null,
      currentGatewayMac: null,
      wifiSsidAccess: AccessState.granted,
      firstSeenAt: t,
      lastSeenAt: t,
    );
    Device mkDev(String id, String ip) => Device(
          deviceId: id,
          mergedInto: null,
          trustState: TrustState.unknown,
          addresses: [
            DeviceAddress(
              ip: ip,
              family: DeviceAddressFamily.ipv4,
              scope: DeviceAddressScope.onLink,
              mac: null,
              macSource: null,
              isPrimary: true,
            ),
          ],
          identity: base.devices.first.identity,
          classification: base.devices.first.classification,
          services: const [],
          openPorts: const [],
          latestMeasurement: null,
          status: DeviceStatus.online,
          firstSeenAt: t,
          lastSeenAt: t,
        );
    final camCtrl = _FullFakeController(
      base.copyWith(
        health: const HealthStatus(
          status: HealthStatusStatus.ok,
          engineVersion: '0.2.0',
          currentNetworkId: 'net_uni',
          latestSeq: 1,
        ),
        networks: [net],
        devices: [
          mkDev('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10.20.0.1'),
          mkDev('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '10.20.0.2'),
        ],
        cameraAudit: CameraAuditReport(
          snapshotSeq: 1,
          networkId: 'net_uni',
          clientIsolationDetected: true,
          findings: const [],
          evaluatedAt: t,
        ),
      ),
    );
    await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: _wrap('/camera-audit', camCtrl)));
    await tester.pumpAndSettle();
    expect(find.text('İstemci izolasyonu tespit edildi.'), findsNothing);
    expect(find.textContaining('Çoklu yayın (mDNS/SSDP) yanıtı sınırlı olabilir'), findsOneWidget);
  });
}
