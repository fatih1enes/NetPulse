import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/diagnostics/diagnostics_screen.dart';
import 'package:netpulse_app/features/router.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/generated/default_client/models/activity_kind.dart';
import 'package:netpulse_app/generated/default_client/models/activity_progress.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_layer.dart';
import 'package:netpulse_app/generated/default_client/models/camera_audit_report.dart';
import 'package:netpulse_app/generated/default_client/models/dns_record_type.dart';
import 'package:netpulse_app/generated/default_client/models/dns_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/error_response.dart';
import 'package:netpulse_app/generated/default_client/models/error_response_code.dart';
import 'package:netpulse_app/generated/default_client/models/ping_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/port_scan_tool_report.dart';
import 'package:netpulse_app/generated/default_client/models/purge_preview.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/wol_tool_report.dart';

class _UxSpyController extends EngineController {
  _UxSpyController(this._initial);

  final EngineState _initial;
  DnsRecordType? lastDnsRecordType;
  ScanRateProfile? lastPortRate;
  List<int>? lastPorts;
  bool? lastPortHighRisk;
  int? lastWolPort;
  ScanRateProfile? lastCamRate;
  List<CameraAuditLayer>? lastCamLayers;
  Object? cameraAuditError;
  bool cancelActivityCalled = false;
  Completer<void>? pendingPing;
  ActivityProgress? liveActivity;

  @override
  Future<ActivityProgress> getActivityProgress({CancelToken? cancelToken}) async {
    return liveActivity ??
        const ActivityProgress(
          active: false,
          kind: ActivityKind.none,
          stage: 'idle',
          completed: 0,
          total: 0,
          found: 0,
          elapsedMs: 0,
          estimatedMinMs: 0,
          estimatedMaxMs: 0,
          liveItems: [],
          cancelled: false,
          message: null,
        );
  }

  @override
  Future<void> cancelActivity() async {
    cancelActivityCalled = true;
    if (pendingPing != null && !pendingPing!.isCompleted) {
      pendingPing!.completeError(const FormatException('cancelled'));
    }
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
    if (pendingPing != null) {
      await pendingPing!.future;
    }
    return PingToolReport(
      target: target,
      sent: count,
      received: count,
      packetLossPct: 0,
      minMs: 2,
      avgMs: 3,
      maxMs: 4,
      p50Ms: 3,
      p95Ms: 4,
      jitterMs: 0.5,
      jitterFormula: 'mean(|RTT_i - RTT_{i-1}|)',
      rttsMs: const [2, 3, 4, 3],
      notice: 'Ping yanıtı yok ≠ cihaz kapalı',
    );
  }

  @override
  EngineState build() => _initial;

