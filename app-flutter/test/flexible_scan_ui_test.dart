import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/overview/scan_config_dialog.dart';
import 'package:netpulse_app/features/router.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/generated/default_client/models/access_state.dart';
import 'package:netpulse_app/generated/default_client/models/health_status.dart';
import 'package:netpulse_app/generated/default_client/models/health_status_status.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_connection_type.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';

class _CapturingController extends EngineController {
  _CapturingController(this._initial);

  final EngineState _initial;

  @override
  EngineState build() => _initial;
}

EngineState _largeSubnetState(String subnet, String gw, {Object? lastError}) {
  final now = DateTime.utc(2026, 12, 20, 12);
  return EngineState(
    connectionState: EngineConnectionState.connected,
    port: 41234,
    health: const HealthStatus(
      status: HealthStatusStatus.ok,
      engineVersion: '0.2.0',
      currentNetworkId: 'net_campus',
      latestSeq: 1,
    ),
    networks: [
      NetworkProfile(
        networkId: 'net_campus',
        connectionType: NetworkProfileConnectionType.wifi,
        ssidHmac: 'hmac-campus',
        identityConfidence: NetworkProfileIdentityConfidence.high,
        interfaceGuid: '{wifi-1}',
        subnet: subnet,
        gatewayIp: gw,
        gatewayIpv6: null,
        approvedGatewayMacBaseline: '00:11:22:33:44:55',
        currentGatewayMac: '00:11:22:33:44:55',
        wifiSsidAccess: AccessState.granted,
        firstSeenAt: now,
        lastSeenAt: now,
      ),
    ],
    lastError: lastError,
  );
}

void main() {
  test('inspectCustomIpv4Cidr enforces bounds and external detection', () {
    expect(inspectCustomIpv4Cidr('fe80::/64', '192.168.10.0/24').valid, isFalse);
    expect(inspectCustomIpv4Cidr('127.0.0.0/24', '192.168.10.0/24').valid, isFalse);
    expect(inspectCustomIpv4Cidr('10.0.0.0/8', '192.168.10.0/24').valid, isFalse);
    final ext = inspectCustomIpv4Cidr('198.51.100.0/24', '192.168.10.0/24');
    expect(ext.valid, isTrue);
    expect(ext.isExternal, isTrue);
    final local = inspectCustomIpv4Cidr('192.168.10.128/26', '192.168.10.0/24');
    expect(local.valid, isTrue);
    expect(local.isExternal, isFalse);
    expect(local.estimatedHosts, 62);
  });

  test('formatUserFriendlyEngineError never leaks raw Dart exception class names', () {
    final msg = formatUserFriendlyEngineError(
      const ScanApprovalRequiredException('explicit_approval_required: subnet is larger than /24'),
    );
    expect(msg, isNot(contains('ScanApprovalRequiredException')));
    expect(msg, contains('/24'));
    final hr = formatUserFriendlyEngineError(
      const ScanHighRiskConfirmationRequiredException('high_risk_confirmation_required'),
    );
    expect(hr, isNot(contains('Exception')));
    expect(hr, contains('risk'));

    final rawTimeout = formatUserFriendlyEngineError(
      const EngineApiException(
        'The request took longer than 0:00:15.000000 to receive data. try raising RequestOptions.receiveTimeout',
      ),
    );
    expect(rawTimeout, isNot(contains('RequestOptions.receiveTimeout')));
    expect(rawTimeout, contains('yanıt vermedi'));
  });

  testWidgets('Flexible scan dialog shows 5 modes, 3 rates, staged /22 & /20 high-risk approvals, and hides raw exception names',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ctrl = _CapturingController(
      _largeSubnetState(
        '10.20.0.0/20',
        '10.20.0.1',
        lastError: const ScanApprovalRequiredException('explicit_approval_required'),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineControllerProvider.overrideWith(() => ctrl),
          engineLocationProvider.overrideWithValue(
            const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: createNetPulseRouter(initialLocation: '/'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Raw exception name MUST NOT appear anywhere on Overview!
    expect(find.textContaining('ScanApprovalRequiredException'), findsNothing);
    expect(find.textContaining('açık onay gerekiyor'), findsOneWidget);

    await tester.tap(find.text('Gelişmiş Tarama Seçenekleri'));
    await tester.pumpAndSettle();

    // All 5 modes + 3 rate profiles render
    expect(find.textContaining('passive_only'), findsOneWidget);
    expect(find.textContaining('own_24'), findsOneWidget);
    expect(find.textContaining('sample'), findsOneWidget);
    expect(find.textContaining('full'), findsOneWidget);
    expect(find.textContaining('custom_cidr'), findsOneWidget);
    expect(find.text('Nazik (gentle)'), findsOneWidget);
    expect(find.text('Dengeli (balanced)'), findsOneWidget);
    expect(find.text('Hızlı LAN (fast_lan)'), findsOneWidget);

    // Start Scan button stays clickable on /20 and pops up focused authorization dialog on tap.
    FilledButton startBtn() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Taramayı Başlat'),
        );
    expect(startBtn().onPressed, isNotNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Taramayı Başlat'));
    await tester.pumpAndSettle();
    expect(find.text('Ağ Yetkisi Onayı Gerekli'), findsOneWidget);
    await tester.tap(find.text('Vazgeç').last);
    await tester.pumpAndSettle();

    // Switch to full on /20 -> high-risk NAC/IDS warning band + popup confirmation on start!
    await tester.tap(find.textContaining('Kademeli Tam Alt Ağ (full)'));
    await tester.pumpAndSettle();
    expect(find.text('Yüksek Yük / Geniş Ağ Uyarısı'), findsOneWidget);
    expect(find.textContaining('NAC/IDS'), findsWidgets);
    expect(startBtn().onPressed, isNotNull);

    // Switch to custom_cidr with external CIDR -> external switch defaults OFF
    await tester.tap(find.textContaining('Özel IPv4 CIDR (custom_cidr)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Özel IPv4 CIDR aralığı (ör. 192.168.10.0/24)'),
      '198.51.100.0/24',
    );
    await tester.pumpAndSettle();
    final extSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Dış / yerel-dışı hedefe izin ver (explicit_external_target)'),
    );
    expect(extSwitch.value, isFalse);
  });
}
