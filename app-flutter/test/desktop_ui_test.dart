import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/core/loopback_http_client.dart';
import 'package:netpulse_app/core/sidecar_manager.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/router.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/main.dart';
import 'package:netpulse_app/generated/default_client/models/access_state.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding_risk_level.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_finding_source_layer.dart';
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
import 'package:netpulse_app/generated/default_client/models/event_envelope.dart';
import 'package:netpulse_app/generated/default_client/models/event_severity.dart';
import 'package:netpulse_app/generated/default_client/models/event_type.dart';
import 'package:netpulse_app/generated/default_client/models/mac_source.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_connection_type.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';
import 'package:netpulse_app/generated/default_client/models/scan_mode_strategy.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/start_scan_request_mode.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';

class _FakeEngineController extends EngineController {
  _FakeEngineController(this._initial);

  final EngineState _initial;
  String? mergedSourceId;
  String? mergedTargetId;
  bool throwApprovalRequiredOnScan = false;
  int startScanCalls = 0;
  ScanModeStrategy? lastScanMode;
  ScanRateProfile? lastRateProfile;
  int startSidecarCalls = 0;
  String? lastSidecarPath;
  Object? startSidecarError;

  @override
  EngineState build() => _initial;

  @override
  Future<void> startSidecar({
    required String executablePath,
    String? dbPath,
    LoopbackHttpClientFactory? clientFactory,
    void Function(String line)? onStderrLine,
  }) async {
    startSidecarCalls++;
    lastSidecarPath = executablePath;
    if (startSidecarError != null) {
      state = state.copyWith(
        connectionState: EngineConnectionState.error,
        lastError: startSidecarError,
      );
      throw startSidecarError!;
    }
    state = state.copyWith(
      connectionState: EngineConnectionState.connected,
      clearError: true,
    );
  }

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
    startScanCalls++;
    lastScanMode = scanMode;
    lastRateProfile = rateProfile;
    if (throwApprovalRequiredOnScan) {
      throw const ScanApprovalRequiredException(
        'explicit_approval_required: subnet is larger than /24',
      );
    }
  }

  @override
  Future<Device> mergeDevices({
    required String sourceDeviceId,
    required String targetDeviceId,
  }) async {
    mergedSourceId = sourceDeviceId;
    mergedTargetId = targetDeviceId;
    final target = state.devices.firstWhere((d) => d.deviceId == targetDeviceId);
    return target;
  }
}

Capabilities _caps({AccessState wifiAccess = AccessState.denied}) => Capabilities(
      schemaVersion: '1.0.0',
      engine: 'windows-amd64',
      platformVersion: '10.0.26300',
      localNetworkAccess: AccessState.notRequired,
      wifiSsidAccess: wifiAccess,
      capabilities: const CapabilityFlags(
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
        tracerouteMode: CapabilityFlagsTracerouteMode.unavailable,
        wolAvailable: true,
        wifiConnectedLinkInfo: false,
        wifiNearbyChannelScan: false,
      ),
    );

Device _device(
  String id, {
  required String ip,
  String? mac,
  String? hostname,
  String? customName,
  String? mergedInto,
  num heuristicScore = 65,
}) =>
    Device(
      deviceId: id,
      mergedInto: mergedInto,
      trustState: TrustState.unknown,
      customName: customName,
      addresses: [
        DeviceAddress(
          ip: ip,
          family: DeviceAddressFamily.ipv4,
          scope: DeviceAddressScope.onLink,
          mac: mac,
          macSource: mac != null ? MacSource.arp : null,
          isPrimary: true,
        ),
      ],
      identity: DeviceIdentity(
        hostname: hostname,
        vendor: null,
        mdnsName: null,
        ssdpFriendlyName: null,
        onvifModel: null,
        uuidUdn: null,
      ),
      classification: DeviceClassification(
        ruleVersion: 'v0',
        category: DeviceClassificationCategory.unknown,
        heuristicScore: heuristicScore,
        calibratedConfidence: null,
        evidence: const [],
      ),
      services: const [],
      openPorts: const [],
      latestMeasurement: null,
      status: DeviceStatus.online,
      firstSeenAt: DateTime.utc(2026, 12, 20, 8),
      lastSeenAt: DateTime.utc(2026, 12, 20, 8),
    );

