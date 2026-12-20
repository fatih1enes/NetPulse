import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/access_state.dart';

class _NavItem {
  const _NavItem(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

const List<_NavItem> _navItems = <_NavItem>[
  _NavItem('/', 'Genel Bakış', Icons.dashboard_outlined),
  _NavItem('/networks', 'Ağlar', Icons.router_outlined),
  _NavItem('/devices', 'Cihazlar', Icons.devices_outlined),
  _NavItem('/events', 'Olaylar', Icons.notifications_outlined),
  _NavItem('/camera-audit', 'Kamera', Icons.videocam_outlined),
  _NavItem('/diagnostics', 'Teşhis', Icons.troubleshoot_outlined),
  _NavItem('/capabilities', 'Ayarlar', Icons.tune_outlined),
];

/// Desktop shell with left NavigationRail and live status bar.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  int _selectedIndex(String location) {
    if (location == '/') return 0;
    for (var i = 1; i < _navItems.length; i++) {
      if (location.startsWith(_navItems[i].path)) {
        return i;
      }
    }
    return 0;
  }

  String _connLabel(EngineConnectionState st) {
    switch (st) {
      case EngineConnectionState.disconnected:
        return 'Bağlı değil';
      case EngineConnectionState.starting:
        return 'Başlatılıyor';
      case EngineConnectionState.connected:
        return 'Canlı (SSE)';
      case EngineConnectionState.resyncing:
        return 'Yeniden eşitleniyor';
      case EngineConnectionState.error:
        return 'Hata';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(engineControllerProvider);
    final location = GoRouterState.of(context).uri.path;
    final idx = _selectedIndex(location);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('NetPulse'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Chip(
              avatar: Icon(
                state.connectionState == EngineConnectionState.connected
                    ? Icons.circle
                    : Icons.circle_outlined,
                size: 12,
                color: state.connectionState == EngineConnectionState.connected
                    ? Colors.green
                    : state.connectionState == EngineConnectionState.error
                        ? scheme.error
                        : scheme.onSurfaceVariant,
              ),
              label: Text(
                '${_connLabel(state.connectionState)} · seq ${state.lastEventSeq}',
              ),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: idx,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) => context.go(_navItems[i].path),
            destinations: [
              for (final item in _navItems)
                NavigationRailDestination(
                  icon: Icon(item.icon),
                  label: Text(item.label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.capabilities?.wifiSsidAccess == AccessState.denied)
                    const WifiDeniedBanner(),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.centerLeft,
        child: Text(
          'Sidecar: ${_connLabel(state.connectionState)}'
          '${state.port != null ? ' (127.0.0.1:${state.port})' : ''}'
          ' · snapshot_seq: ${state.snapshotSeq}'
          '${state.resyncCount > 0 ? ' · resync: ${state.resyncCount}' : ''}',
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ),
    );
  }
}
