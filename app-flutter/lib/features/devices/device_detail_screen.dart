import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/shared/content/network_glossary.dart';
import 'package:netpulse_app/shared/widgets/section_guide.dart';

class DeviceDetailScreen extends ConsumerStatefulWidget {
  const DeviceDetailScreen({super.key, required this.deviceId});

  final String deviceId;

  @override
  ConsumerState<DeviceDetailScreen> createState() => _DeviceDetailScreenState();
}

class _DeviceDetailScreenState extends ConsumerState<DeviceDetailScreen> {
  final TextEditingController _nameController = TextEditingController();
  String? _loadedDeviceId;
  TrustState _editTrustState = TrustState.unknown;
  bool _editAlertsMuted = false;
  bool _editProxyArp = false;
  bool _saving = false;
  String? _selectedTargetId;
  bool _merging = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _syncForm(Device d) {
    if (_loadedDeviceId == d.deviceId) return;
    _loadedDeviceId = d.deviceId;
    _nameController.text = d.customName ?? '';
    _editTrustState = d.trustState;
    _editAlertsMuted = d.alertsMuted ?? false;
    _editProxyArp = d.proxyArpLabel ?? false;
  }

  Future<void> _saveMetadata(Device device) async {
    setState(() => _saving = true);
    try {
      final trimmedName = _nameController.text.trim();
      await ref.read(engineControllerProvider.notifier).updateDevice(
            deviceId: device.deviceId,
            customName: trimmedName.isEmpty ? null : trimmedName,
            trustState: _editTrustState,
            alertsMuted: _editAlertsMuted,
            proxyArpLabel: _editProxyArp,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cihaz bilgileri güncellendi.')),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Güncelleme başarısız: $err')),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _confirmAndMerge(Device source, String targetId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Cihaz Birleştirme Onayı'),
        content: Text(
          'Kaynak cihaz (${source.deviceId}) hedef cihaza ($targetId) kalıcı olarak birleştirilecek.\n\n'
          'Bu işlem geri alınamaz. Eski kayıt kök UUID\'ye düzleştirilerek arşivlenir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Birleştir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _merging = true);
    try {
      final surviving = await ref
          .read(engineControllerProvider.notifier)
          .mergeDevices(sourceDeviceId: source.deviceId, targetDeviceId: targetId);
      if (!mounted) return;
      context.go('/devices/${surviving.deviceId}');
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Birleştirme başarısız: $err')),
      );
    } finally {
      if (mounted) {
        setState(() => _merging = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(engineControllerProvider);
    final resolvedId = state.resolveDeviceId(widget.deviceId);
    final device = state.devices
        .cast<Device?>()
        .firstWhere((d) => d?.deviceId == resolvedId, orElse: () => null);

    if (device == null) {
      return Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Cihaz bulunamadı: ${widget.deviceId}'),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.go('/devices'),
                  child: const Text('Envantere Dön'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    _syncForm(device);

    final targets = state.activeDevices
        .where((d) => d.deviceId != device.deviceId)
        .toList(growable: false);
    final effectiveTarget = targets.any((t) => t.deviceId == _selectedTargetId)
        ? _selectedTargetId
        : (targets.isNotEmpty ? targets.first.deviceId : null);

    return ListView(
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.go('/devices'),
            ),
            Text(
              'Cihaz Detayı',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ],
        ),
        const SizedBox(height: 6),
        const SectionGuide(content: kGuideDevices),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow(label: 'Cihaz UUID', value: device.deviceId),
                InfoRow(label: 'Birleştirildi (merged_into)', value: device.mergedInto ?? '—'),
                InfoRow(label: 'Özel ad', value: device.customName ?? '—'),
                InfoRow(label: 'Durum', value: device.status.toJson()),
                InfoRow(label: 'Güven durumu', value: device.trustState.toJson()),
                InfoRow(label: 'Hostname', value: device.identity.hostname ?? '—'),
                InfoRow(label: 'Üretici (OUI)', value: device.identity.vendor ?? '—'),
                InfoRow(label: 'mDNS', value: device.identity.mdnsName ?? '—'),
                InfoRow(label: 'SSDP', value: device.identity.ssdpFriendlyName ?? '—'),
                InfoRow(label: 'ONVIF Model', value: device.identity.onvifModel ?? '—'),
                InfoRow(label: 'SSDP UDN', value: device.identity.uuidUdn ?? '—'),
                const Divider(),
                InfoRow(
                  label: 'Sınıf / Kural sürümü',
                  value:
                      '${device.classification.category.toJson()} (${device.classification.ruleVersion})',
                ),
                InfoRow(
                  label: 'Sezgisel skor',
                  value: formatHeuristicScore(device.classification.heuristicScore),
                ),
                InfoRow(
                  label: 'Kalibre edilmiş güven',
                  value: formatCalibratedConfidence(
                    device.classification.calibratedConfidence,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cihaz Bilgilerini Düzenle',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Özel ad (custom_name)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Güven durumu: '),
                    const SizedBox(width: 8),
                    DropdownButton<TrustState>(
                      value: _editTrustState,
                      items: [
                        for (final ts in TrustState.values)
                          DropdownMenuItem<TrustState>(
                            value: ts,
                            child: Text(ts.toJson()),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _editTrustState = v);
                      },
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Uyarıları sustur (alerts_muted)'),
                  value: _editAlertsMuted,
                  onChanged: (v) => setState(() => _editAlertsMuted = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Proxy ARP / Extender etiketi (proxy_arp_label)'),
                  value: _editProxyArp,
                  onChanged: (v) => setState(() => _editProxyArp = v),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _saveMetadata(device),
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Kaydediliyor...' : 'Kaydet'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Adresler', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (device.addresses.isEmpty)
                  const Text('Kayıtlı adres yok.')
                else
                  for (final addr in device.addresses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${addr.ip} (${addr.family.toJson()} / ${addr.scope.toJson()}) · '
                        'MAC: ${addr.mac ?? '—'} · '
                        'Kaynak: ${addr.macSource?.toJson() ?? '—'} · '
                        'Rastgele/LAA: ${isLocallyAdministeredOrMulticastMac(addr.mac) ? 'Evet' : 'Hayır'}',
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cihaz Birleştir (Merge)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                const Text('Bu işlem geri alınamaz.'),
                const SizedBox(height: 8),
                if (targets.isEmpty)
                  const Text('Birleştirilecek başka aktif cihaz yok.')
                else
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: effectiveTarget,
                          items: [
                            for (final t in targets)
                              DropdownMenuItem<String>(
                                value: t.deviceId,
                                child: Text(
                                  '${t.identity.hostname ?? (t.addresses.isNotEmpty ? t.addresses.first.ip : t.deviceId)} (${t.deviceId})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _selectedTargetId = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: !_merging && effectiveTarget != null
                            ? () => _confirmAndMerge(device, effectiveTarget)
                            : null,
                        child: const Text('Hedefe Birleştir'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