  @override
  Future<PurgePreview> previewPurgeStorage({
    int? standardDays,
    int? randomMacDays,
  }) async {
    return const PurgePreview(
      standardCutoff: '2026-11-20T00:00:00Z',
      randomMacCutoff: '2026-12-13T00:00:00Z',
      expiredEvents: 7,
      expiredObservations: 3,
      expiredScanRuns: 2,
      expiredCameraFindings: 1,
      expiredRandomDevices: 4,
      expiredBackupFiles: [],
      retainedBackupFiles: [],
      retainedTablesNote: 'known devices retained',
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
    lastDnsRecordType = recordType;
    return DnsToolReport(domain: domain, consistent: true, results: const []);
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
    lastPorts = ports;
    lastPortRate = rateProfile;
    lastPortHighRisk = highRiskConfirmed;
    return PortScanToolReport(
      target: target,
      results: const [],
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
    lastWolPort = port;
    return WolToolReport(
      targetMac: targetMac,
      directedBroadcast: '192.168.1.255',
      port: port,
      bytesSent: 102,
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
    lastCamRate = rateProfile;
    lastCamLayers = layers;
    if (cameraAuditError != null) {
      throw cameraAuditError!;
    }
    return CameraAuditReport(
      snapshotSeq: 1,
      networkId: 'net_1',
      clientIsolationDetected: false,
      findings: const [],
      evaluatedAt: DateTime.utc(2026, 12, 20, 12),
    );
  }
}

Widget _wrapUx(String route, _UxSpyController ctrl) {
  return ProviderScope(
    overrides: [
      engineControllerProvider.overrideWith(() => ctrl),
      engineLocationProvider.overrideWithValue(
        const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
      ),
      localWolPrefixResolverProvider.overrideWithValue((_) async => '192.168.1.50/24'),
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
  test('parsePortExpression parses lists and ranges cleanly', () {
    expect(parsePortExpression('80, 443, 8000-8002'), [80, 443, 8000, 8001, 8002]);
  });

  testWidgets('SectionGuide starts collapsed and expands 4 Turkish headings', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _UxSpyController(
      const EngineState(connectionState: EngineConnectionState.connected),
    );
    await tester.pumpWidget(_wrapUx('/', ctrl));
    await tester.pumpAndSettle();

    // Collapsed by default -> 4 headings NOT visible yet.
    expect(find.text('Bu bölüm nedir?'), findsOneWidget);
    expect(find.text('Ne işe yarar?'), findsNothing);

    // Click to expand -> all 4 headings & terms appear.
    await tester.tap(find.text('Bu bölüm nedir?'));
    await tester.pumpAndSettle();
    expect(find.text('Ne işe yarar?'), findsOneWidget);
    expect(find.text('Neden yapılır?'), findsOneWidget);
    expect(find.text('Terimler'), findsOneWidget);
    expect(find.text('Sınırlar / Dikkat'), findsOneWidget);
  });

  testWidgets('Network glossary search/filter and purge preview work in Capabilities', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _UxSpyController(
      const EngineState(connectionState: EngineConnectionState.connected),
    );
    await tester.pumpWidget(_wrapUx('/capabilities', ctrl));
    await tester.pumpAndSettle();

    // Open searchable glossary dialog.
    await tester.tap(find.text('Ağ Terimleri Sözlüğü'));
    await tester.pumpAndSettle();
    expect(find.text('Ağ Terimleri Sözlüğü'), findsWidgets);
    await tester.enterText(find.byType(TextField).last, 'DNSSEC');
    await tester.pumpAndSettle();
    expect(find.text('DNSSEC'), findsOneWidget);
    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();

    // Purge dialog displays preview counts before deletion.
    await tester.tap(find.text('Verileri Temizle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Olaylar: 7'), findsOneWidget);
    expect(find.textContaining('Bilinmeyen rastgele MAC cihazları: 4'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
  });

  testWidgets('Advanced settings forward DNS record_type, PortScan presets/rate, WoL port 7, and Camera layers',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _UxSpyController(
      const EngineState(connectionState: EngineConnectionState.connected),
    );

    // 1. DNS TXT record_type
    await tester.pumpWidget(_wrapUx('/diagnostics', ctrl));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DNS & DNSSEC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelişmiş ayarlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'TXT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DNS Testi Çalıştır'));
    await tester.pumpAndSettle();
    expect(ctrl.lastDnsRecordType, DnsRecordType.txt);

    // 2. PortScan preset Kamera + fast_lan
    await tester.tap(find.text('TCP Port Tarama'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '192.168.1.10');
    await tester.tap(find.text('Gelişmiş ayarlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Kamera'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Hızlı LAN (fast_lan)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Port Taraması Başlat'));
    await tester.pumpAndSettle();
    expect(ctrl.lastPortRate, ScanRateProfile.fastLan);
    expect(ctrl.lastPorts, containsAll([554, 8554, 37777]));

    // 3. WoL UDP port 7
    await tester.tap(find.text('Wake-on-LAN'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'AA:BB:CC:11:22:33');
    await tester.enterText(find.byType(TextField).at(1), '192.168.1.10/24');
    await tester.tap(find.text('Gelişmiş ayarlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Port 7'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WoL Magic Packet Gönder'));
    await tester.pumpAndSettle();
    expect(ctrl.lastWolPort, 7);

    // 4. Camera audit fast_lan warning + all 5 Layer-1 chips active and selectable.
    final camSpy = _UxSpyController(
      const EngineState(connectionState: EngineConnectionState.connected),
    );
    await tester.pumpWidget(
      KeyedSubtree(key: UniqueKey(), child: _wrapUx('/camera-audit', camSpy)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelişmiş ayarlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Hızlı LAN (fast_lan)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('fast_lan yalnızca kendi ağınız içindir'), findsOneWidget);
    final ssdpChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'ssdp (v1.0 aktif)'),
    );
    expect(ssdpChip.onSelected, isNotNull);
    expect(ssdpChip.selected, isTrue);
    expect(find.widgetWithText(FilterChip, 'http_rtsp_banner (v1.0 aktif)'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'onvif (v1.0 aktif)'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'port_probe (v1.0 aktif)'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'mdns (v1.0 aktif)'), findsOneWidget);
    await tester.tap(find.text('Kamera Denetimini Çalıştır'));
    await tester.pumpAndSettle();
    expect(camSpy.lastCamRate, ScanRateProfile.fastLan);
    expect(
      camSpy.lastCamLayers,
      containsAll([
        CameraAuditLayer.mdns,
        CameraAuditLayer.ssdp,
        CameraAuditLayer.onvif,
        CameraAuditLayer.portProbe,
        CameraAuditLayer.httpRtspBanner,
      ]),
    );

    // 5. Camera audit no_on_link_scope error renders clear Turkish warning.
    camSpy.cameraAuditError = const EngineApiException(
      'no active on-link IPv4 interface scope available for camera audit',
      statusCode: 400,
      errorResponse: ErrorResponse(
        code: ErrorResponseCode.badRequest,
        message: 'no active on-link IPv4 interface scope available for camera audit',
        details: {'reason': 'no_on_link_scope'},
      ),
    );
    await tester.tap(find.text('Kamera Denetimini Çalıştır'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Aktif yerel ağ (IPv4) arayüzü bulunamadı'),
      findsOneWidget,
    );
  });

  testWidgets('Diagnostics shows single tab SectionGuide, dynamic estimates, live card, and cancel',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _UxSpyController(
      const EngineState(connectionState: EngineConnectionState.connected),
    );
    ctrl.pendingPing = Completer<void>();
    ctrl.liveActivity = const ActivityProgress(
      active: true,
      kind: ActivityKind.ping,
      stage: 'probing',
      completed: 2,
      total: 4,
      found: 2,
      elapsedMs: 1200,
      estimatedMinMs: 800,
      estimatedMaxMs: 4000,
      liveItems: ['1/4: 3.1 ms', '2/4: 4.0 ms'],
      cancelled: false,
      message: null,
    );

    await tester.pumpWidget(_wrapUx('/diagnostics', ctrl));
    await tester.pumpAndSettle();

    // Only ONE 'Bu bölüm nedir?' button visible (active tab only, no duplicate top guide).
    expect(find.text('Bu bölüm nedir?'), findsOneWidget);

    // Dynamic estimate changes when ping count changes from 4 to 12.
    expect(find.textContaining('Tahmini süre: ~'), findsOneWidget);
    final beforeEst = tester.widget<Text>(find.textContaining('Tahmini süre: ~')).data;
    await tester.enterText(find.byType(TextField).at(1), '12');
    await tester.pump();
    final afterEst = tester.widget<Text>(find.textContaining('Tahmini süre: ~')).data;
    expect(afterEst, isNot(equals(beforeEst)));

    // Enter target & start Ping -> live activity card appears with 2/4, live items, Geçen, Durdur.
    await tester.enterText(find.byType(TextField).first, '192.168.1.1');
    await tester.tap(find.text('Ping Başlat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('2/4 · Geçen: 1.2 sn'), findsOneWidget);
    expect(find.textContaining('1/4: 3.1 ms'), findsOneWidget);
    expect(find.text('Durdur'), findsOneWidget);

    // Press Durdur -> cancels both CancelToken & POST /tools/cancel.
    await tester.tap(find.text('Durdur'));
    await tester.pumpAndSettle();
    expect(ctrl.cancelActivityCalled, isTrue);
    expect(find.text('Kullanıcı tarafından durduruldu.'), findsOneWidget);
    expect(find.text('Durdur'), findsNothing);
  });
}
