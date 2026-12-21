import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/router.dart';

void main() {
  runApp(const ProviderScope(child: NetPulseApp()));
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
    return MaterialApp.router(
      title: 'NetPulse',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E7490)),
        useMaterial3: true,
      ),
      routerConfig: router,
    );
  }
}
