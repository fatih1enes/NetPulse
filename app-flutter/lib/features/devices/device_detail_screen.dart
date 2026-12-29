import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/application/engine_errors.dart';
import 'package:netpulse_app/features/common/enum_labels.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/devices/device_utils.dart';
import 'package:netpulse_app/features/diagnostics/diagnostics_screen.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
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

  Future<void> _saveMetadata(Device device, AppLocalizations l10n) async {
    setState(() => _saving = true);
    try {
      final trimmedName = _nameController.text.trim();
      await ref.read(engineControllerProvider.notifier).updateDevice(
            deviceId: device.deviceId,
            customName: trimmedName, // '' clears the name, null would keep it.
            trustState: _editTrustState,
            alertsMuted: _editAlertsMuted,
            proxyArpLabel: _editProxyArp,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.deviceDetailSaved)),
      );
    } catch (err) {
      if (!mounted) return;
      final isEn = l10n.localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyEngineError(err, english: isEn))),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _confirmAndMerge(
    Device source,
    String targetId,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.deviceDetailMergeTitle),
        content: Text(
          '${source.deviceId} → $targetId\n\n${l10n.deviceDetailMergeWarning}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(l10n.deviceDetailMergeButton),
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
      final isEn = l10n.localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyEngineError(err, english: isEn))),
      );
    } finally {
      if (mounted) {
        setState(() => _merging = false);
      }
    }
  }

  void _openDiagnostic(int tabIndex, {String? ip, String? mac}) {
    ref.read(pendingDiagnosticTargetProvider.notifier).request(
          PendingDiagnosticTarget(
            tabIndex: tabIndex,
            targetIp: ip,
            targetMac: mac,
          ),
        );
    context.go('/diagnostics');
  }

  Future<void> _confirmAndDeleteDevice(
    Device device,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.devicesDeleteConfirmTitle),
        content: Text(l10n.devicesDeleteConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(l10n.devicesDeleteButton),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(engineControllerProvider.notifier).deleteDevice(
            device.deviceId,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.devicesDeletedToast)),
      );
      context.go('/devices');
    } catch (err) {
      if (!mounted) return;
      final isEn = l10n.localeName.startsWith('en');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyEngineError(err, english: isEn))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
                Text(l10n.deviceDetailNotFound(widget.deviceId)),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.go('/devices'),
                  child: Text(l10n.deviceDetailBackToInventory),
                ),
              ],
            ),
          ),
        ),
      );
    }
    _syncForm(device);

    final primaryAddr =
        device.addresses.isNotEmpty ? device.addresses.first : null;
    final primaryIp = primaryAddr?.ip;
    String? validMac;
    for (final a in device.addresses) {
      if (a.mac != null && isValidUnicastMac(a.mac!)) {
        validMac = a.mac!;
        break;
      }
    }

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
            Icon(iconForDeviceCategory(device.classification.category)),
            const SizedBox(width: 8),
            Text(
              l10n.deviceDetailTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ],
        ),
        const SizedBox(height: 6),
        const SectionGuide(content: kGuideDevices),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.deviceDetailQuickActions,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: primaryIp != null
                          ? () => _openDiagnostic(0, ip: primaryIp)
                          : null,
                      icon: const Icon(Icons.network_ping_outlined),
                      label: Text(l10n.actionPing),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: primaryIp != null
                          ? () => _openDiagnostic(3, ip: primaryIp)
                          : null,
                      icon: const Icon(Icons.radar_outlined),
                      label: Text(l10n.actionPortScan),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: primaryIp != null
                          ? () => _openDiagnostic(1, ip: primaryIp)
                          : null,
                      icon: const Icon(Icons.route_outlined),
                      label: Text(l10n.actionTraceroute),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => context.go('/camera-audit'),
                      icon: const Icon(Icons.videocam_outlined),
                      label: Text(l10n.actionCameraAudit),
                    ),
                    if (validMac != null)
                      FilledButton.tonalIcon(
                        onPressed: () => _openDiagnostic(4, mac: validMac),
                        icon: const Icon(Icons.power_settings_new_outlined),
                        label: Text(l10n.actionWol),
                      ),
                    if (device.trustState != TrustState.known)
                      OutlinedButton.icon(
                        onPressed: () => _confirmAndDeleteDevice(device, l10n),
                        icon: const Icon(Icons.delete_outline),
                        label: Text(l10n.devicesDeleteButton),
                      ),
                  ],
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
                InfoRow(label: 'UUID', value: device.deviceId),
                InfoRow(
                  label: l10n.devicesMergedBadge,
                  value: device.mergedInto ?? '—',
                ),
                InfoRow(
                  label: l10n.deviceDetailCustomNameLabel,
                  value: device.customName ?? '—',
                ),
                InfoRow(
                  label: l10n.devicesFilterStatusPrefix('').replaceAll(':', '').trim(),
                  value: localizedDeviceStatus(l10n, device.status),
                ),
                InfoRow(
                  label: l10n.deviceDetailTrustLabel.replaceAll(':', ''),
                  value: localizedTrustState(l10n, device.trustState),
                ),
                InfoRow(label: 'Hostname', value: device.identity.hostname ?? '—'),
                InfoRow(label: 'Vendor (OUI)', value: device.identity.vendor ?? '—'),
                InfoRow(label: 'mDNS', value: device.identity.mdnsName ?? '—'),
                InfoRow(label: 'SSDP', value: device.identity.ssdpFriendlyName ?? '—'),
                InfoRow(label: 'ONVIF', value: device.identity.onvifModel ?? '—'),
                InfoRow(label: 'SSDP UDN', value: device.identity.uuidUdn ?? '—'),
                const Divider(),
                InfoRow(
                  label: localizedDeviceCategory(
                    l10n,
                    device.classification.category,
                  ),
                  value: device.classification.ruleVersion,
                ),
                InfoRow(
                  label: l10n.cameraHeuristicScoreLabel,
                  value: formatHeuristicScore(
                    device.classification.heuristicScore,
                    l10n: l10n,
                  ),
                ),
                InfoRow(
                  label: l10n.calibratedConfidenceLabel,
                  value: formatCalibratedConfidence(
                    device.classification.calibratedConfidence,
                    l10n: l10n,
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
                  l10n.deviceDetailEditTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: l10n.deviceDetailCustomNameLabel,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(l10n.deviceDetailTrustLabel),
                    const SizedBox(width: 8),
                    DropdownButton<TrustState>(
                      value: _editTrustState,
                      items: [
                        for (final ts in TrustState.values)
                          DropdownMenuItem<TrustState>(
                            value: ts,
                            child: Text(localizedTrustState(l10n, ts)),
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
                  title: Text(l10n.deviceDetailMuteAlerts),
                  value: _editAlertsMuted,
                  onChanged: (v) => setState(() => _editAlertsMuted = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.deviceDetailProxyArp),
                  value: _editProxyArp,
                  onChanged: (v) => setState(() => _editProxyArp = v),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _saveMetadata(device, l10n),
                    icon: const Icon(Icons.save_outlined),
                    label: Text(
                      _saving
                          ? l10n.deviceDetailSaving
                          : l10n.deviceDetailSave,
                    ),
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
                  l10n.deviceDetailAddresses,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (device.addresses.isEmpty)
                  Text(l10n.deviceDetailNoAddresses)
                else
                  for (final addr in device.addresses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${addr.ip} (${addr.family.toJson()} / ${addr.scope.toJson()}) · '
                        'MAC: ${addr.mac ?? '—'} · '
                        '${addr.macSource?.toJson() ?? '—'} · '
                        'LAA: ${isLocallyAdministeredOrMulticastMac(addr.mac) ? l10n.yes : l10n.no}',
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
                  l10n.deviceDetailMergeTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(l10n.deviceDetailMergeWarning),
                const SizedBox(height: 8),
                if (targets.isEmpty)
                  Text(l10n.deviceDetailMergeNoTargets)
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
                          onChanged: (v) =>
                              setState(() => _selectedTargetId = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: !_merging && effectiveTarget != null
                            ? () => _confirmAndMerge(
                                  device,
                                  effectiveTarget,
                                  l10n,
                                )
                            : null,
                        child: Text(l10n.deviceDetailMergeButton),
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
