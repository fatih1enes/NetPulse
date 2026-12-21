import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/overview/scan_config_dialog.dart';
import 'package:netpulse_app/features/router.dart';
import 'package:netpulse_app/generated/default_client/models/access_state.dart';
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
import 'package:netpulse_app/generated/default_client/models/health_status.dart';
import 'package:netpulse_app/generated/default_client/models/health_status_status.dart';
import 'package:netpulse_app/generated/default_client/models/mac_source.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_connection_type.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';
import 'package:netpulse_app/generated/default_client/models/scan_rate_profile.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

class _StubController extends EngineController {
  _StubController(this._initial);
  final EngineState _initial;
  @override
  EngineState build() => _initial;
}

Device _mkDev({
  required String id,
  required String ip,
  required String mac,
  String? vendor,
  TrustState trust = TrustState.unknown,
  DeviceStatus status = DeviceStatus.online,
  DeviceClassificationCategory category = DeviceClassificationCategory.unknown,
}) {
  return Device(
    deviceId: id,
    mergedInto: null,
    trustState: trust,
    customName: null,
    addresses: [
      DeviceAddress(
        ip: ip,
        family: DeviceAddressFamily.ipv4,
        scope: DeviceAddressScope.onLink,
        mac: mac,
        macSource: MacSource.arp,
        isPrimary: true,
      ),
    ],
    identity: DeviceIdentity(
      hostname: null,
      vendor: vendor,
      mdnsName: null,
      ssdpFriendlyName: null,
      onvifModel: null,
      uuidUdn: null,
    ),
    classification: DeviceClassification(
      ruleVersion: 'v0',
      category: category,
      heuristicScore: 0,
      calibratedConfidence: null,
      evidence: const [],
    ),
    services: const [],
    openPorts: const [],
    latestMeasurement: null,
    status: status,
    firstSeenAt: DateTime.utc(2026, 12, 20),
    lastSeenAt: DateTime.utc(2026, 12, 20),
  );
}

EventEnvelope _mkEvent(int seq) {
  return EventEnvelope(
    seq: seq,
    eventId: 'ev-$seq',
    dedupKey: 'dk-$seq',
    eventType: EventType.deviceJoined,
    severity: EventSeverity.info,
    networkId: 'net-1',
    deviceId: null,
    summary: 'Joined',
    details: const {},
    observedAt: DateTime.utc(2026, 12, 20, 10, seq),
  );
}

Widget _wrapRoute(String location, EngineState state) {
  return ProviderScope(
    overrides: [
      engineControllerProvider.overrideWith(() => _StubController(state)),
      engineLocationProvider.overrideWithValue(
        const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
      ),
    ],
    child: MaterialApp.router(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: createNetPulseRouter(initialLocation: location),
    ),
  );
}

final RegExp _kTrChars = RegExp(r'[ğĞşŞıİçÇöÖüÜ]');
const List<String> _kForbiddenEnSubstrings = <String>[
  'Bu bölüm nedir',
  'Gelişmiş ayarlar',
  'Teşhis Merkezi',
  'Tahmini süre',
  'Katman:',
  'Kalibre edil',
  'Gönderilen',
  'Paket kaybı',
  'Resync:',
];

void _assertNoTurkishLeaks(WidgetTester tester, String route) {
  for (final element in find.byType(Text).evaluate()) {
    final widget = element.widget as Text;
    final data = widget.data ?? widget.textSpan?.toPlainText() ?? '';
    if (data.isEmpty) continue;
    for (final bad in _kForbiddenEnSubstrings) {
      expect(
        data.contains(bad),
        isFalse,
        reason: 'Route $route leaked "$bad" in EN text: "$data"',
      );
    }
    expect(
      _kTrChars.hasMatch(data),
      isFalse,
      reason: 'Route $route leaked Turkish diacritics in EN text: "$data"',
    );
  }
}

