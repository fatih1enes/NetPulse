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

/// Returns a localized concise label for an event type while raw `event_type` remains visible.
String eventTypeLabel(AppLocalizations l10n, EventType type) {
  final isEn = l10n.localeName.startsWith('en');
  switch (type) {
    case EventType.deviceJoined:
      return isEn ? 'Device joined network' : 'Cihaz ağa katıldı';
    case EventType.deviceLeft:
      return isEn ? 'Device went offline' : 'Cihaz çevrimdışı oldu';
    case EventType.ipChanged:
      return isEn ? 'Device IP address changed' : 'Cihaz IP adresi değişti';
    case EventType.newUnknownDevice:
      return isEn ? 'New unknown device seen' : 'Yeni bilinmeyen cihaz görüldü';
    case EventType.gatewayMacChanged:
      return isEn ? 'Gateway MAC address changed' : 'Ağ geçidi MAC adresi değişti';
    case EventType.macConflict:
      return isEn ? 'MAC conflict detected' : 'MAC çakışması tespit edildi';
    case EventType.cameraDeviceDetected:
      return isEn ? 'Possible camera device detected' : 'Olası kamera cihazı tespit edildi';
    case EventType.monitorSuspended:
      return isEn ? 'Monitoring suspended' : 'İzleme askıya alındı';
    case EventType.networkReconnected:
      return isEn ? 'Network reconnected' : 'Ağ bağlantısı yeniden kuruldu';
    case EventType.resyncRequired:
      return isEn ? 'Event stream resync required' : 'Olay akışı yeniden eşitleme gerekiyor';
  }
}

/// Backward-compatible Turkish label helper used by existing unit tests.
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
String formatEventDeviceSummary(
  EventEnvelope ev,
  Map<String, Device> devicesById, {
  AppLocalizations? l10n,
}) {
  final isEn = l10n?.localeName.startsWith('en') ?? false;
  if (ev.eventType == EventType.deviceJoined &&
      ev.details['bulk_initial_discovery'] == true) {
    final cnt = ev.details['new_device_count'];
    return isEn
        ? '$cnt new devices found in initial/bulk discovery'
        : 'İlk / toplu keşifte $cnt yeni cihaz bulundu';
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
      (isEn ? 'Random / LAA MAC' : 'Rastgele/LAA MAC')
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
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(l10n.eventsResyncingBanner),
            ),
          ),
        if (state.connectionState == EngineConnectionState.error)
          Card(
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                l10n.eventsStreamError('${state.lastError ?? l10n.statusUnknown}'),
              ),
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
                            '${eventTypeLabel(l10n, EventType.newUnknownDevice)} '
                            '(${item.events.length}${l10n.localeName.startsWith('en') ? '' : ' cihaz'})',
                          ),
                          subtitle: Text(
                            '${formatLocalEventTime(first.observedAt)} · new_unknown_device · ${l10n.eventsNetworkLabel(first.networkId)}',
                          ),
                          children: [
                            for (final ev in item.events)
                              ListTile(
                                dense: true,
                                title: Text(
                                  '[#${ev.seq}] ${formatEventDeviceSummary(ev, devicesById, l10n: l10n).isEmpty ? (ev.deviceId ?? l10n.eventsUnknownDevice) : formatEventDeviceSummary(ev, devicesById, l10n: l10n)}',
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
                    final evLabel = eventTypeLabel(l10n, ev.eventType);
                    final devSummary =
                        formatEventDeviceSummary(ev, devicesById, l10n: l10n);
                    final titleText = devSummary.isNotEmpty
                        ? '[#${ev.seq}] $evLabel — $devSummary'
                        : '[#${ev.seq}] $evLabel';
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
                              '${formatLocalEventTime(ev.observedAt)} · ${ev.eventType.toJson()} · ${l10n.eventsNetworkLabel(ev.networkId)}',
                            ),
                            if (isLowConfGateway)
                              Text(l10n.eventsLowConfGateway),
                          ],
                        ),
                        trailing: isCamera
                            ? TextButton(
                                onPressed: () => context.go('/camera-audit'),
                                child: Text(l10n.eventsGoToFindings),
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
