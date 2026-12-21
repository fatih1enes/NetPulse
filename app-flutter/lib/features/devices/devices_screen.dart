import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  String _search = '';
  DeviceStatus? _statusFilter;
  TrustState? _trustFilter;
  bool _showTombstones = false;
  bool _activeNetworkOnly = true;

  bool _matches(Device d, EngineState state) {
    if (_activeNetworkOnly &&
        state.activeNetwork != null &&
        !state.isOnActiveNetwork(d)) {
      return false;
    }
    if (!_showTombstones && d.mergedInto != null) {
      return false;
    }
    if (_statusFilter != null && d.status != _statusFilter) {
      return false;
    }
    if (_trustFilter != null && d.trustState != _trustFilter) {
      return false;
    }
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) {
      return true;
    }
    final haystack = <String?>[
      d.customName,
      d.deviceId,
      d.identity.hostname,
      d.identity.vendor,
      d.identity.mdnsName,
      d.identity.ssdpFriendlyName,
      d.identity.onvifModel,
      for (final a in d.addresses) a.ip,
      for (final a in d.addresses) a.mac,
    ].whereType<String>().join(' ').toLowerCase();
    return haystack.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(engineControllerProvider);
    final filtered =
        state.devices.where((d) => _matches(d, state)).toList(growable: false);
    final hasActiveNet = state.activeNetwork != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Cihaz Envanteri', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Align(
          alignment: Alignment.centerLeft,
          child: SectionGuide(content: kGuideDevices),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Ad, IP, MAC, hostname veya üretici ara',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            const SizedBox(width: 12),
            Row(
              children: [
                const Text('Birleştirilmiş kayıtları göster'),
                Switch(
                  value: _showTombstones,
                  onChanged: (v) => setState(() => _showTombstones = v),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (hasActiveNet)
              ChoiceChip(
                label: const Text('Aktif ağ'),
                selected: _activeNetworkOnly,
                onSelected: (_) => setState(() => _activeNetworkOnly = true),
              ),
            if (hasActiveNet)
              ChoiceChip(
                label: const Text('Tüm ağlar'),
                selected: !_activeNetworkOnly,
                onSelected: (_) => setState(() => _activeNetworkOnly = false),
              ),
            for (final st in DeviceStatus.values)
              FilterChip(
                label: Text('Durum: ${st.toJson()}'),
                selected: _statusFilter == st,
                onSelected: (sel) =>
                    setState(() => _statusFilter = sel ? st : null),
              ),
            for (final tr in TrustState.values)
              FilterChip(
                label: Text('Güven: ${tr.toJson()}'),
                selected: _trustFilter == tr,
                onSelected: (sel) =>
                    setState(() => _trustFilter = sel ? tr : null),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: filtered.isEmpty
              ? const Card(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '0 cihaz bulundu ≠ ağ boş.\nİstemci izolasyonu, güvenlik duvarı veya filtreler görünürlüğü sınırlayabilir.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final d = filtered[index];
                    final primary = d.addresses.isNotEmpty ? d.addresses.first : null;
                    final isLaa = isLocallyAdministeredOrMulticastMac(primary?.mac);
                    final custom = d.customName?.trim();
                    final displayTitle = (custom != null && custom.isNotEmpty)
                        ? custom
                        : (d.identity.hostname ??
                            d.identity.mdnsName ??
                            d.identity.ssdpFriendlyName ??
                            primary?.ip ??
                            d.deviceId);
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.devices_outlined),
                        title: Text(displayTitle),
                        subtitle: Text(
                          [
                            if (primary != null) primary.ip,
                            if (primary?.mac != null) primary!.mac!,
                            if (d.identity.vendor != null) d.identity.vendor!,
                          ].join(' · '),
                        ),
                        trailing: Wrap(
                          spacing: 6,
                          children: [
                            if (hasActiveNet)
                              Chip(
                                label: Text(
                                  state.isOnActiveNetwork(d)
                                      ? 'Bu ağda'
                                      : 'Geçmiş ağ',
                                ),
                              ),
                            if (d.mergedInto != null)
                              const Chip(label: Text('Birleştirilmiş')),
                            if (isLaa)
                              const Chip(label: Text('Rastgele / LAA MAC')),
                            Chip(label: Text(d.status.toJson())),
                            Chip(label: Text(d.trustState.toJson())),
                          ],
                        ),
                        onTap: () => context.go('/devices/${d.deviceId}'),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
