import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/core/preferences_file.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/router.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';

void main() {
  runApp(
    ProviderScope(
      overrides: [
        appPreferencesStoreProvider
            .overrideWithValue(FileAppPreferencesStore.forCurrentUser()),
      ],
      child: const NetPulseApp(),
    ),
  );
}

class NetPulseApp extends ConsumerStatefulWidget {
  const NetPulseApp({super.key});

  @override
  ConsumerState<NetPulseApp> createState() => _NetPulseAppState();
}

class _NetPulseAppState extends ConsumerState<NetPulseApp> {
  bool _autoStartAttempted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _autoStartAttempted) return;
      _autoStartAttempted = true;
      final loc = ref.read(engineLocationProvider);
      final state = ref.read(engineControllerProvider);
      if (loc.found &&
          loc.path != null &&
          state.connectionState == EngineConnectionState.disconnected) {
        unawaited(
          ref
              .read(engineControllerProvider.notifier)
              .startSidecar(executablePath: loc.path!)
              .catchError((Object _) {}),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final prefs = ref.watch(appPreferencesProvider);
    const seed = Color(0xFF0E7490);
    return MaterialApp.router(
      title: 'NetPulse',
      themeMode: prefs.themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      locale: prefs.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (deviceLocale, _) =>
          prefs.locale ?? resolveNetPulseLocale(deviceLocale),
      routerConfig: router,
    );
  }
}