EngineState _populatedState({bool clientIsolation = true}) {
  final devA = _device(
    '11111111-1111-4111-8111-111111111111',
    ip: '192.168.1.10',
    mac: 'AA:BB:CC:11:22:10',
    hostname: 'Alpha-Host',
    heuristicScore: 65,
  );
  final devB = _device(
    '22222222-2222-4222-8222-222222222222',
    ip: '192.168.1.20',
    mac: 'AA:BB:CC:11:22:20',
    hostname: 'Beta-Host',
  );
  final devMerged = _device(
    '33333333-3333-4333-8333-333333333333',
    ip: '192.168.1.30',
    mac: '02:11:22:33:44:55',
    hostname: 'Tombstone-Host',
    mergedInto: devB.deviceId,
  );
  return EngineState(
    connectionState: EngineConnectionState.connected,
    port: 41234,
    capabilities: _caps(wifiAccess: AccessState.denied),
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
        currentGatewayMac: '00:11:22:33:44:55',
        wifiSsidAccess: AccessState.denied,
        firstSeenAt: DateTime.utc(2026, 12, 20, 8),
        lastSeenAt: DateTime.utc(2026, 12, 20, 8),
      ),
    ],
    devices: [devA, devB, devMerged],
    cameraAudit: CameraAuditReport(
      snapshotSeq: 4,
      networkId: 'net_low_01',
      clientIsolationDetected: clientIsolation,
      evaluatedAt: DateTime.utc(2026, 12, 20, 8),
      findings: [
        CameraAuditFinding(
          findingId: '44444444-4444-4444-8444-444444444444',
          sourceLayer: CameraAuditFindingSourceLayer.lan,
          riskLevel: CameraAuditFindingRiskLevel.medium,
          heuristicScore: 55,
          calibratedConfidence: null,
          deviceId: devA.deviceId,
          ip: '192.168.1.10',
          mac: 'AA:BB:CC:11:22:10',
          macSource: MacSource.arp,
          ssidOrBleName: null,
          rssiDbm: null,
          evidence: const [],
          clientIsolationDetected: clientIsolation,
          observedAt: DateTime.utc(2026, 12, 20, 8),
        ),
      ],
    ),
    events: [
      EventEnvelope(
        eventId: '55555555-5555-4555-8555-555555555555',
        seq: 4,
        dedupKey: 'net_low_01:gw',
        networkId: 'net_low_01',
        deviceId: null,
        eventType: EventType.gatewayMacChanged,
        severity: EventSeverity.warning,
        summary: 'Gateway MAC değişti',
        details: const {'identity_confidence': 'low'},
        observedAt: DateTime.utc(2026, 12, 20, 8),
      ),
    ],
    snapshotSeq: 4,
    lastEventSeq: 4,
  );
}

Widget _wrapRouter({
  required String initialLocation,
  required _FakeEngineController fakeController,
  EngineLocationResult? location,
}) {
  final loc = location ??
      const EngineLocationResult(
        found: true,
        path: 'C:\\netpulse\\netpulse-engine.exe',
      );
  return ProviderScope(
    overrides: [
      engineControllerProvider.overrideWith(() => fakeController),
      engineLocationProvider.overrideWithValue(loc),
    ],
    child: MaterialApp.router(
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: createNetPulseRouter(initialLocation: initialLocation),
    ),
  );
}

