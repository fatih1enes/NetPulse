import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/application/engine_controller.dart';
import 'package:netpulse_app/core/export_writer.dart';
import 'package:netpulse_app/features/common/enum_labels.dart';
import 'package:netpulse_app/features/common/ui_helpers.dart';
import 'package:netpulse_app/features/devices/device_utils.dart';
import 'package:netpulse_app/generated/default_client/models/device.dart';
import 'package:netpulse_app/generated/default_client/models/device_classification_category.dart';
import 'package:netpulse_app/generated/default_client/models/device_status.dart';
import 'package:netpulse_app/generated/default_client/models/trust_state.dart';
import 'package:netpulse_app/l10n/generated/app_localizations.dart';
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
  DeviceClassificationCategory? _categoryFilter;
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
    if (_categoryFilter != null &&
        d.classification.category != _categoryFilter) {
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

  Future<void> _showExportCsvDialog(
    BuildContext context,
    AppLocalizations l10n,
    List<Device> devices,
  ) async {
    final csv = buildDevicesCsv(devices);
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.devicesExportCsvDialogTitle),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.devicesExportPrivacyWarning),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                color: Theme.of(dialogCtx).colorScheme.surfaceContainerHighest,
                child: SelectableText(
                  csv.length > 400 ? '${csv.substring(0, 400)}...' : csv,
                  style: Theme.of(dialogCtx).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(l10n.close),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: csv));
              if (!dialogCtx.mounted) return;
              Navigator.of(dialogCtx).pop();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.devicesCsvCopied)),
              );
            },
            icon: const Icon(Icons.copy_outlined),
            label: Text(l10n.devicesCopyCsv),
          ),
          FilledButton.icon(
            onPressed: () async {
              try {
                final path = await writeLocalExportFile(
                  prefix: 'netpulse-devices',
                  extension: 'csv',
                  contents: csv,
                );
                if (!dialogCtx.mounted) return;
                Navigator.of(dialogCtx).pop();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.devicesCsvSaved(path))),
                );
              } catch (err) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$err')),
                );
              }
            },
            icon: const Icon(Icons.save_alt_outlined),
            label: Text(l10n.devicesSaveCsv),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(engineControllerProvider);
    final filtered = state.devices
        .where((d) => _matches(d, state))
        .toList(growable: false)
      ..sort((a, b) {
        final ipA = a.addresses.isNotEmpty ? a.addresses.first.ip : null;
        final ipB = b.addresses.isNotEmpty ? b.addresses.first.ip : null;
        final cmp = compareIpNumeric(ipA, ipB);
        if (cmp != 0) return cmp;
        return a.deviceId.compareTo(b.deviceId);
      });
    final hasActiveNet = state.activeNetwork != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.devicesTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            OutlinedButton.icon(
              onPressed: filtered.isEmpty
                  ? null
                  : () => _showExportCsvDialog(context, l10n, filtered),
              icon: const Icon(Icons.download_outlined),
              label: Text(l10n.devicesExportCsv),
            ),
          ],
        ),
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
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.devicesSearchHint,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            const SizedBox(width: 12),
            Row(
              children: [
                Text(l10n.devicesShowTombstones),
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
                label: Text(l10n.devicesFilterActiveNet),
                selected: _activeNetworkOnly,
                onSelected: (_) => setState(() => _activeNetworkOnly = true),
              ),
            if (hasActiveNet)
              ChoiceChip(
                label: Text(l10n.devicesFilterAllNets),
                selected: !_activeNetworkOnly,
                onSelected: (_) => setState(() => _activeNetworkOnly = false),
              ),
            for (final st in DeviceStatus.values)
              FilterChip(
                label: Text(
                  l10n.devicesFilterStatusPrefix(
                    localizedDeviceStatus(l10n, st),
                  ),
                ),
                selected: _statusFilter == st,
                onSelected: (sel) =>
                    setState(() => _statusFilter = sel ? st : null),
              ),
            for (final tr in TrustState.values)
              FilterChip(
                label: Text(
                  l10n.devicesFilterTrustPrefix(
                    localizedTrustState(l10n, tr),
                  ),
                ),
                selected: _trustFilter == tr,
                onSelected: (sel) =>
                    setState(() => _trustFilter = sel ? tr : null),
              ),
            for (final cat in DeviceClassificationCategory.values)
              FilterChip(
                avatar: Icon(iconForDeviceCategory(cat), size: 16),
                label: Text(localizedDeviceCategory(l10n, cat)),
                selected: _categoryFilter == cat,
                onSelected: (sel) =>
                    setState(() => _categoryFilter = sel ? cat : null),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: filtered.isEmpty
              ? Card(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l10n.devicesEmptyNotice,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final d = filtered[index];
                    final primary =
                        d.addresses.isNotEmpty ? d.addresses.first : null;
                    final isLaa =
                        isLocallyAdministeredOrMulticastMac(primary?.mac);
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
                        leading: Icon(
                          iconForDeviceCategory(d.classification.category),
                        ),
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
                                      ? l10n.devicesOnActiveNet
                                      : l10n.devicesHistoricalNet,
                                ),
                              ),
                            if (d.mergedInto != null)
                              Chip(label: Text(l10n.devicesMergedBadge)),
                            if (isLaa)
                              Chip(label: Text(l10n.devicesLaaBadge)),
                            Chip(
                              label: Text(
                                localizedDeviceStatus(l10n, d.status),
                              ),
                            ),
                            Chip(
                              label: Text(
                                localizedTrustState(l10n, d.trustState),
                              ),
                            ),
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
