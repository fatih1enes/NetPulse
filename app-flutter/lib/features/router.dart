import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:netpulse_app/features/camera_audit/camera_audit_screen.dart';
import 'package:netpulse_app/features/capabilities/capabilities_screen.dart';
import 'package:netpulse_app/features/diagnostics/diagnostics_screen.dart';
import 'package:netpulse_app/features/devices/device_detail_screen.dart';
import 'package:netpulse_app/features/devices/devices_screen.dart';
import 'package:netpulse_app/features/events/events_screen.dart';
import 'package:netpulse_app/features/networks/networks_screen.dart';
import 'package:netpulse_app/features/overview/overview_screen.dart';
import 'package:netpulse_app/features/shell/app_shell.dart';

GoRouter createNetPulseRouter({String initialLocation = '/'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const OverviewScreen(),
          ),
          GoRoute(
            path: '/networks',
            builder: (context, state) => const NetworksScreen(),
          ),
          GoRoute(
            path: '/devices',
            builder: (context, state) => const DevicesScreen(),
          ),
          GoRoute(
            path: '/devices/:id',
            builder: (context, state) => DeviceDetailScreen(
              deviceId: state.pathParameters['id']!,
            ),
          ),
          GoRoute(
            path: '/events',
            builder: (context, state) => const EventsScreen(),
          ),
          GoRoute(
            path: '/camera-audit',
            builder: (context, state) => const CameraAuditScreen(),
          ),
          GoRoute(
            path: '/diagnostics',
            builder: (context, state) => const DiagnosticsScreen(),
          ),
          GoRoute(
            path: '/capabilities',
            builder: (context, state) => const CapabilitiesScreen(),
          ),
        ],
      ),
    ],
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = createNetPulseRouter();
  ref.onDispose(router.dispose);
  return router;
});
