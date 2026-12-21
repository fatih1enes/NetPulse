import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/core/engine_locator.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/devices/device_utils.dart';
import 'package:netpulse_app/features/router.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_address.dart';
import 'package:netpulse_app/generated/default_client/models/device_address_family.dart';
import 'package:netpulse_app/generated/default_client/models/device_address_scope.dart';
import 'package:netpulse_app/generated/default_client/models/device_classification.dart';
import 'package:netpulse_app/generated/default_client/models/device_classification_category.dart';
import 'package:netpulse_app/generated/default_client/models/device_identity.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/mac_source.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
import 'package:netpulse_app/main.dart';

class _StubController extends EngineController {
  _StubController(this._initial);
  final EngineState _initial;
  @override
  EngineState build() => _initial;
}

Device _mkDevice({
  required String id,
  required String ip,
  String? mac,
  String? customName,
  String? hostname,
  DeviceClassificationCategory category = DeviceClassificationCategory.unknown,
}) {
  return Device(
    deviceId: id,
    mergedInto: null,
    trustState: TrustState.unknown,
    customName: customName,
    addresses: [
      DeviceAddress(
        ip: ip,
        family: ip.contains(':')
            ? DeviceAddressFamily.ipv6
            : DeviceAddressFamily.ipv4,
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
      category: category,
      heuristicScore: 0,
      calibratedConfidence: null,
      evidence: const [],
    ),
    services: const [],
    openPorts: const [],
    latestMeasurement: null,
    status: DeviceStatus.online,
    firstSeenAt: DateTime.utc(2026, 12, 20),
    lastSeenAt: DateTime.utc(2026, 12, 20),
  );
}

void main() {
  test('compareIpNumeric sorts IPv4 numerically before IPv6', () {
    final ips = ['192.168.1.10', 'fe80::1', '192.168.1.2', '10.0.0.5', '192.168.1.100'];
    ips.sort(compareIpNumeric);
    expect(ips, ['10.0.0.5', '192.168.1.2', '192.168.1.10', '192.168.1.100', 'fe80::1']);
  });

  test('escapeCsvCell neutralizes spreadsheet formula injection and follows RFC 4180', () {
    expect(escapeCsvCell('=CMD("calc")'), '"\'=CMD(""calc"")"');
    expect(escapeCsvCell('+123'), "'+123");
    expect(escapeCsvCell('-sum(A1:A2)'), "'-sum(A1:A2)");
    expect(escapeCsvCell('@evil'), "'@evil");
    expect(escapeCsvCell('\tpayload'), "'\tpayload");
    expect(escapeCsvCell('\rpayload'), '"\'\rpayload"');
    expect(escapeCsvCell('plain, "quoted"'), '"plain, ""quoted"""');

    final csv = buildDevicesCsv([
      _mkDevice(
        id: 'dev-1',
        ip: '192.168.1.2',
        mac: 'AA:BB:CC:11:22:33',
        customName: '=HYPERLINK("http://evil")',
      ),
    ]);
    expect(csv, contains('"\'=HYPERLINK(""http://evil"")"'));
    expect(csv, endsWith('\r\n'));
  });

  testWidgets('EN/TR locale switch and Dark Mode toggle update NetPulseApp cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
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
          const EngineLocationResult(found: false),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NetPulseApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Switch explicitly to English + Dark Mode.
    container.read(appPreferencesProvider.notifier).setLocale(const Locale('en'));
    container.read(appPreferencesProvider.notifier).setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();

    expect(find.text('Overview'), findsWidgets);
    expect(find.text('Connected (Event stream)'), findsOneWidget);
    final appWidget = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(appWidget.themeMode, ThemeMode.dark);

    // Switch to Turkish.
    container.read(appPreferencesProvider.notifier).setLocale(const Locale('tr'));
    await tester.pumpAndSettle();
    expect(find.text('Genel Bakış'), findsWidgets);
    expect(find.text('Bağlı (Olay akışı)'), findsOneWidget);
  });

  testWidgets('DevicesScreen sorts IPv4 numerically and shows CSV privacy dialog',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dev10 = _mkDevice(
      id: '11111111-1111-4111-8111-111111111110',
      ip: '192.168.1.10',
      mac: 'AA:BB:CC:11:22:10',
      hostname: 'Host-10',
      category: DeviceClassificationCategory.computer,
    );
    final dev2 = _mkDevice(
      id: '11111111-1111-4111-8111-111111111102',
      ip: '192.168.1.2',
      mac: 'AA:BB:CC:11:22:02',
      hostname: 'Host-2',
      category: DeviceClassificationCategory.routerGateway,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineControllerProvider.overrideWith(
            () => _StubController(
              EngineState(
                connectionState: EngineConnectionState.connected,
                devices: [dev10, dev2],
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

    // Verify Host-2 (192.168.1.2) appears strictly above Host-10 (192.168.1.10).
    final y2 = tester.getTopLeft(find.text('Host-2')).dy;
    final y10 = tester.getTopLeft(find.text('Host-10')).dy;
    expect(y2, lessThan(y10));

    // Open CSV export dialog and verify privacy warning.
    await tester.tap(find.text('Export CSV'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sensitive local IP and MAC'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets('DeviceDetail quick actions navigate to Diagnostics with pre-filled IP',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dev = _mkDevice(
      id: '22222222-2222-4222-8222-222222222222',
      ip: '192.168.1.55',
      mac: 'AA:BB:CC:44:55:66',
      hostname: 'Cam-Side',
      category: DeviceClassificationCategory.networkCamera,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineControllerProvider.overrideWith(
            () => _StubController(
              EngineState(
                connectionState: EngineConnectionState.connected,
                devices: [dev],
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
          routerConfig: createNetPulseRouter(
            initialLocation: '/devices/${dev.deviceId}',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Quick Diagnostics'), findsOneWidget);
    expect(find.text('Port Scan'), findsOneWidget);
    expect(find.text('Camera Audit'), findsOneWidget);
    expect(find.text('Wake-on-LAN'), findsOneWidget);

    await tester.tap(find.text('Ping'));
    await tester.pumpAndSettle();

    // Arrived on Diagnostics with IP pre-filled.
    expect(find.text('192.168.1.55'), findsOneWidget);
  });
}