void main() {
  testWidgets('wifi_ssid_access denied banner and missing engine error screen',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(_populatedState());
    await tester.pumpWidget(
      _wrapRouter(
        initialLocation: '/',
        fakeController: fake,
        location: const EngineLocationResult(
          found: false,
          errorMessage: 'Yerel motor ikilisi (netpulse-engine.exe) bulunamadı.',
          searchedPaths: ['C:\\missing\\netpulse-engine.exe'],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('wifi_ssid_access: denied'), findsOneWidget);
    expect(find.textContaining('ms-settings:privacy-location'), findsOneWidget);
    expect(find.textContaining(kLocationPrivacyNote), findsWidgets);
    expect(find.text('Motor ikilisi bulunamadı'), findsOneWidget);
  });

  testWidgets('1-click Manuel Tarama runs quick scan and opens /24 approval dialog on ScanApprovalRequiredException',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(_populatedState())
      ..throwApprovalRequiredOnScan = true;
    await tester.pumpWidget(
      _wrapRouter(initialLocation: '/', fakeController: fake),
    );
    await tester.pumpAndSettle();

    // 1-click button calls startScan directly (own_24 + gentle); when /24+ approval is required,
    // it opens the focused authorization confirmation popup (never raw exception name).
    await tester.tap(find.text('Manuel Tarama Başlat'));
    await tester.pumpAndSettle();
    expect(fake.startScanCalls, 1);
    expect(fake.lastScanMode, ScanModeStrategy.own24);
    expect(fake.lastRateProfile, ScanRateProfile.gentle);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Ağ Yetkisi Onayı Gerekli'), findsOneWidget);
    expect(find.text('Yetkim Var — Taramayı Başlat'), findsOneWidget);
    expect(find.textContaining('ScanApprovalRequiredException'), findsNothing);
  });

  testWidgets('NetPulseApp auto-starts sidecar and surfaces already-running cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(const EngineState())
      ..startSidecarError = const SidecarAlreadyRunningException();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWith(
            () => _FixedLocalePrefs(const AppPreferences(locale: Locale('tr'))),
          ),
          engineControllerProvider.overrideWith(() => fake),
          engineLocationProvider.overrideWithValue(
            const EngineLocationResult(
              found: true,
              path: 'C:\\netpulse\\netpulse-engine.exe',
            ),
          ),
        ],
        child: const NetPulseApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(fake.startSidecarCalls, 1);
    expect(fake.lastSidecarPath, 'C:\\netpulse\\netpulse-engine.exe');
    expect(find.textContaining('NetPulse zaten çalışıyor'), findsOneWidget);
    expect(find.text('Motoru Yeniden Başlat'), findsOneWidget);
  });

  testWidgets('AppShell uses honest event-stream label without snapshot_seq jargon',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(_populatedState());
    await tester.pumpWidget(
      _wrapRouter(initialLocation: '/', fakeController: fake),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bağlı (Olay akışı)'), findsOneWidget);
    expect(find.textContaining('Yerel motor: Bağlı (Olay akışı)'), findsOneWidget);
    expect(find.textContaining('Canlı (SSE)'), findsNothing);
    expect(find.textContaining('snapshot_seq'), findsNothing);
  });

  testWidgets('DevicesScreen displays and searches custom_name with top priority',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final namedDev = _device(
      '99999999-9999-4999-8999-999999999999',
      ip: '192.168.1.77',
      mac: 'AA:BB:CC:11:22:77',
      hostname: 'generic-host',
      customName: 'Oturma Odası TV',
    );
    final fake = _FakeEngineController(
      EngineState(
        connectionState: EngineConnectionState.connected,
        devices: [namedDev],
      ),
    );
    await tester.pumpWidget(
      _wrapRouter(initialLocation: '/devices', fakeController: fake),
    );
    await tester.pumpAndSettle();

    expect(find.text('Oturma Odası TV'), findsOneWidget);
    expect(find.text('generic-host'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'Oturma');
    await tester.pumpAndSettle();
    expect(find.text('Oturma Odası TV'), findsOneWidget);
  });

  testWidgets(
      'Tombstones hidden by default and Merge dialog enforces irreversible confirmation',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(_populatedState());
    await tester.pumpWidget(
      _wrapRouter(initialLocation: '/devices', fakeController: fake),
    );
    await tester.pumpAndSettle();

    // Tombstone hidden by default
    expect(find.text('Alpha-Host'), findsOneWidget);
    expect(find.text('Tombstone-Host'), findsNothing);

    // Reveal tombstones via the More menu
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Birleştirilmiş kayıtları göster'));
    await tester.pumpAndSettle();
    expect(find.text('Tombstone-Host'), findsOneWidget);

    // Navigate to Alpha-Host detail
    await tester.tap(find.text('Alpha-Host'));
    await tester.pumpAndSettle();

    // Zero '%' sign when calibrated_confidence == null; heuristic_score labeled cleanly
    expect(find.text('Kalibre edilmedi'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);

    // Scroll to merge button (ListView builds lazily), tap, verify warning text, confirm merge
    await tester.scrollUntilVisible(
      find.text('Hedefe Birleştir'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(find.text('Hedefe Birleştir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hedefe Birleştir'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Bu işlem geri alınamaz'), findsWidgets);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Hedefe Birleştir'),
      ),
    );
    await tester.pumpAndSettle();

    expect(fake.mergedSourceId, '11111111-1111-4111-8111-111111111111');
    expect(fake.mergedTargetId, '22222222-2222-4222-8222-222222222222');
  });

  testWidgets(
      'Camera audit hides percent for null confidence and shows client isolation warning',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(_populatedState(clientIsolation: true));
    await tester.pumpWidget(
      _wrapRouter(initialLocation: '/camera-audit', fakeController: fake),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('İstemci izolasyonu tespit edildi'), findsOneWidget);
    expect(find.textContaining('0 cihaz bulundu ≠ ağ boş'), findsWidgets);
    expect(find.text('Kalibre edilmedi'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.textContaining('çevrimdışı / SD kartlı'), findsOneWidget);
  });

  testWidgets('Empty inventory displays 0 cihaz bulundu != ag bos', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(
      const EngineState(connectionState: EngineConnectionState.connected),
    );
    await tester.pumpWidget(
      _wrapRouter(initialLocation: '/devices', fakeController: fake),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('0 cihaz bulundu ≠ ağ boş'), findsOneWidget);
  });

  testWidgets('All 7 routes render cleanly and mandatory safety language is shown',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeEngineController(_populatedState());
    final routes = [
      '/',
      '/networks',
      '/devices',
      '/devices/11111111-1111-4111-8111-111111111111',
      '/events',
      '/camera-audit',
      '/capabilities',
    ];
    for (final path in routes) {
      await tester.pumpWidget(
        _wrapRouter(initialLocation: path, fakeController: fake),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'route $path threw');
    }

    // On /capabilities, verify mandatory UI safety language and privacy note
    for (final notice in kMandatorySafetyNotices) {
      expect(find.textContaining(notice), findsOneWidget);
    }
    expect(find.textContaining(kLocationPrivacyNote), findsWidgets);
  });
}

class _FixedLocalePrefs extends AppPreferencesController {
  _FixedLocalePrefs(this._init);
  final AppPreferences _init;
  @override
  AppPreferences build() => _init;
}
