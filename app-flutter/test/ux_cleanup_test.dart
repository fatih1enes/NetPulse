import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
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
import 'package:netpulse_app/generated/default_client/models/health_status.dart';
import 'package:netpulse_app/generated/default_client/models/health_status_status.dart';
import 'package:netpulse_app/generated/default_client/models/mac_source.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_connection_type.dart';
import 'package:netpulse_app/generated/default_client/models/network_profile_identity_confidence.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

class _StubController extends EngineController {
  _StubController(this._initial);
  final EngineState _initial;
  @override
  EngineState build() => _initial;
}

Device _mkUxDevice({
  required String id,
  required String ip,
  required String mac,
  String? vendor,
  String? customName,
  String? hostname,
  DeviceStatus status = DeviceStatus.online,
  TrustState trustState = TrustState.unknown,
}) {
  return Device(
    deviceId: id,
    mergedInto: null,
    trustState: trustState,
    customName: customName,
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
      hostname: hostname,
      vendor: vendor,
      mdnsName: null,
      ssdpFriendlyName: null,
      onvifModel: null,
      uuidUdn: null,
    ),
    classification: DeviceClassification(
      ruleVersion: 'v0',
      category: DeviceClassificationCategory.unknown,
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

NetworkProfile _mkNetwork(String id, String subnet) {
  return NetworkProfile(
    networkId: id,
    connectionType: NetworkProfileConnectionType.wifi,
    ssidHmac: null,
    identityConfidence: NetworkProfileIdentityConfidence.high,
    interfaceGuid: null,
    subnet: subnet,
    gatewayIp: null,
    gatewayIpv6: null,
    approvedGatewayMacBaseline: null,
    currentGatewayMac: null,
    wifiSsidAccess: AccessState.granted,
    firstSeenAt: DateTime.utc(2026, 12, 20),
    lastSeenAt: DateTime.utc(2026, 12, 20),
  );
}

void main() {
  testWidgets(
      'DevicesScreen shows counted chips, Private-address device, Possible network gear, and dismissible >5 banner (TR)',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final gear = _mkUxDevice(
      id: '44444444-4444-4444-8444-444444444400',
      ip: '192.0.2.1',
      mac: '00:11:22:33:44:01',
      vendor: 'Ubiquiti Networks',
    );
    final privates = List.generate(
      6,
      (i) => _mkUxDevice(
        id: '44444444-4444-4444-8444-44444444441$i',
        ip: '192.0.2.${20 + i}',
        mac: '02:AA:BB:CC:DD:1$i',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineControllerProvider.overrideWith(
            () => _StubController(
              EngineState(
                connectionState: EngineConnectionState.connected,
                devices: [gear, ...privates],
              ),
            ),
          ),
          engineLocationProvider.overrideWithValue(
            const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: createNetPulseRouter(initialLocation: '/devices'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, 'Tümü (7)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Markalı (1)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Gizli adresli (6)'), findsOneWidget);
    expect(find.text('Ağ ekipmanı adayı'), findsOneWidget);
    expect(find.text('Gizli adresli cihaz'), findsWidgets);

    // Dismissible >5 private-address helper banner appears and closes cleanly.
    final bannerText = find.textContaining('son 4 karakterini aramaya yazın');
    expect(bannerText, findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(bannerText, findsNothing);
  });

  testWidgets('DevicesScreen renders EN labels for private-address and network gear',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final gear = _mkUxDevice(
      id: '55555555-5555-4555-8555-555555555500',
      ip: '192.0.2.1',
      mac: '00:11:22:33:44:02',
      vendor: 'Cisco Systems',
    );
    final priv = _mkUxDevice(
      id: '55555555-5555-4555-8555-555555555501',
      ip: '192.0.2.15',
      mac: '06:AA:BB:CC:DD:01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineControllerProvider.overrideWith(
            () => _StubController(
              EngineState(
                connectionState: EngineConnectionState.connected,
                devices: [gear, priv],
              ),
            ),
          ),
          engineLocationProvider.overrideWithValue(
            const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: createNetPulseRouter(initialLocation: '/devices'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, 'All (2)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Branded (1)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Private-address (1)'), findsOneWidget);
    expect(find.text('Possible network gear'), findsOneWidget);
    expect(find.text('Private-address device'), findsOneWidget);
  });

  testWidgets('CapabilitiesScreen shows Theme selector and Data & Privacy cleanup/reset dialogs',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        engineControllerProvider.overrideWith(
          () => _StubController(
            const EngineState(connectionState: EngineConnectionState.connected),
          ),
        ),
        engineLocationProvider.overrideWithValue(
          const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: createNetPulseRouter(initialLocation: '/capabilities'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Theme selector (System / Light / Dark) updates preference directly.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Dark'));
    await tester.pumpAndSettle();
    expect(container.read(appPreferencesProvider).themeMode, ThemeMode.dark);
    await tester.tap(find.widgetWithText(ChoiceChip, 'System'));
    await tester.pumpAndSettle();
    expect(container.read(appPreferencesProvider).themeMode, ThemeMode.system);

    // Cleanup section buttons exist and open clear confirmation dialogs.
    expect(find.text('Data & Privacy Cleanup'), findsOneWidget);
    expect(find.text('Clean older than 7 days'), findsOneWidget);
    expect(find.text('Verileri Temizle'), findsOneWidget);

    await tester.ensureVisible(find.text('Remove stale unknown devices'));
    await tester.tap(find.text('Remove stale unknown devices'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Stale / Offline Unknown Devices'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Start Fresh (Reset All Data)'));
    await tester.tap(find.text('Start Fresh (Reset All Data)'));
    await tester.pumpAndSettle();
    expect(find.text('Reset All Scan Data'), findsOneWidget);
    expect(find.text('Also delete local backup (.db) files'), findsOneWidget);
    expect(find.text('Also delete local export (.json / .csv) files'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('NetworksScreen opens delete confirmation with active-network warning',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final net = _mkNetwork('net-active-1', '192.0.2.0/24');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineControllerProvider.overrideWith(
            () => _StubController(
              EngineState(
                connectionState: EngineConnectionState.connected,
                health: HealthStatus(
                  status: HealthStatusStatus.ok,
                  engineVersion: '1.0.0',
                  currentNetworkId: net.networkId,
                  latestSeq: 0,
                ),
                networks: [net],
              ),
            ),
          ),
          engineLocationProvider.overrideWithValue(
            const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: createNetPulseRouter(initialLocation: '/networks'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete Network'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Network Profile'), findsOneWidget);
    expect(find.textContaining('currently active network profile'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('DeviceDetailScreen offers Delete Device dialog only for non-known devices',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final unk = _mkUxDevice(
      id: '66666666-6666-4666-8666-666666666601',
      ip: '192.0.2.33',
      mac: '02:11:22:33:44:33',
      trustState: TrustState.unknown,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineControllerProvider.overrideWith(
            () => _StubController(
              EngineState(
                connectionState: EngineConnectionState.connected,
                devices: [unk],
              ),
            ),
          ),
          engineLocationProvider.overrideWithValue(
            const EngineLocationResult(found: true, path: 'C:\\np\\netpulse-engine.exe'),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: createNetPulseRouter(initialLocation: '/devices/${unk.deviceId}'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Delete Device'));
    await tester.tap(find.text('Delete Device'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Known devices are protected'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
