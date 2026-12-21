import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/event_envelope.dart';
import 'package:netpulse_app/generated/default_client/models/event_severity.dart';
import 'package:netpulse_app/generated/default_client/models/event_type.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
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

/// Builds a compact IP / MAC / vendor summary for `new_unknown_device` (or bulk discovery).
String formatEventDeviceSummary(EventEnvelope ev, Map<String, Device> devicesById) {
  if (ev.eventType == EventType.deviceJoined &&
      ev.details['bulk_initial_discovery'] == true) {
    final cnt = ev.details['new_device_count'];
    return 'İlk / toplu keşifte $cnt yeni cihaz bulundu';
  }
  final dev = ev.deviceId != null ? devicesById[ev.deviceId!] : null;
  final primaryAddr =
      dev != null && dev.addresses.isNotEmpty ? dev.addresses.first : null;
  final ip = (ev.details['ip'] as String?) ?? primaryAddr?.ip;
  final mac = (ev.details['mac'] as String?) ?? primaryAddr?.mac;
  final vendor = (ev.details['vendor'] as String?) ?? dev?.identity.vendor;
  final isLaa = (ev.details['randomized_mac'] as bool?) ??
      isLocallyAdministeredOrMulticastMac(mac);

  final parts = <String>[
    if (ip != null && ip.isNotEmpty) ip,
    if (vendor != null && vendor.isNotEmpty)
      vendor
    else if (isLaa)
      'Rastgele/LAA MAC'
    else if (mac != null && mac.isNotEmpty)
      mac,
  ];
  return parts.join(' · ');
}

sealed class _EventListItem {}

class _SingleEventItem extends _EventListItem {
  _SingleEventItem(this.event);
  final EventEnvelope event;
}

class _GroupedNewUnknownItem extends _EventListItem {
  _GroupedNewUnknownItem(this.events);
  final List<EventEnvelope> events;
}

List<_EventListItem> _groupEvents(List<EventEnvelope> reversedEvents) {
  final out = <_EventListItem>[];
  var i = 0;
  while (i < reversedEvents.length) {
    final head = reversedEvents[i];
    if (head.eventType != EventType.newUnknownDevice) {
      out.add(_SingleEventItem(head));
      i++;
      continue;
    }
    final batch = <EventEnvelope>[head];
    var j = i + 1;
    while (j < reversedEvents.length) {
      final nxt = reversedEvents[j];
      if (nxt.eventType == EventType.newUnknownDevice &&
          nxt.networkId == head.networkId &&
          head.observedAt.difference(nxt.observedAt).abs().inSeconds <= 5) {
        batch.add(nxt);
        j++;
      } else {
        break;
      }
    }
    if (batch.length >= 3) {
      out.add(_GroupedNewUnknownItem(batch));
    } else {
      for (final e in batch) {
        out.add(_SingleEventItem(e));
      }
    }
    i = j;
  }
  return out;
}

class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(engineControllerProvider);
    final events = state.events.reversed.toList(growable: false);
    final devicesById = {for (final d in state.devices) d.deviceId: d};
    final items = _groupEvents(events);
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.eventsTitle, style: Theme.of(context).textTheme.headlineSmall),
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
          child: items.isEmpty
              ? Card(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(l10n.eventsEmpty),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    if (item is _GroupedNewUnknownItem) {
                      final first = item.events.first;
                      return Card(
                        child: ExpansionTile(
                          leading: Chip(
                            backgroundColor: scheme.tertiaryContainer,
                            label: Text(first.severity.toJson()),
                          ),
                          title: Text(
                            '[#${item.events.last.seq}..#${first.seq}] '
                            'Yeni bilinmeyen cihaz görüldü (${item.events.length} cihaz)',
                          ),
                          subtitle: Text(
                            '${formatLocalEventTime(first.observedAt)} · new_unknown_device · ağ: ${first.networkId}',
                          ),
                          children: [
                            for (final ev in item.events)
                              ListTile(
                                dense: true,
                                title: Text(
                                  '[#${ev.seq}] ${formatEventDeviceSummary(ev, devicesById).isEmpty ? (ev.deviceId ?? 'Bilinmeyen cihaz') : formatEventDeviceSummary(ev, devicesById)}',
                                ),
                                subtitle: Text(formatLocalEventTime(ev.observedAt)),
                              ),
                          ],
                        ),
                      );
                    }

                    final ev = (item as _SingleEventItem).event;
                    final isLowConfGateway =
                        ev.eventType == EventType.gatewayMacChanged &&
                            ev.details['identity_confidence'] == 'low';
                    final isCamera =
                        ev.eventType == EventType.cameraDeviceDetected;
                    final trLabel = eventTypeLabelTr(ev.eventType);
                    final devSummary = formatEventDeviceSummary(ev, devicesById);
                    final titleText = devSummary.isNotEmpty
                        ? '[#${ev.seq}] $trLabel — $devSummary'
                        : '[#${ev.seq}] $trLabel';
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
                        title: Text(titleText),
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
