import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/generated/default_client/models/event_severity.dart';
import 'package:netpulse_app/generated/default_client/models/event_type.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

/// Formats a timestamp in the user's local timezone as `YYYY-MM-DD HH:mm:ss`.
String formatLocalEventTime(DateTime timestamp) {
  final local = timestamp.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

/// Returns a concise Turkish label for an event type while raw `event_type` remains visible.
String eventTypeLabelTr(EventType type) {
  switch (type) {
    case EventType.deviceJoined:
      return 'Cihaz ağa katıldı';
    case EventType.deviceLeft:
      return 'Cihaz çevrimdışı oldu';
    case EventType.ipChanged:
      return 'Cihaz IP adresi değişti';
    case EventType.newUnknownDevice:
      return 'Yeni bilinmeyen cihaz görüldü';
    case EventType.gatewayMacChanged:
      return 'Ağ geçidi MAC adresi değişti';
    case EventType.macConflict:
      return 'MAC çakışması tespit edildi';
    case EventType.cameraDeviceDetected:
      return 'Olası kamera cihazı tespit edildi';
    case EventType.monitorSuspended:
      return 'İzleme askıya alındı';
    case EventType.networkReconnected:
      return 'Ağ bağlantısı yeniden kuruldu';
    case EventType.resyncRequired:
      return 'Olay akışı yeniden eşitleme gerekiyor';
  }
}

class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(engineControllerProvider);
    final events = state.events.reversed.toList(growable: false);
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Olay Merkezi', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Align(
          alignment: Alignment.centerLeft,
          child: SectionGuide(content: kGuideEvents),
        ),
        const SizedBox(height: 8),
        if (state.connectionState == EngineConnectionState.resyncing)
          Card(
            color: scheme.secondaryContainer,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Olay akışı yeniden eşitleniyor (resync_required / 410 Gone)...'),
            ),
          ),
        if (state.connectionState == EngineConnectionState.error)
          Card(
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Akış bağlantısı hatası: ${state.lastError ?? 'bilinmeyen hata'}'),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: events.isEmpty
              ? const Card(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Henüz olay alınmadı.'),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: events.length,
                  itemBuilder: (context, index) {
                    final ev = events[index];
                    final isLowConfGateway =
                        ev.eventType == EventType.gatewayMacChanged &&
                            ev.details['identity_confidence'] == 'low';
                    final isCamera =
                        ev.eventType == EventType.cameraDeviceDetected;
                    final trLabel = eventTypeLabelTr(ev.eventType);
                    return Card(
                      child: ListTile(
                        leading: Chip(
                          backgroundColor: ev.severity == EventSeverity.critical
                              ? scheme.errorContainer
                              : ev.severity == EventSeverity.warning
                                  ? scheme.tertiaryContainer
                                  : scheme.surfaceContainerHighest,
                          label: Text(ev.severity.toJson()),
                        ),
                        title: Text('[#${ev.seq}] $trLabel'),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${formatLocalEventTime(ev.observedAt)} · ${ev.eventType.toJson()} · ağ: ${ev.networkId}',
                            ),
                            if (isLowConfGateway)
                              const Text(
                                'Düşük kimlik güveni: Yeni ağ mı, modem mi değişti? Tek başına kritik saldırı göstergesi değildir.',
                              ),
                          ],
                        ),
                        trailing: isCamera
                            ? TextButton(
                                onPressed: () => context.go('/camera-audit'),
                                child: const Text('Bulgulara Git'),
                              )
                            : null,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