void main() {
  testWidgets('All main routes under Locale(en) contain zero Turkish UI leaks',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final net = NetworkProfile(
      networkId: 'net-en-1',
      connectionType: NetworkProfileConnectionType.wifi,
      ssidHmac: null,
      identityConfidence: NetworkProfileIdentityConfidence.high,
      interfaceGuid: null,
      subnet: '192.0.2.0/24',
      gatewayIp: null,
      gatewayIpv6: null,
      approvedGatewayMacBaseline: null,
      currentGatewayMac: null,
      wifiSsidAccess: AccessState.granted,
      firstSeenAt: DateTime.utc(2026, 12, 20),
      lastSeenAt: DateTime.utc(2026, 12, 20),
    );
    final state = EngineState(
      connectionState: EngineConnectionState.connected,
      health: const HealthStatus(
        status: HealthStatusStatus.ok,
        engineVersion: '1.0.0',
        currentNetworkId: 'net-en-1',
        latestSeq: 1,
      ),
      networks: [net],
      events: [_mkEvent(1)],
      resyncCount: 3,
      devices: [
        _mkDev(
          id: '77777777-7777-4777-8777-777777777701',
          ip: '192.0.2.1',
          mac: '00:11:22:33:44:01',
          vendor: 'Ubiquiti Networks',
        ),
      ],
    );

    const routes = <String>[
      '/',
      '/devices',
      '/camera-audit',
      '/diagnostics',
      '/events',
      '/networks',
      '/capabilities',
    ];
    for (final route in routes) {
      await tester.pumpWidget(
        KeyedSubtree(key: ValueKey(route), child: _wrapRoute(route, state)),
      );
      await tester.pumpAndSettle();
      _assertNoTurkishLeaks(tester, route);
    }

    // Overview Identity Confidence must show 'High', not raw 'high'.
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey('ov-conf'), child: _wrapRoute('/', state)),
    );
    await tester.pumpAndSettle();
    expect(find.text('High'), findsOneWidget);
    expect(find.text('high'), findsNothing);
  });

  testWidgets('EN status bar renders singular "1 event" and hides Resync counter',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state1 = EngineState(
      connectionState: EngineConnectionState.connected,
      events: [_mkEvent(1)],
      resyncCount: 5,
    );
    await tester.pumpWidget(_wrapRoute('/', state1));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 event'), findsOneWidget);
    expect(find.textContaining('1 events'), findsNothing);
    expect(find.textContaining('Resync:'), findsNothing);

    final state2 = EngineState(
      connectionState: EngineConnectionState.connected,
      events: [_mkEvent(1), _mkEvent(2)],
      resyncCount: 5,
    );
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey('two'), child: _wrapRoute('/', state2)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2 events'), findsOneWidget);
  });

  testWidgets(
      'Redesigned Devices filters drop duplicate Unknown, filter Possible network gear, and Clear filters resets',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final gear = _mkDev(
      id: '88888888-8888-4888-8888-888888888801',
      ip: '192.0.2.1',
      mac: '00:11:22:33:44:01',
      vendor: 'Cisco Systems',
    );
    final laptop = _mkDev(
      id: '88888888-8888-4888-8888-888888888802',
      ip: '192.0.2.10',
      mac: '00:11:22:33:44:02',
      vendor: 'Apple',
      trust: TrustState.known,
      category: DeviceClassificationCategory.computer,
    );
    final priv = _mkDev(
      id: '88888888-8888-4888-8888-888888888803',
      ip: '192.0.2.20',
      mac: '02:AA:BB:CC:DD:20',
    );

    await tester.pumpWidget(
      _wrapRoute(
        '/devices',
        EngineState(
          connectionState: EngineConnectionState.connected,
          devices: [gear, laptop, priv],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No duplicate Unknown chip and clean 'Known (1)' label.
    expect(find.widgetWithText(ChoiceChip, 'Unknown (2)'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Known (Mine) (1)'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Known (1)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'All (3)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Branded (2)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Private-address (1)'), findsOneWidget);

    // Filter by Category dropdown -> Possible network gear (1).
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Possible network gear (1)').last);
    await tester.pumpAndSettle();
    expect(find.text('Cisco Systems'), findsOneWidget);
    expect(find.text('Apple'), findsNothing);
    expect(find.text('Private-address device'), findsNothing);

    // Clear filters brings all 3 back.
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Cisco Systems'), findsOneWidget);
    expect(find.text('Apple'), findsOneWidget);
    expect(find.text('Private-address device'), findsOneWidget);
  });

  testWidgets(
      'Expanded SectionGuide, Glossary, ScanConfigDialog, DeviceDetail, and error helpers have zero Turkish leaks in EN',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dev = _mkDev(
      id: '99999999-9999-4999-8999-999999999901',
      ip: '192.0.2.10',
      mac: '00:11:22:33:44:99',
      vendor: 'Apple',
    );
    final state = EngineState(
      connectionState: EngineConnectionState.connected,
      devices: [dev],
      scanNote: 'Tarama tamamlandı; yalnızca ağ geçidi (veya 0 ek cihaz) yanıt verdi. '
          'Bağlı olduğunuz ağda istemci izolasyonu açık olabilir (ek cihaz yok ≠ ağ boş).',
    );

    // 1. Overview with scanNote translated + About this section expanded.
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey('ov-en-full'), child: _wrapRoute('/', state)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About this section'));
    await tester.pumpAndSettle();
    _assertNoTurkishLeaks(tester, '/ (guide expanded)');

    // 2. Advanced Scan Options dialog (large subnet + high risk).
    await tester.tap(find.text('Advanced Scan Options'));
    await tester.pumpAndSettle();
    _assertNoTurkishLeaks(tester, 'ScanConfigDialog');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // 3. Capabilities + Network Glossary dialog + Reset dialog.
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey('cap-en-full'), child: _wrapRoute('/capabilities', state)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About this section'));
    await tester.pumpAndSettle();
    _assertNoTurkishLeaks(tester, '/capabilities (guide expanded)');
    await tester.tap(find.text('Network Glossary'));
    await tester.pumpAndSettle();
    _assertNoTurkishLeaks(tester, 'NetworkGlossaryDialog');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // 4. Device Detail (must NOT leak Turkish heuristic/calibrated text!).
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('dev-en-full'),
        child: _wrapRoute('/devices/${dev.deviceId}', state),
      ),
    );
    await tester.pumpAndSettle();
    _assertNoTurkishLeaks(tester, '/devices/:id');
    expect(find.text('Not calibrated'), findsOneWidget);

    // 5. Camera Audit & Diagnostics expanded guides.
    for (final route in const ['/camera-audit', '/diagnostics', '/events', '/networks', '/devices']) {
      await tester.pumpWidget(
        KeyedSubtree(key: ValueKey('guide-$route'), child: _wrapRoute(route, state)),
      );
      await tester.pumpAndSettle();
      final guideBtn = find.text('About this section');
      if (guideBtn.evaluate().isNotEmpty) {
        await tester.tap(guideBtn.first);
        await tester.pumpAndSettle();
      }
      _assertNoTurkishLeaks(tester, '$route (guide expanded)');
    }

    // 6. Error, CIDR, and Go-message localization helpers.
    final enMsgs = <String>[
      formatUserFriendlyEngineError(
        const ScanApprovalRequiredException('raw'),
        english: true,
      ),
      formatUserFriendlyEngineError(
        const ScanHighRiskConfirmationRequiredException('raw'),
        english: true,
      ),
      formatUserFriendlyEngineError(
        const ExternalTargetApprovalRequiredException('raw'),
        english: true,
      ),
      formatUserFriendlyEngineError(
        const ScanInvalidCidrException('raw'),
        english: true,
      ),
      formatUserFriendlyEngineError(
        const ScanCancelledException(),
        english: true,
      ),
      formatUserFriendlyEngineError(
        const PurgeNotConfirmedException(),
        english: true,
      ),
      formatUserFriendlyEngineError(
        const WolBroadcastRejectedException('raw'),
        english: true,
      ),
      formatUserFriendlyEngineError(
        const EngineCursorGapException('raw'),
        english: true,
      ),
      localizeEngineMessage('Port 554 açık', english: true),
      localizeEngineMessage('1/4: zaman aşımı', english: true),
      localizeEngineMessage('1.1.1.1 yanıtladı (12.3 ms)', english: true),
      localizeEngineMessage('example.com doğrulanıyor (DO=1)', english: true),
      inspectCustomIpv4Cidr('127.0.0.0/8', null, english: true).errorText ?? '',
      inspectCustomIpv4Cidr('::/64', null, english: true).errorText ?? '',
      estimateDurationText(254, ScanRateProfile.gentle, english: true),
    ];
    for (final m in enMsgs) {
      expect(_kTrChars.hasMatch(m), isFalse, reason: 'Helper leaked TR in EN: "$m"');
    }
  });
}
