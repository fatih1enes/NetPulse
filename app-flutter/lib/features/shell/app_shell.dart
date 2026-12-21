import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/access_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

class _NavItem {
  const _NavItem(this.path, this.icon);

  final String path;
  final IconData icon;
}

const List<_NavItem> _navItems = <_NavItem>[
  _NavItem('/', Icons.dashboard_outlined),
  _NavItem('/networks', Icons.router_outlined),
  _NavItem('/devices', Icons.devices_outlined),
  _NavItem('/events', Icons.notifications_outlined),
  _NavItem('/camera-audit', Icons.videocam_outlined),
  _NavItem('/diagnostics', Icons.troubleshoot_outlined),
  _NavItem('/capabilities', Icons.tune_outlined),
];

/// Desktop shell with left NavigationRail, quick theme/language switchers, and status bar.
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

  String _navLabel(AppLocalizations l10n, String path) {
    return switch (path) {
      '/' => l10n.navOverview,
      '/networks' => l10n.navNetworks,
      '/devices' => l10n.navDevices,
      '/events' => l10n.navEvents,
      '/camera-audit' => l10n.navCameraAudit,
      '/diagnostics' => l10n.navDiagnostics,
      '/capabilities' => l10n.navSettings,
      _ => l10n.navOverview,
    };
  }

  String _connLabel(AppLocalizations l10n, EngineConnectionState st) {
    return switch (st) {
      EngineConnectionState.disconnected => l10n.connDisconnected,
      EngineConnectionState.starting => l10n.connStarting,
      EngineConnectionState.connected => l10n.connConnected,
      EngineConnectionState.resyncing => l10n.connResyncing,
      EngineConnectionState.error => l10n.connError,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(engineControllerProvider);
    final prefs = ref.watch(appPreferencesProvider);
    final prefsCtrl = ref.read(appPreferencesProvider.notifier);
    final location = GoRouterState.of(context).uri.path;
    final idx = _selectedIndex(location);
    final scheme = Theme.of(context).colorScheme;
    final connText = _connLabel(l10n, state.connectionState);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          PopupMenuButton<ThemeMode>(
            tooltip: l10n.themeTooltip,
            icon: Icon(
              switch (prefs.themeMode) {
                ThemeMode.light => Icons.light_mode_outlined,
                ThemeMode.dark => Icons.dark_mode_outlined,
                ThemeMode.system => Icons.brightness_auto_outlined,
              },
            ),
            onSelected: prefsCtrl.setThemeMode,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: ThemeMode.system,
                child: Text(l10n.themeSystem),
              ),
              PopupMenuItem(
                value: ThemeMode.light,
                child: Text(l10n.themeLight),
              ),
              PopupMenuItem(
                value: ThemeMode.dark,
                child: Text(l10n.themeDark),
              ),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: l10n.languageTooltip,
            icon: const Icon(Icons.translate_outlined),
            onSelected: (code) {
              if (code == 'system') {
                prefsCtrl.setLocale(null);
              } else {
                prefsCtrl.setLocale(Locale(code));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'system',
                child: Text(l10n.langSystem),
              ),
              PopupMenuItem(
                value: 'tr',
                child: Text(l10n.langTurkish),
              ),
              PopupMenuItem(
                value: 'en',
                child: Text(l10n.langEnglish),
              ),
            ],
          ),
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
              label: Text(connText),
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
                  label: Text(_navLabel(l10n, item.path)),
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
          [
            l10n.statusBarEngine(connText),
            if (state.events.isNotEmpty)
              l10n.statusBarEventsCount(state.events.length),
            if (state.resyncCount > 0)
              l10n.statusBarResyncCount(state.resyncCount),
          ].join(' · '),
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ),
    );
  }
}
