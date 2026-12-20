import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/features/router.dart';

void main() {
  runApp(const ProviderScope(child: NetPulseApp()));
}

class NetPulseApp extends ConsumerWidget {
  const NetPulseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
